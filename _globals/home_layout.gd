extends Node
## The player's home as they built it (the builder, Levels/_scripts/home_builder.gd): which piece of the
## tile atlas is on each layer of each cell, the props standing on the floor, where the chest, the
## portal and the spawn (where the robot arrives) are, and the mood (light, brightness, mist). One per character (Characters sets save_path);
## a character without one starts with the starter room in the middle of the area. Saved on every change.

const SIZE := Vector2i(80, 80)  # cells that can be built on
const LAYERS: Array[StringName] = [&"ground", &"walls", &"upper", &"top", &"fourth", &"fifth"]  # world.gd's tile layers, bottom up
const BLOCKS: Array[StringName] = [&"walls", &"upper", &"top", &"fourth", &"fifth"]  # the layers blocks stack on
const LOOK := preload("res://Levels/themes/ruins.tres")  # the starter room's floor and walls, and the default mood
const PROPS := [&"tree", &"lamp"]  # what can stand on the floor (world.gd makes them)

# The starter room: a walled square with towers on its corners, pillars by the chest and cones by the portal
const STARTER := Vector2i(13, 13)
const CYLINDER := Vector2i(2, 2)
const SLAB := Vector2i(4, 2)       # half-height block: battlements
const CONE := Vector2i(22, 9)
const SPHERE := Vector2i(3, 9)
const PATH := Vector2i(1, 5)       # square floor tiles

var save_path := ""  # the character in use (Characters); "" = none, nothing saves
var layers := {}  # layer -> {cell: atlas coords}
var props := {}   # cell -> {kind, frame}
var chest := Vector2i.ZERO
var portal := Vector2i.ZERO
var spawn := Vector2i.ZERO  # where the robot arrives; the nearest open floor if something stands on it
var mood := {}    # light (Color), brightness (0-1), mist (Color); missing = LOOK's

func load_saved() -> void:
	var file := ConfigFile.new()
	if save_path == "" or file.load(save_path) != OK or not file.has_section("home"):
		reset(false)
		return
	for layer in LAYERS:
		layers[layer] = file.get_value("home", String(layer), {})
	props = file.get_value("home", "props", {})
	chest = file.get_value("home", "chest", Vector2i.ZERO)
	portal = file.get_value("home", "portal", Vector2i.ZERO)
	@warning_ignore("integer_division")
	spawn = file.get_value("home", "spawn", (chest + portal) / 2)
	mood = file.get_value("home", "mood", {})

func save() -> void:
	if save_path == "":
		return
	var file := ConfigFile.new()
	for layer in LAYERS:
		file.set_value("home", String(layer), layers[layer])
	file.set_value("home", "props", props)
	file.set_value("home", "chest", chest)
	file.set_value("home", "portal", portal)
	file.set_value("home", "spawn", spawn)
	file.set_value("home", "mood", mood)
	file.save(save_path)

# Back to the starter room in the middle of the area, the default mood
func reset(saving := true) -> void:
	for layer in LAYERS:
		layers[layer] = {}
	props = {}
	mood = {}
	@warning_ignore("integer_division")
	var at := (SIZE - STARTER) / 2
	var last := STARTER - Vector2i.ONE
	@warning_ignore("integer_division")
	var middle := STARTER / 2
	chest = at + Vector2i(middle.x, 2)
	portal = at + Vector2i(middle.x, last.y - 2)
	@warning_ignore("integer_division")
	spawn = (chest + portal) / 2
	for x in STARTER.x:
		for y in STARTER.y:
			var cell := at + Vector2i(x, y)
			var on_path := x == middle.x and cell.y > chest.y and cell.y < portal.y
			layers[&"ground"][cell] = PATH if on_path else LOOK.floor_tile
			if x == 0 or y == 0 or x == last.x or y == last.y:
				layers[&"walls"][cell] = LOOK.wall_tile
				if (x == 0 or x == last.x) and (y == 0 or y == last.y):  # tower: a cylinder on the wall, a cone on top
					layers[&"upper"][cell] = CYLINDER
					layers[&"top"][cell] = CONE
				elif (x == 0 or y == 0) and (x + y) % 2 == 0:  # battlements along the back walls
					layers[&"upper"][cell] = SLAB
	for side in [-2, 2]:
		var pillar := Vector2i(at.x + middle.x + side, chest.y)
		layers[&"walls"][pillar] = CYLINDER
		layers[&"upper"][pillar] = SPHERE
		layers[&"walls"][Vector2i(at.x + middle.x + side / 2, portal.y)] = CONE
	if saving:
		save()

func in_area(cell: Vector2i) -> bool:
	return Rect2i(Vector2i.ZERO, SIZE).has_point(cell)

func tile(layer: StringName, cell: Vector2i) -> Vector2i:
	return layers[layer].get(cell, Vector2i(-1, -1))

# Where the robot can stand: floor that is not water, with no block, prop or chest on it
func walkable(cell: Vector2i, water: Vector2i) -> bool:
	var floor_tile := tile(&"ground", cell)
	return floor_tile != Vector2i(-1, -1) and floor_tile != water and not layers[&"walls"].has(cell) \
		and not props.has(cell) and cell != chest

# --- Building (each returns whether anything changed) ---

# A floor piece; the chest's and the portal's floor can be swapped but not taken away
func set_floor(cell: Vector2i, coords: Vector2i) -> bool:
	if not in_area(cell) or tile(&"ground", cell) == coords:
		return false
	layers[&"ground"][cell] = coords
	return _built()

# A block on the lowest free layer of a floor cell (up to five high); not on the chest, portal or a prop
func stack_block(cell: Vector2i, coords: Vector2i) -> bool:
	var layer := free_block_layer(cell)
	if layer == &"":
		return false
	layers[layer][cell] = coords
	return _built()

# The layer the next block on `cell` goes to; &"" if it can't take one
func free_block_layer(cell: Vector2i) -> StringName:
	if not layers[&"ground"].has(cell) or cell == chest or cell == portal or props.has(cell):
		return &""
	for layer in BLOCKS:
		if not layers[layer].has(cell):
			return layer
	return &""

# Floor with nothing on it: where a prop, the chest or the portal can go
func empty_floor(cell: Vector2i) -> bool:
	return layers[&"ground"].has(cell) and not layers[&"walls"].has(cell) and not props.has(cell) \
		and cell != chest and cell != portal

func place_prop(cell: Vector2i, kind: StringName, frame := 0) -> bool:
	if not empty_floor(cell):
		return false
	props[cell] = {kind = kind, frame = frame}
	return _built()

# The topmost thing on `cell` goes: a block (top first), then a prop, then the floor itself
func erase(cell: Vector2i) -> bool:
	for i in range(BLOCKS.size() - 1, -1, -1):
		var layer := BLOCKS[i]
		if layers[layer].has(cell):
			layers[layer].erase(cell)
			return _built()
	if props.erase(cell):
		return _built()
	if cell != chest and cell != portal and layers[&"ground"].erase(cell):
		return _built()
	return false

# The chest, the portal or the spawn (`which`) to an empty floor cell
func move(which: StringName, cell: Vector2i) -> bool:
	if not empty_floor(cell):
		return false
	match which:
		&"chest": chest = cell
		&"portal": portal = cell
		&"spawn": spawn = cell
	return _built()

func set_mood(key: StringName, value) -> void:
	mood[key] = value
	save()

func _built() -> bool:
	save()
	return true

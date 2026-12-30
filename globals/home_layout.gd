extends Node
## The player's home as they built it (level/home_builder.gd): which piece of the
## tile atlas is on each layer of each cell, the props standing on the floor, where the chest, the
## portal, the hearth, Ned and the spawn (where the robot arrives) are, and the mood (light, brightness, mist). One per character (Characters sets save_path);
## a character without one starts with STARTER. Saved on every change.

const SIZE := Vector2i(80, 80)  # cells that can be built on
const LAYERS: Array[StringName] = [&"ground", &"walls", &"upper", &"top", &"fourth", &"fifth"]  # world.gd's tile layers, bottom up
const BLOCKS: Array[StringName] = [&"walls", &"upper", &"top", &"fourth", &"fifth"]  # the layers blocks stack on
const STARTER := "res://level/starter_home.cfg"  # a home as saved: to change it, copy a character's home.cfg over it
const LOOK := preload("res://level/themes/ruins.tres")  # the mood of a home that has none saved
const NOWHERE := Vector2i(-1, -1)
const PROPS := [&"tree", &"lamp"]  # what can stand on the floor (world.gd makes them)

var save_path := ""  # the character in use (Characters); "" = none, nothing saves
var layers := {}  # layer -> {cell: atlas coords}
var props := {}   # cell -> {kind, frame}
var chest := Vector2i.ZERO
var portal := Vector2i.ZERO
var hearth := Vector2i.ZERO
var npc := Vector2i.ZERO  # where Ned waits with a reward; open floor while he is away
var spawn := Vector2i.ZERO  # where the robot arrives; the nearest open floor if something stands on it
var mood := {}    # light (Color), brightness (0-1), mist (Color); missing = LOOK's

func load_saved() -> void:
	if save_path == "" or not _read(save_path):
		_read(STARTER)

func _read(path: String) -> bool:
	var file := ConfigFile.new()
	if file.load(path) != OK or not file.has_section("home"):
		return false
	for layer in LAYERS:
		layers[layer] = file.get_value("home", String(layer), {})
	props = file.get_value("home", "props", {})
	chest = file.get_value("home", "chest", Vector2i.ZERO)
	portal = file.get_value("home", "portal", Vector2i.ZERO)
	@warning_ignore("integer_division")
	spawn = file.get_value("home", "spawn", (chest + portal) / 2)
	mood = file.get_value("home", "mood", {})
	hearth = NOWHERE
	npc = NOWHERE
	hearth = file.get_value("home", "hearth", _room_near_spawn())
	npc = file.get_value("home", "npc", _room_near_spawn())
	return true

func save() -> void:
	if save_path == "":
		return
	var file := ConfigFile.new()
	for layer in LAYERS:
		file.set_value("home", String(layer), layers[layer])
	file.set_value("home", "props", props)
	file.set_value("home", "chest", chest)
	file.set_value("home", "portal", portal)
	file.set_value("home", "hearth", hearth)
	file.set_value("home", "npc", npc)
	file.set_value("home", "spawn", spawn)
	file.set_value("home", "mood", mood)
	file.save(save_path)

# Back to the starter home, its mood too
func reset() -> void:
	_read(STARTER)
	save()

# Where the hearth or Ned goes in a home built before there was one: open floor near the spawn, with open floor all around it
# if there is any, so it blocks no way through
func _room_near_spawn() -> Vector2i:
	var best := NOWHERE
	var best_far := INF
	for cell: Vector2i in layers[&"ground"]:
		if cell == spawn or not empty_floor(cell) or not walkable(cell, Tiles.WATER):
			continue
		var far := cell.distance_to(spawn)
		for x in range(-1, 2):
			for y in range(-1, 2):
				if not walkable(cell + Vector2i(x, y), Tiles.WATER):
					far += SIZE.x
		if far < best_far:
			best = cell
			best_far = far
	return best

func in_area(cell: Vector2i) -> bool:
	return Rect2i(Vector2i.ZERO, SIZE).has_point(cell)

func tile(layer: StringName, cell: Vector2i) -> Vector2i:
	return layers[layer].get(cell, Vector2i(-1, -1))

# Always in the home: moved, never built on or taken away
func _is_fixture(cell: Vector2i) -> bool:
	return cell in [chest, portal, hearth, npc]

# Where the robot can stand: floor that is not water, with no block, prop, chest or hearth on it
func walkable(cell: Vector2i, water: Vector2i) -> bool:
	var floor_tile := tile(&"ground", cell)
	return floor_tile != Vector2i(-1, -1) and floor_tile != water and not layers[&"walls"].has(cell) \
		and not props.has(cell) and not cell in [chest, hearth]

# --- Building (each returns whether anything changed) ---

# A floor piece; the floor under a fixture can be swapped but not taken away
func set_floor(cell: Vector2i, coords: Vector2i) -> bool:
	if not in_area(cell) or tile(&"ground", cell) == coords:
		return false
	layers[&"ground"][cell] = coords
	return _built()

# A block on the lowest free layer of a floor cell (up to five high); not on a fixture or a prop
func stack_block(cell: Vector2i, coords: Vector2i) -> bool:
	var layer := free_block_layer(cell)
	if layer == &"":
		return false
	layers[layer][cell] = coords
	return _built()

# The layer the next block on `cell` goes to; &"" if it can't take one
func free_block_layer(cell: Vector2i) -> StringName:
	if not layers[&"ground"].has(cell) or _is_fixture(cell) or props.has(cell):
		return &""
	for layer in BLOCKS:
		if not layers[layer].has(cell):
			return layer
	return &""

# Floor with nothing on it: where a prop or a fixture can go
func empty_floor(cell: Vector2i) -> bool:
	return layers[&"ground"].has(cell) and not layers[&"walls"].has(cell) and not props.has(cell) and not _is_fixture(cell)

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
	if not _is_fixture(cell) and layers[&"ground"].erase(cell):
		return _built()
	return false

# A fixture or the spawn (`which`) to an empty floor cell
func move(which: StringName, cell: Vector2i) -> bool:
	if not empty_floor(cell):
		return false
	match which:
		&"chest": chest = cell
		&"portal": portal = cell
		&"hearth": hearth = cell
		&"npc": npc = cell
		&"spawn": spawn = cell
	return _built()

func set_mood(key: StringName, value) -> void:
	mood[key] = value
	save()

func _built() -> bool:
	save()
	return true

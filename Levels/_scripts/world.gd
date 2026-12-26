extends Node2D
## Builds a random world from a seed in one of `themes` (floor, walls, crystal, decoration, tint),
## in one of the `Layout`s (picked from the seed): walls on top of the floor, water pools, trees or
## cones and treasure chests. The portal down to the next depth is the open cell farthest from the
## start; there is no way back up. Left click (or hold) walks the player there;
## Left click on a monster attacks it (hold to keep attacking it); right click or Shift+click attacks toward
## the cursor (hold to keep firing); the game decides with which attack. Hovering a monster lights it up
## and shows its name and health. build_home() makes the player's small private room instead.

signal item_collected(item: ItemData, item_level: int, rolls: Dictionary, amount: int)
signal player_bitten(from: Vector2, attacker: Object, elements: Array)  # a bite, or a tank's or scorpion's shell (attacker may be freed by then); elements: Monster.bite
signal portal_entered(step: int)  # +1 down, 0 out of home
signal stash_opened
signal stash_closed
signal attack_requested(target: Vector2)  # the game picks what fires
signal monster_killed(monster: Node2D)
signal monster_damaged(amount: float)

@export var size := Vector2i(80, 80)
@export var themes: Array[WorldTheme] = []  # cycled by depth: theme_for_depth()
@export var chest_chance := 0.002
@export var locked_chest_chance := 0.3  # of chests; opening one uses a key (chest.gd)
@export var chest_scene: PackedScene
@export var pickup_scene: PackedScene
@export var tree_scene: PackedScene
@export var spider_scene: PackedScene
@export var bug_scene: PackedScene  # a Crystal Bug: behaves like a spider (spider.gd)
@export var bug_chance := 0.33  # of the monsters on their own, and of the packs (boss and minions), that are bugs
@export var scorpion_scene: PackedScene  # bites like a spider and shoots like a tank (scorpion.gd)
@export var scorpion_chance := 0.2  # the same, for scorpions; the rest are spiders
@export var tank_scene: PackedScene
@export var portal_scene: PackedScene
@export var stash_scene: PackedScene
@export var bolt_scene: PackedScene
@export var monster_safe_cells := 12  # no monsters spawn this close to the player

const TANK_GUARD_CELLS := Vector2(3, 7)  # how far from the waypoint down a tank starts
const PACK_SPREAD_CELLS := 3  # how far from its boss a pack's minion starts

# Atlas coords in standard_builder.tres
const WATER := Vector2i(1, 11)  # water cube, the same in every theme

# How a world's walkable space is laid out, picked per world from its seed
enum Layout {
	OPEN,  # caves of open floor from height noise; the player starts near the middle
	PATH,  # one narrow winding corridor with right-angle turns, a room at each turn; the exit is at its far end
	WIDE_PATH,  # the same winding route but 11-19 cells wide, so the whole way is battleground
}
const LAYOUT_NAMES := ["Open World", "Narrow Path", "Wide Path"]  # by Layout: on a Depth Map's card
const LAYOUT_KEYS := ["open", "path", "wide"]  # by Layout: its card art's file names (map_card.gd)

# The winding layouts. half_width: cells either side of the centre line, from-to (1 = 3 wide);
# room: half-size of the open square at the start, each turn and the end (no bigger than the path = none);
# leg: cells between turns, from-to
const PATH_SHAPES := {
	Layout.PATH: {half_width = Vector2i(1, 1), room = 3, leg = Vector2i(14, 26)},
	Layout.WIDE_PATH: {half_width = Vector2i(5, 9), room = 0, leg = Vector2i(22, 34), lip = true},
}
# How dark each layout is: the world's light away from the player (1 = as the theme has it), and how
# far (px) the light the player carries reaches. The tighter the layout, the darker.
const LAYOUT_LIGHT := {
	Layout.OPEN: {ambient = 0.8, reach = 900.0},
	Layout.WIDE_PATH: {ambient = 0.6, reach = 800.0},
	Layout.PATH: {ambient = 0.35, reach = 600.0},
}
const LANTERN := preload("res://Graphics/lantern.tres")
const LANTERN_SQUASH := 0.57  # lies on the isometric floor, like the waypoint's glow
const PATH_TURNS := Vector2i(4, 5)     # turns, from-to
const PATH_DIRECTIONS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]

# Height noise bands
const WATER_BELOW := -0.35
const WALL_ABOVE := 0.3
const CRYSTAL_ABOVE := 0.5

@onready var ground: TileMapLayer = $Ground
@onready var walls: TileMapLayer = $Objects/Walls
@onready var upper: TileMapLayer = $Objects/Upper  # second block up (no collision): tower tops, battlements
@onready var top: TileMapLayer = $Objects/Top      # third block up
@onready var fourth: TileMapLayer = $Objects/Fourth  # fourth and fifth blocks up: only built at home
@onready var fifth: TileMapLayer = $Objects/Fifth
@onready var objects: Node2D = $Objects
@onready var player: CharacterBody2D = $Objects/Player
@onready var tint: CanvasModulate = $Tint
var _lantern: PointLight2D  # the light the player carries (off at home)
@onready var backdrop: CanvasLayer = $Backdrop      # mist past the edge of the map, behind everything
@onready var backdrop_clouds: ColorRect = $Backdrop/Clouds

const BACKDROP_PARALLAX := 0.0004  # how far the mist shifts per pixel the camera moves

var theme: WorldTheme

var _open_cells: Array[Vector2i] = []
var _grid := AStarGrid2D.new()
var _holding := false
var _fire_button := MOUSE_BUTTON_NONE  # the button held down to keep attacking
var _fire_target: Node2D  # the monster clicked: attacks follow it while the button is held
var _interact_target: Node2D  # a chest or waypoint the player clicked and is walking to
var _open_stash: Node2D       # the home chest while its panel is open
const REACH := 110.0          # how close the player must be to open a chest
const CLICK_RADIUS := 60.0    # how near a click must land to a chest's body to count as clicking it
const HOVER_TINT := Color(1.35, 1.35, 1.35)  # a chest, waypoint or monster under the mouse lights up
var _hovered: Node2D           # the chest, waypoint or monster under the mouse
var _target_cell := Vector2i(-1, -1)
var _portals: Array[Node2D] = []
var portal_cell := Vector2i(-1, -1)  # down
var map_size := Vector2i.ZERO  # cells in the current map (world or home)
var _monster_speed := 1.0  # times each monster's own speed (generate's monsters.speed)
const LAMP_POST := preload("res://Items/scenes/lamp_post.tscn")
const HOME_LANTERN_REACH := 700.0  # px the player's light reaches at home, when the mood dims it
var building := false  # the home builder is open: clicks build instead of walk (home_builder.gd)
var _home_props := {}  # cell -> its tree or lamp post (home only)
var _home_stash: Node2D
var _home_edge: StaticBody2D  # stops the player at the edge of the home's floor
var _show_marker := false
const ClickMarker := preload("res://Levels/_scripts/click_marker.gd")
const FrostWave := preload("res://Character/_scripts/frost_wave.gd")
const Meteor := preload("res://Character/_scripts/meteor.gd")
const FloatingText := preload("res://Levels/_scripts/floating_text.gd")

func _ready() -> void:
	_add_tile_collision()
	_lantern = PointLight2D.new()
	_lantern.texture = LANTERN
	_lantern.scale = Vector2(1.0, LANTERN_SQUASH)
	_lantern.enabled = false
	player.add_child(_lantern)
	# The stacked layers sort with everything else by the floor cell they stand on
	upper.y_sort_origin = int(-upper.position.y)
	top.y_sort_origin = int(-top.position.y)
	fourth.y_sort_origin = int(-fourth.position.y)
	fifth.y_sort_origin = int(-fifth.position.y)

# One of `chances` (thing -> chance) by its chance, or `leftover` with what's left
func _pick(rng: RandomNumberGenerator, chances: Dictionary, leftover: Resource) -> Resource:
	var roll := rng.randf()
	for thing in chances:
		roll -= chances[thing]
		if roll < 0.0:
			return thing
	return leftover

func theme_for_depth(depth: int) -> WorldTheme:
	return themes[(depth - 1) % themes.size()]

# monsters: {count, health, grades: {chances: {MonsterGrade: chance}, normal, boss}, skins: [MonsterSkin],
# packs, pack_size: Vector2i, immunities: [chance of one, chance of two], speed: times their own (optional),
# immune_to: [elements every monster is immune to] (optional)}; tanks: {count, health}, placed near the
# waypoint down. size_scale: times `size` (a Depth Map's). layout: a Layout to use (a Depth Map's), or -1
# for the seed's own
func generate(world_seed: int, monsters: Dictionary, tanks: Dictionary, world_theme: WorldTheme, size_scale := 1.0,
		forced_layout := -1) -> void:
	_clear()
	_use_theme(world_theme)
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed
	var noise := FastNoiseLite.new()
	noise.seed = world_seed
	noise.frequency = 0.06
	map_size = Vector2i((Vector2(size) * size_scale).round())
	_monster_speed = monsters.get("speed", 1.0)

	@warning_ignore("integer_division")
	var start := Vector2i(map_size / 2)  # where the player should start; the nearest reachable cell is used
	var keep_clear := {}             # cells nothing may stand on, so the way through stays open
	var path: Array[Vector2i] = []
	var half_width := 0
	var room := 0
	var layout: int = rng.randi() % Layout.size()  # rolled either way, so the rest of the seed is the same
	if forced_layout >= 0:
		layout = forced_layout
	_set_darkness(LAYOUT_LIGHT[layout].ambient, LAYOUT_LIGHT[layout].reach)
	if layout != Layout.OPEN:
		var shape: Dictionary = PATH_SHAPES[layout]
		half_width = rng.randi_range(shape.half_width.x, shape.half_width.y)
		room = maxi(shape.room, half_width)
		path = _winding_path(rng, shape.leg, room)
	if path.is_empty():
		_lay_out_open(noise)
	else:
		_lay_out_path(noise, path, half_width, room, PATH_SHAPES[layout].get("lip", false))
		start = path[0]
		for cell in path:
			keep_clear[cell] = true

	_add_shore()
	_setup_grid()

	var trees_below := theme.tree_chance
	var cones_below := trees_below + theme.cone_chance
	for cell in _open_cells:
		var roll := rng.randf()
		if keep_clear.has(cell):
			continue
		if roll < trees_below:
			var tree := tree_scene.instantiate()
			tree.position = ground.map_to_local(cell)
			tree.get_node("Sprite2D").frame = rng.randi_range(theme.tree_frames.x, theme.tree_frames.y)
			objects.add_child(tree)
			_grid.set_point_solid(cell, true)
		elif roll < cones_below:
			walls.set_cell(cell, 0, theme.cone_tile)
			_grid.set_point_solid(cell, true)
	_place_chests(rng, keep_clear)

	var reach := _largest_area()
	start = _cell_nearest(start, reach.keys())
	player.position = ground.map_to_local(start)
	reach = _walk_distances(start)

	# Farthest cell with open floor all around it, so nothing standing hides the portal
	var clear := reach.keys().filter(func(c): return _is_clearing(c, reach))
	var candidates: Array = clear if not clear.is_empty() else reach.keys()
	var exit: Vector2i = candidates.reduce(func(a, b): return a if reach[a] >= reach[b] else b)
	portal_cell = _place_portal(exit, 1)

	var far_cells := reach.keys().filter(func(c): return c.distance_to(start) > monster_safe_cells and c != exit)
	var grades: Dictionary = monsters.grades
	for i in monsters.count:
		var grade: MonsterGrade = _pick(rng, grades.chances, grades.normal)
		var scene := _roll_kind(rng)
		var monster := _new_monster(rng, scene, monsters.health, grade, _roll_skin(rng, grade, monsters.skins))
		monster.immune = _roll_immunities(rng, monsters)
		monster.bite = monster.immune
		_add_monster(monster, far_cells[rng.randi() % far_cells.size()])
	for i in monsters.packs:  # a boss, and normal minions in its skin on the cells around it
		var cell: Vector2i = far_cells[rng.randi() % far_cells.size()]
		var around := far_cells.filter(func(c): return c != cell and c.distance_to(cell) <= PACK_SPREAD_CELLS)
		if around.is_empty():
			around = [cell]
		var skin := _roll_skin(rng, grades.boss, monsters.skins)
		var kind := _roll_kind(rng)
		var pack: Array[Node2D] = [_new_monster(rng, kind, monsters.health, grades.boss, skin)]
		for j in rng.randi_range(monsters.pack_size.x, monsters.pack_size.y):
			var minion := _new_monster(rng, kind, monsters.health, grades.normal, skin)
			minion.display_name += " Minion"
			pack.append(minion)
		for monster in pack:
			monster.immune = _roll_immunities(rng, monsters)
			monster.bite = pack[0].immune  # minions bite as their boss does
		for monster in pack:
			monster.pack = pack
			_add_monster(monster, cell if monster == pack[0] else around[rng.randi() % around.size()])
	var guard_cells := far_cells.filter(func(c): return c.distance_to(exit) >= TANK_GUARD_CELLS.x and c.distance_to(exit) <= TANK_GUARD_CELLS.y)
	if guard_cells.is_empty():
		guard_cells = far_cells
	for i in tanks.count:  # graded, skinned and immune like the rest, but alone
		var grade: MonsterGrade = _pick(rng, grades.chances, grades.normal)
		var tank := _new_monster(rng, tank_scene, tanks.health, grade, _roll_skin(rng, grade, monsters.skins))
		tank.immune = _roll_immunities(rng, monsters)
		tank.bite = tank.immune
		_add_monster(tank, guard_cells[rng.randi() % guard_cells.size()])

# None, one or two elements a monster resists (Monster.IMMUNITIES), by monsters.immunities [one, two],
# plus any every monster has (monsters.immune_to)
func _roll_immunities(rng: RandomNumberGenerator, monsters: Dictionary) -> Array[StringName]:
	var chances: Array = monsters.immunities
	var r := rng.randf()
	var count := 2 if r < chances[1] else (1 if r < chances[0] + chances[1] else 0)
	var elements: Array = Monster.IMMUNITIES.keys()
	var picked: Array[StringName] = []
	for i in count:
		var element: StringName = elements[rng.randi() % elements.size()]
		elements.erase(element)
		picked.append(element)
	for element: StringName in monsters.get("immune_to", []):
		if not element in picked:
			picked.append(element)
	return picked

# A skin for a monster of this grade, or none, by the grade's skin_chance
func _roll_skin(rng: RandomNumberGenerator, grade: MonsterGrade, skins: Array) -> MonsterSkin:
	if skins.is_empty() or rng.randf() >= grade.skin_chance:
		return null
	return skins[rng.randi() % skins.size()]

# Which monster a lone one or a pack is, by bug_chance and scorpion_chance
func _roll_kind(rng: RandomNumberGenerator) -> PackedScene:
	var roll := rng.randf()
	if roll < bug_chance:
		return bug_scene
	return scorpion_scene if roll < bug_chance + scorpion_chance else spider_scene

# A monster of this grade and skin with its rolled name,
# not yet in the world: set anything else on it, then _add_monster()
func _new_monster(rng: RandomNumberGenerator, scene: PackedScene, health: float, grade: MonsterGrade, skin: MonsterSkin) -> Node2D:
	var monster := scene.instantiate()
	monster.health = health
	monster.grade = grade
	monster.skin = skin
	monster.display_name = grade.roll_name(rng, (skin.display_name + " " if skin else "") + monster.display_name)
	if monster.has_signal(&"bit"):  # biters
		monster.bit.connect(func(from: Vector2): player_bitten.emit(from, monster, monster.bite))
	if &"fire" in monster:  # shooters
		monster.fire = _fire_shell.bind(monster)
	return monster

func _add_monster(monster: Monster, cell: Vector2i) -> void:
	monster.position = ground.map_to_local(cell)
	monster.speed_scale = _monster_speed
	monster.player = player
	monster.find_path = path_between
	monster.random_cell_near = random_cell_near
	monster.get_node("LootDrop").dropped.connect(_pop_items)
	monster.died.connect(monster_killed.emit.bind(monster))
	monster.damaged.connect(monster_damaged.emit)
	objects.add_child(monster)

# OPEN: height noise makes water (low), floor, and walls or crystal (high); the map edge is all wall
func _lay_out_open(noise: FastNoiseLite) -> void:
	for x in map_size.x:
		for y in map_size.y:
			var cell := Vector2i(x, y)
			var h := noise.get_noise_2dv(cell)
			var edge := x == 0 or y == 0 or x == map_size.x - 1 or y == map_size.y - 1
			if h < WATER_BELOW and not edge:
				ground.set_cell(cell, 0, WATER)
				continue
			ground.set_cell(cell, 0, theme.floor_tile)
			if edge or h > WALL_ABOVE:
				walls.set_cell(cell, 0, theme.high_wall_tile if h > CRYSTAL_ABOVE else theme.wall_tile)
			else:
				_open_cells.append(cell)

# PATH, WIDE_PATH: everything is wall (crystal where the noise is high) except `half_width` cells
# either side of `path`, and `room` cells around its start, each turn and its end.
# With `lip`, the wall along the open space is a block higher.
func _lay_out_path(noise: FastNoiseLite, path: Array[Vector2i], half_width: int, room: int, lip: bool) -> void:
	var open := {}
	for i in path.size():
		var turn := i == 0 or i == path.size() - 1 or (path[i] - path[i - 1]) != (path[i + 1] - path[i])
		var r := room if turn else half_width
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				open[path[i] + Vector2i(dx, dy)] = true
	for x in map_size.x:
		for y in map_size.y:
			var cell := Vector2i(x, y)
			ground.set_cell(cell, 0, theme.floor_tile)
			if open.has(cell):
				_open_cells.append(cell)
			else:
				var high := noise.get_noise_2dv(cell) > CRYSTAL_ABOVE
				var tile := theme.high_wall_tile if high else theme.wall_tile
				walls.set_cell(cell, 0, tile)
				if lip and _touches(cell, open):
					upper.set_cell(cell, 0, tile)

# True if any of the 8 cells around `cell` is in `cells`
func _touches(cell: Vector2i, cells: Dictionary) -> bool:
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			if cells.has(cell + Vector2i(dx, dy)):
				return true
	return false

# The centre line of a winding path: straight legs of `leg` cells joined by right-angle turns, far
# enough inside the map and from earlier legs for open space `reach` cells either side of it.
# Empty if no such path was found (then use OPEN instead).
func _winding_path(rng: RandomNumberGenerator, leg_cells: Vector2i, reach: int) -> Array[Vector2i]:
	var margin := reach + 2  # wall between the open space and the map edge
	var gap := 2 * reach + 3  # wall between neighbouring legs, so no shortcut opens between them
	var inner := Rect2i(Vector2i(margin, margin), map_size - Vector2i(2 * margin, 2 * margin))
	for attempt in 50:
		var at := inner.position + Vector2i(rng.randi() % inner.size.x, rng.randi() % inner.size.y)
		var path: Array[Vector2i] = [at]
		var dir := Vector2i.ZERO
		var legs := rng.randi_range(PATH_TURNS.x, PATH_TURNS.y) + 1
		for leg in legs:
			var options: Array[Vector2i] = []
			for d in PATH_DIRECTIONS:
				if d != dir and d != -dir:  # the first leg may go any way, later ones turn
					options.insert(rng.randi() % (options.size() + 1), d)
			var next := _next_leg(rng, at, options, path, inner, leg_cells, gap)
			if next.is_empty():
				break
			path.append_array(next)
			at = next[-1]
			dir = next[1] - next[0]
			if leg == legs - 1:
				return path
	return []

# A straight leg from `at` in the first of `directions` that fits, or empty if none does
func _next_leg(rng: RandomNumberGenerator, at: Vector2i, directions: Array[Vector2i], path: Array[Vector2i], inner: Rect2i, leg_cells: Vector2i, gap: int) -> Array[Vector2i]:
	for d in directions:
		var length := rng.randi_range(leg_cells.x, leg_cells.y)
		var leg: Array[Vector2i] = []
		for step in range(1, length + 1):
			leg.append(at + d * step)
		if inner.has_point(leg[-1]) and _keeps_apart(leg, path, gap):
			return leg
	return []

# True if no cell of `leg` comes within `gap` of `path`, except near where it joins the path's end
func _keeps_apart(leg: Array[Vector2i], path: Array[Vector2i], gap: int) -> bool:
	for cell in leg:
		for i in path.size() - gap:
			var d := (cell - path[i]).abs()
			if maxi(d.x, d.y) < gap:
				return false
	return true

# Walled room with the home chest at the back between two pillars, a path to the portal at the
# front, corner towers and battlements on the back walls.
# The home as HomeLayout has it: its tiles, props, chest, portal and mood
func build_home() -> void:
	_clear()
	_use_theme(HomeLayout.LOOK)
	map_size = HomeLayout.SIZE
	for layer in HomeLayout.LAYERS:
		var tiles: Dictionary = HomeLayout.layers[layer]
		for cell in tiles:
			home_layer(layer).set_cell(cell, 0, tiles[cell])
	for cell in HomeLayout.layers[&"ground"]:
		if HomeLayout.walkable(cell, WATER):
			_open_cells.append(cell)
	_setup_grid()
	for cell in HomeLayout.props:
		_add_home_prop(cell)
	_home_stash = stash_scene.instantiate()
	_home_stash.position = ground.map_to_local(HomeLayout.chest)
	_home_stash.opened.connect(func(): _open_stash = _home_stash; stash_opened.emit())
	_home_stash.closed.connect(func(): _open_stash = null; stash_closed.emit())
	objects.add_child(_home_stash)
	portal_cell = _place_portal(HomeLayout.portal, 0)
	rebuild_home_edge()
	apply_home_mood()
	player.position = ground.map_to_local(home_start())

# Where the player stands on arriving: open floor nearest halfway between the chest and the portal
func home_start() -> Vector2i:
	return _cell_nearest(HomeLayout.spawn, _open_cells)

# One cell of the home redrawn from HomeLayout after the builder changed it (the edge waits for
# rebuild_home_edge when the builder closes; the player is held still meanwhile)
func refresh_home_cell(cell: Vector2i) -> void:
	for layer in HomeLayout.LAYERS:
		var coords := HomeLayout.tile(layer, cell)
		if coords == Vector2i(-1, -1):
			home_layer(layer).erase_cell(cell)
		else:
			home_layer(layer).set_cell(cell, 0, coords)
	if _home_props.has(cell) and not HomeLayout.props.has(cell):
		_home_props[cell].free()
		_home_props.erase(cell)
	elif HomeLayout.props.has(cell) and not _home_props.has(cell):
		_add_home_prop(cell)
	var open := HomeLayout.walkable(cell, WATER)
	_grid.set_point_solid(cell, not open)
	if open and not cell in _open_cells:
		_open_cells.append(cell)
	elif not open:
		_open_cells.erase(cell)

# After building: a player left standing where something now stands goes back to open floor
func put_player_on_floor() -> void:
	if not ground.local_to_map(player.position) in _open_cells:
		player.position = ground.map_to_local(home_start())

# The home's light, brightness and mist; the lamp posts glow as it gets darker
func apply_home_mood() -> void:
	var mood := HomeLayout.mood
	var brightness: float = mood.get("brightness", 1.0)
	_set_mist(mood.get("mist", theme.mist_color))
	_set_darkness(brightness, HOME_LANTERN_REACH, mood.get("light", theme.tint))
	for node in _home_props.values():
		if node.has_node("Light"):
			node.get_node("Light").energy = 1.0 - brightness

func home_layer(layer: StringName) -> TileMapLayer:
	return {&"ground": ground, &"walls": walls, &"upper": upper, &"top": top, &"fourth": fourth, &"fifth": fifth}[layer]

func _add_home_prop(cell: Vector2i) -> void:
	var prop: Dictionary = HomeLayout.props[cell]
	var node: Node2D
	if prop.kind == &"tree":
		node = tree_scene.instantiate()
		node.get_node("Sprite2D").frame = prop.frame
	else:
		node = LAMP_POST.instantiate()
		node.get_node("Light").energy = 1.0 - HomeLayout.mood.get("brightness", 1.0)
	node.position = ground.map_to_local(cell)
	objects.add_child(node)
	_home_props[cell] = node

# A blocking diamond on every cell without floor that touches the home's floor
func rebuild_home_edge() -> void:
	if _home_edge:
		_home_edge.free()
	_home_edge = StaticBody2D.new()
	var floor_cells: Dictionary = HomeLayout.layers[&"ground"]
	var half := Vector2(ground.tile_set.tile_size) / 2
	var done := {}
	for cell in floor_cells:
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var near: Vector2i = cell + Vector2i(dx, dy)
				if floor_cells.has(near) or done.has(near):
					continue
				done[near] = true
				var shape := CollisionPolygon2D.new()
				var c := ground.map_to_local(near)
				shape.polygon = PackedVector2Array([c + Vector2(0, -half.y), c + Vector2(half.x, 0), c + Vector2(0, half.y), c + Vector2(-half.x, 0)])
				_home_edge.add_child(shape)
	add_child(_home_edge)

func _setup_grid() -> void:
	_grid.region = Rect2i(Vector2i.ZERO, map_size)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	_grid.fill_solid_region(_grid.region, true)
	for cell in _open_cells:
		_grid.set_point_solid(cell, false)

func _place_portal(cell: Vector2i, step: int) -> Vector2i:
	var portal := portal_scene.instantiate()
	portal.step = step
	portal.entered.connect(portal_entered.emit, CONNECT_DEFERRED)
	_add_to_floor(portal, ground.map_to_local(cell))
	_portals.append(portal)
	_grid.set_point_solid(cell, false)
	return cell

# Points to walk through from one position to another, going around blockers.
# Stops at the closest reachable cell if the target can't be reached.
func path_between(from: Vector2, to: Vector2) -> PackedVector2Array:
	var path := PackedVector2Array()
	var start := ground.local_to_map(from)
	if not _grid.is_in_boundsv(start):
		return path
	var end := ground.local_to_map(to).clamp(Vector2i.ZERO, map_size - Vector2i.ONE)
	var first := 1  # the start cell's own centre is skipped
	if _grid.is_point_solid(start):
		# Standing on a blocked tile (a dash or knockback onto a tree's tile): start from the
		# nearest open tile beside it, which is on this side of the trunk
		start = _open_cell_nearest(start, from)
		if start == Vector2i(-1, -1):
			return path
		first = 0
	for step in _grid.get_id_path(start, end, true).slice(first):
		path.append(ground.map_to_local(step))
	return path

# The open cell next to `cell` closest to `point`; (-1, -1) if all are blocked
func _open_cell_nearest(cell: Vector2i, point: Vector2) -> Vector2i:
	var best := Vector2i(-1, -1)
	for x in range(-1, 2):
		for y in range(-1, 2):
			var c := cell + Vector2i(x, y)
			if not _grid.is_in_boundsv(c) or _grid.is_point_solid(c):
				continue
			if best == Vector2i(-1, -1) or point.distance_to(ground.map_to_local(c)) < point.distance_to(ground.map_to_local(best)):
				best = c
	return best

# Shown and running, or hidden and frozen as it is. Tile collision is switched too: freezing
# stops bodies and areas but not tile walls, which would block another world in the same place.
func set_active(active: bool) -> void:
	visible = active
	backdrop.visible = active  # a CanvasLayer does not hide with its parent
	process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
	ground.collision_enabled = active
	walls.collision_enabled = active
	if active:
		stop_walking()
		player.get_node("Camera2D").make_current()

# Drop any mouse walk in progress (when this world is left or re-entered)
func stop_walking() -> void:
	_holding = false
	_fire_button = MOUSE_BUTTON_NONE
	_fire_target = null
	_interact_target = null
	player.follow(PackedVector2Array())

# rolls: a body part's own (a Procured part's); empty = rolled as it lands. amount: a pile of them (ItemData.pile_texture)
func spawn_item(item: ItemData, pos: Vector2, item_level := Stats.world_depth(), rolls := {}, amount := 1) -> Node2D:
	var pickup := pickup_scene.instantiate()
	pickup.item = item
	pickup.item_level = item_level
	pickup.rolls = rolls
	pickup.amount = amount
	pickup.player = player
	pickup.position = pos
	pickup.collected.connect(item_collected.emit)
	pickup.collected.connect(func(it: ItemData, _level: int, _rolls: Dictionary, taken: int): play_sound(it.sound_for(taken), pickup.position))
	objects.add_child(pickup)
	return pickup

# A one-off sound at `pos` on the floor (nothing if `stream` is null)
func play_sound(stream: AudioStream, pos: Vector2) -> void:
	if stream == null:
		return
	var player_2d := AudioStreamPlayer2D.new()
	player_2d.stream = stream
	player_2d.position = pos
	player_2d.finished.connect(player_2d.queue_free)
	add_child(player_2d)
	player_2d.play()

# Drops (from a LootDrop) hop out onto open floor next to where they came from
# (a Procured part, if one dropped, last). Coins of a kind come out as one pile.
func _pop_items(source: Node2D, drops: Array[ItemData], item_level: int, procured: ProcuredData) -> void:
	var moves := {}  # item -> how many dropped
	for item in drops:
		moves[item] = moves.get(item, 0) + 1
	for stream in ItemData.sounds_for(moves):  # each kind once; "many" (coins) for more than one
		play_sound(stream, source.position)
	var cell := ground.local_to_map(source.position)
	var spots: Array[Vector2i] = []
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var c := cell + Vector2i(dx, dy)
			if c != cell and _grid.is_in_boundsv(c) and not _grid.is_point_solid(c):
				spots.append(c)
	var piled := {}
	drops = drops.filter(func(item):  # one of each kind that piles up
		var again: bool = item.pile_texture != null and piled.has(item)
		piled[item] = true
		return not again)
	var rolls := []  # each drop's: {} rolled as it lands
	rolls.resize(drops.size())
	rolls.fill({})
	if procured:
		drops.append(procured.part)
		rolls.append(Inventory.procured_rolls(procured, item_level))
	for i in drops.size():
		var pickup := spawn_item(drops[i], source.position, item_level, rolls[i], moves.get(drops[i], 1) if drops[i].pile_texture else 1)
		if not spots.is_empty():  # else boxed in: it stays where it came from
			pickup.pop_to(ground.map_to_local(spots.pick_random()) + Vector2(randf_range(-20, 20), randf_range(-10, 10)))

# One item let go from the inventory ({item, level, rolls}, Inventory.take_one): it hops from the robot
# to the floor under the mouse (the nearest open floor), and is loot like any other from then on
func drop_item(taken: Dictionary) -> void:
	if taken.is_empty():
		return
	var at := get_global_mouse_position()
	var cell := ground.local_to_map(at)
	if not _grid.is_in_boundsv(cell) or _grid.is_point_solid(cell):
		cell = _cell_nearest(cell, _open_cells)
		at = ground.map_to_local(cell)
	var pickup := spawn_item(taken.item, player.position, taken.level, taken.rolls)
	pickup.held_off = true
	pickup.pop_to(at)
	play_sound(taken.item.sound, at)

func random_cell_near(pos: Vector2, cells: int) -> Vector2:
	var offset := Vector2i(randi_range(-cells, cells), randi_range(-cells, cells))
	return ground.map_to_local(ground.local_to_map(pos) + offset)

func _unhandled_input(event: InputEvent) -> void:
	if building:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		var monster := _monster_at(get_global_mouse_position()) if event.button_index == MOUSE_BUTTON_LEFT and not event.shift_pressed else null
		if event.button_index == MOUSE_BUTTON_RIGHT or event.shift_pressed or monster:
			_fire_button = event.button_index  # _process keeps attacking while it is held
			_fire_target = monster
			_holding = false
			attack_requested.emit(monster.position if monster else get_global_mouse_position())
			return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_interact_target = null  # a new click replaces any chest being walked to
			var clicked := _interactable_at(get_global_mouse_position())
			if clicked:  # walk up to it; _process opens it on arrival
				_interact_target = clicked
				_holding = false
				player.follow(path_between(player.position, clicked.position))
				return
		_holding = event.pressed
		if event.pressed:
			_target_cell = Vector2i(-1, -1)
			_show_marker = true

# The living monster whose body is under `pos`, nearest first
func _monster_at(pos: Vector2) -> Monster:
	var best: Monster = null
	for node in objects.get_children().filter(func(n): return n is Monster and n.is_physics_processing()):
		var d: float = (node.position + node.sprite.position).distance_to(pos)
		if d < CLICK_RADIUS and (best == null or d < (best.position + best.sprite.position).distance_to(pos)):
			best = node
	return best

# The chest, waypoint or Bespoke part (anything with interact()) under `pos`, nearest first
func _interactable_at(pos: Vector2) -> Node2D:
	var best: Node2D = null
	for node in (objects.get_children() + _portals).filter(func(n): return n.has_method("interact") and n.can_interact()):
		var d: float = (node.position + node.sprite.position).distance_to(pos)
		if d < CLICK_RADIUS and (best == null or d < (best.position + best.sprite.position).distance_to(pos)):
			best = node
	return best

# What is under the mouse lights up. A monster shows its name and health and the cursor turns to a
# cross; a chest or waypoint turns it to a hand (or a "no" sign when it is locked and there is no key).
func _update_hover() -> void:
	if not visible or building:  # the other world (home / away) owns the cursor; the builder has its own
		return
	var over_ui := get_viewport().gui_get_hovered_control() != null
	var mouse := get_global_mouse_position()
	var now: Node2D = null
	if not over_ui:
		now = _monster_at(mouse)
		if not now:
			now = _interactable_at(mouse)
	if now != _hovered:
		if is_instance_valid(_hovered):
			_hovered.sprite.self_modulate = Color.WHITE
			if _hovered is Monster:
				_hovered.health_bar.set_hovered(false)
		_hovered = now
		if now:
			now.sprite.self_modulate = HOVER_TINT
			if now is Monster:
				now.health_bar.set_hovered(true)
	var cursor := Input.CURSOR_ARROW
	if not is_instance_valid(_hovered):  # freed with the level it was in
		_hovered = null
	elif _hovered is Monster:
		cursor = Input.CURSOR_CROSS
	else:
		cursor = Input.CURSOR_POINTING_HAND if _hovered.can_open() else Input.CURSOR_FORBIDDEN
	Input.set_default_cursor_shape(cursor)

# Close the home chest (its panel closing)
func close_stash() -> void:
	if _open_stash:
		_open_stash.close()

func _process(_delta: float) -> void:
	backdrop_clouds.material.set_shader_parameter("scroll", player.position * BACKDROP_PARALLAX)
	_update_hover()
	if is_instance_valid(_interact_target) and player.position.distance_to(_interact_target.position) < REACH:
		player.follow(PackedVector2Array())
		_interact_target.interact()
		_interact_target = null
	if _open_stash and player.position.distance_to(_open_stash.position) > REACH * 1.5:
		_open_stash.close()  # walked away
	if _fire_button != MOUSE_BUTTON_NONE and not Input.is_mouse_button_pressed(_fire_button):
		_fire_button = MOUSE_BUTTON_NONE  # let go (also when let go over the UI)
		_fire_target = null
	if _fire_button != MOUSE_BUTTON_NONE:  # the game only fires when the shot interval allows
		var alive := is_instance_valid(_fire_target) and _fire_target.is_physics_processing()
		attack_requested.emit(_fire_target.position if alive else get_global_mouse_position())
	if not _holding:
		return
	var cell := ground.local_to_map(get_global_mouse_position())
	if cell == _target_cell:
		return
	_target_cell = cell
	var path := path_between(player.position, get_global_mouse_position())
	player.follow(path)
	if _show_marker:  # once per click, where the player will actually stop
		_show_marker = false
		_add_to_floor(ClickMarker.new(), path[-1] if not path.is_empty() else player.position)

# A click on a monster's body (drawn above its feet) aims at the monster itself
const AIM_ASSIST_PX := 70.0

# Fires one bolt toward `target` (aim assist included). slow_percent > 0 makes it a chilling (frost) bolt;
# burst_radius > 0 a Napalm bolt, bursting into fire that wide on the first monster it hits; pierces: on through monsters.
func shoot(target: Vector2, damage: float, slow_percent := 0.0, chill_seconds := 0.0, element := &"physical", added := {},
		burst_radius := 0.0, pierces := false, burst_sound: AudioStream = null) -> void:
	for monster in objects.get_children().filter(func(n): return n.has_method("hit")):
		if (monster.position + monster.sprite.position).distance_to(target) < AIM_ASSIST_PX:
			target = monster.position
			break
	var direction := player.position.direction_to(target)
	player.aim(direction)
	var bolt := bolt_scene.instantiate()
	bolt.position = player.position
	bolt.direction = direction
	bolt.damage = damage
	bolt.slow_percent = slow_percent
	bolt.chill_seconds = chill_seconds
	bolt.element = element
	bolt.added = added
	bolt.is_wall = _is_wall
	bolt.pierces = pierces
	if burst_radius > 0.0:
		bolt.burst = func(at: Vector2):
			Music.play_sfx(burst_sound)
			fire_burst(at, burst_radius, damage, element, added)
	objects.add_child(bolt)

# Lightning Strike's target: the monster nearest the click (its body or its feet) within STRIKE_PICK_PX;
# null if there is none or it is more than `reach` from the player
const STRIKE_PICK_PX := 120.0

func strike_target(target: Vector2, reach: float) -> Node2D:
	var best: Node2D = null
	var best_px := STRIKE_PICK_PX
	for monster in objects.get_children().filter(func(n): return n.has_method("hit")):
		var px := minf((monster.position + monster.sprite.position).distance_to(target), monster.position.distance_to(target))
		if px < best_px:
			best = monster
			best_px = px
	if best and best.position.distance_to(player.position) <= reach:
		return best
	return null

# A bolt from the sky onto `monster` (Lightning Strike): it hits at once
func strike(monster: Node2D, damage: float, element := &"lightning", added := {}) -> void:
	player.aim(player.position.direction_to(monster.position))
	var bolt := LightningBolt.new()
	bolt.position = monster.position
	var screen_top: float = (get_viewport().get_canvas_transform().affine_inverse() * Vector2.ZERO).y
	bolt.from = Vector2(0, minf(screen_top - 40.0 - monster.position.y, -120.0))  # from above the top of the screen
	objects.add_child(bolt)
	monster.hit(damage, 0.0, 0.0, element, added)

# An arc from the player to `first` that splits in two at each monster it hits (Arc Fork)
func arc_fork(first: Node2D, damage: float, jumps: int, reach: float, element := &"lightning", added := {}) -> void:
	player.aim(player.position.direction_to(first.position))
	var fork := ArcFork.new()
	fork.damage = damage
	fork.jumps = jumps
	fork.reach = reach
	fork.element = element
	fork.added = added
	fork.monsters = objects.get_children().filter(func(n): return n.has_method("hit"))
	fork.layer = objects
	objects.add_child(fork)
	fork.start(player.position + ARC_FROM_PLAYER, first)

const ARC_FROM_PLAYER := Vector2(0, -60)  # where the robot's arcs start: its chest

# Riposte: an arc from the robot back at `attacker`, lightning damage
func arc_back(attacker: Node2D, damage: float) -> void:
	var bolt := LightningBolt.new()
	bolt.position = attacker.position + attacker.sprite.position
	bolt.from = player.position + ARC_FROM_PLAYER - bolt.position
	bolt.ground_flash = false
	objects.add_child(bolt)
	attacker.hit(damage, 0.0, 0.0, &"lightning")

# A tank's or scorpion's shell from `from` toward `at`; it hurts the player like a bite
func _fire_shell(from: Vector2, at: Vector2, shooter: Node2D) -> void:
	var shell := bolt_scene.instantiate()
	shell.hostile = true
	shell.position = from
	shell.direction = from.direction_to(at)
	shell.hit_player = player_bitten.emit.bind(shooter, shooter.bite)
	shell.is_wall = _is_wall
	objects.add_child(shell)

func _is_wall(pos: Vector2) -> bool:
	return walls.get_cell_source_id(ground.local_to_map(pos)) != -1

# A ring of frost from the player: hits and chills every monster it passes (Frozen Gale)
func frost_wave(radius: float, damage: float, slow_percent: float, chill_seconds: float, element := &"frost", added := {}) -> void:
	var wave := FrostWave.new()
	wave.element = element
	wave.added = added
	wave.radius = radius
	wave.damage = damage
	wave.slow_percent = slow_percent
	wave.chill_seconds = chill_seconds
	wave.targets = objects.get_children().filter(func(n): return n.has_method("hit"))
	_add_to_floor(wave, player.position)

# A ring of fire bursting out from `at` (Napalm): hits every monster it passes once
func fire_burst(at: Vector2, radius: float, damage: float, element := &"fire", added := {}) -> void:
	var wave := FrostWave.new()
	wave.shader = FrostWave.FIRE_SHADER
	wave.knockback = FIRE_KNOCKBACK
	wave.seconds = FIRE_BURST_SECONDS
	wave.element = element
	wave.added = added
	wave.radius = radius
	wave.damage = damage
	wave.slow_percent = 0.0
	wave.chill_seconds = 0.0
	wave.targets = objects.get_children().filter(func(n): return n.has_method("hit"))
	_add_to_floor(wave, at)

const FIRE_KNOCKBACK := 150.0
const FIRE_BURST_SECONDS := 0.35
# Fireball: a molten rock falls from the sky onto `monster`, following it as it falls, and hits it on landing,
# with `sound`
func fireball(monster: Node2D, damage: float, element := &"fire", added := {}, sound: AudioStream = null) -> void:
	player.aim(player.position.direction_to(monster.position))
	var rock := Meteor.new()
	rock.position = monster.position
	rock.target = monster
	rock.landed = func(_at: Vector2, struck: Node2D):  # the rock hands the monster back: a freed one can't be captured here
		Music.play_sfx(sound)
		if struck:
			struck.hit(damage, 0.0, 0.0, element, added)
	objects.add_child(rock)

# Text that floats up from above something standing at `pos` (e.g. "+10 XP" over a kill)
func float_text(pos: Vector2, text: String) -> void:
	var label := FloatingText.new()
	label.text = text
	label.position = pos + Vector2(0, -110)
	objects.add_child(label)

# Flat things (portal, click marker, frost wave) go just above the ground, under everything standing
func _add_to_floor(node: Node2D, pos: Vector2) -> void:
	node.position = pos
	add_child(node)
	move_child(node, ground.get_index() + 1)

func _clear() -> void:
	ground.clear()
	walls.clear()
	upper.clear()
	top.clear()
	fourth.clear()
	fifth.clear()
	_open_cells.clear()
	stop_walking()
	for child in objects.get_children():
		if not child in [walls, upper, top, fourth, fifth, player]:
			child.free()
	for portal in _portals:
		portal.free()
	_portals.clear()
	_home_props.clear()  # freed with the objects
	_home_stash = null
	if _home_edge:
		_home_edge.free()
		_home_edge = null
	portal_cell = Vector2i(-1, -1)

func _cell_nearest(target: Vector2i, cells: Array) -> Vector2i:
	var best: Vector2i = cells[0]
	for cell in cells:
		if cell.distance_squared_to(target) < best.distance_squared_to(target):
			best = cell
	return best

# Floor touching water becomes a rim, so pools have a deliberate edge
func _add_shore() -> void:
	for cell in ground.get_used_cells_by_id(0, theme.floor_tile):
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				if ground.get_cell_atlas_coords(cell + Vector2i(dx, dy)) == WATER:
					ground.set_cell(cell, 0, theme.shore_tile)

func _use_theme(world_theme: WorldTheme) -> void:
	theme = world_theme
	tint.color = theme.tint
	_set_mist(theme.mist_color)

# Cloud layers from dark to light, all in the mist colour
func _set_mist(mist: Color) -> void:
	var clouds: ShaderMaterial = backdrop_clouds.material
	clouds.set_shader_parameter("sky_color", Color(mist * 0.1, 1.0))
	clouds.set_shader_parameter("far_color", Color(mist * 0.35, 1.0))
	clouds.set_shader_parameter("mid_color", Color(mist * 0.6, 1.0))
	clouds.set_shader_parameter("near_color", Color(mist * 0.9, 1.0))

# Dim the world to `ambient` of the theme's light; the player's light (reaching `reach` px) brings it
# back up around them. ambient 1 = no darkness, no light. `light`: its colour (default the theme's).
func _set_darkness(ambient: float, reach: float, light := Color.TRANSPARENT) -> void:
	if light.a == 0.0:
		light = theme.tint
	tint.color = Color(light * ambient, 1.0)
	_lantern.enabled = ambient < 1.0
	_lantern.color = light
	_lantern.energy = 1.0 - ambient
	_lantern.texture_scale = reach / (LANTERN.width / 2.0)

# Chests stand only with a wall (or the map edge, not a cone) behind them on screen and open floor in
# front, so a tall wall never hides one. As many as chest_chance of the open cells would give.
# Chests only go where the player can walk to: in the largest connected area (trees and cones are
# already placed), so none ends up sealed in a pit or a pocket between walls.
func _place_chests(rng: RandomNumberGenerator, keep_clear: Dictionary) -> void:
	var area := _largest_area()
	var spots: Array[Vector2i] = _open_cells.filter(func(c): return not keep_clear.has(c) and area.has(c) and _is_chest_spot(c))
	var count := mini(roundi(chest_chance * _open_cells.size()), spots.size())
	for i in count:
		var cell: Vector2i = spots.pop_at(rng.randi() % spots.size())
		if _grid.is_point_solid(cell):  # a chest just placed next to it took a front cell
			continue
		var chest := chest_scene.instantiate()
		chest.position = ground.map_to_local(cell)
		chest.locked = rng.randf() < locked_chest_chance
		chest.refused.connect(func(): float_text(chest.position, "Needs a key"))
		chest.unlocked.connect(func(): float_text(chest.position, "Key used"))
		chest.get_node("LootDrop").dropped.connect(_pop_items)
		objects.add_child(chest)
		_grid.set_point_solid(cell, true)
		_face_open_side(rng, chest, cell)

# A wall right behind `cell` (up the screen) and nothing standing in front of it (down the screen)
func _is_chest_spot(cell: Vector2i) -> bool:
	if _grid.is_point_solid(cell):
		return false
	var walled := false
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var near := cell + Vector2i(dx, dy)
			var screen_y := (ground.map_to_local(near) - ground.map_to_local(cell)).y
			if screen_y > 0.0 and (not _grid.is_in_boundsv(near) or _grid.is_point_solid(near)):
				return false  # something in front could hide it
			if screen_y < 0.0 and absi(dx) + absi(dy) == 1 and _is_wall_cell(near):
				walled = true
	return walled

# A wall or the map edge (cones and trees are not walls)
func _is_wall_cell(cell: Vector2i) -> bool:
	if not _grid.is_in_boundsv(cell):
		return true
	return walls.get_cell_source_id(cell) != -1 and walls.get_cell_atlas_coords(cell) != theme.cone_tile

# Turn a chest with its back to the wall: it opens onto the free cell opposite a wall (one of them at
# random, if it stands in a corner)
func _face_open_side(rng: RandomNumberGenerator, chest: Node2D, cell: Vector2i) -> void:
	var free: Array[Vector2i] = []
	for d: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		if _is_wall_cell(cell - d) and _grid.is_in_boundsv(cell + d) and not _grid.is_point_solid(cell + d):
			free.append(d)
	if free.is_empty():  # _is_chest_spot() makes sure there is one
		free = [Vector2i.DOWN]
	var d: Vector2i = free[rng.randi() % free.size()]
	var toward := ground.map_to_local(cell + d) - ground.map_to_local(cell)  # on screen
	var opens_up := toward.y < 0.0
	chest.face(opens_up, (toward.x > 0.0) != opens_up)

# Steps from `start` to every walkable cell it connects to (cell -> steps)
func _walk_distances(start: Vector2i) -> Dictionary:
	var dist := {start: 0}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		for step in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = cell + step
			if not dist.has(next) and _grid.is_in_boundsv(next) and not _grid.is_point_solid(next):
				dist[next] = dist[cell] + 1
				queue.append(next)
	return dist

const CLEARING_CELLS := 2

# True if every cell within CLEARING_CELLS of `center` is walkable (in `reach`)
func _is_clearing(center: Vector2i, reach: Dictionary) -> bool:
	for dx in range(-CLEARING_CELLS, CLEARING_CELLS + 1):
		for dy in range(-CLEARING_CELLS, CLEARING_CELLS + 1):
			if not reach.has(center + Vector2i(dx, dy)):
				return false
	return true

# The biggest set of walkable cells that all connect to each other
func _largest_area() -> Dictionary:
	var seen := {}
	var best := {}
	for cell in _open_cells:
		if seen.has(cell) or _grid.is_point_solid(cell):
			continue
		var area := _walk_distances(cell)
		seen.merge(area)
		if area.size() > best.size():
			best = area
	return best

# Water and wall tiles block movement. Ground is shifted down half a cube and Walls up half a cube
# so a wall sits on top of the floor; each footprint is shifted back to match. Ground and Walls get
# their own copies of the tile set, so a tile can be a walkable shore in one theme and a wall in
# another: on the ground only water blocks; on the walls layer every tile placed there does.
func _add_tile_collision() -> void:
	var ground_set: TileSet = ground.tile_set.duplicate(true)
	var walls_set: TileSet = ground.tile_set.duplicate(true)
	ground.tile_set = ground_set
	walls.tile_set = walls_set
	_block(ground_set, [WATER], -ground.position.y, false)
	var source: TileSetAtlasSource = walls_set.get_source(0)
	var wall_tiles := []  # every piece blocks on the walls layer: the themes' and whatever is built at home
	for i in source.get_tiles_count():
		wall_tiles.append(source.get_tile_id(i))
	_block(walls_set, wall_tiles, -walls.position.y, true)

# A diamond footprint on each tile, shifted down by `shift` px to sit on the floor cell
func _block(tile_set: TileSet, tiles: Array, shift: float, sort_by_floor: bool) -> void:
	if tile_set.get_physics_layers_count() == 0:
		tile_set.add_physics_layer()
	var source: TileSetAtlasSource = tile_set.get_source(0)
	var half := Vector2(tile_set.tile_size) / 2
	var points := PackedVector2Array()
	for p in [Vector2(0, -half.y), Vector2(half.x, 0), Vector2(0, half.y), Vector2(-half.x, 0)]:
		points.append(p + Vector2(0, shift))
	for coords in tiles:
		var data := source.get_tile_data(coords, 0)
		if data.get_collision_polygons_count(0) == 0:
			data.add_collision_polygon(0)
		data.set_collision_polygon_points(0, 0, points)
		if sort_by_floor:
			data.y_sort_origin = int(shift)

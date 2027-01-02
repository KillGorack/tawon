class_name World
extends Node3D
## Builds a WorldLayout in 3D and runs what happens in it: a random world (generate) or the player's home (build_home).
## Left click (or hold) walks the player there, up to a chest or waypoint he then opens; left click on a monster, barrel or
## crate attacks it (hold to keep attacking); right click or Shift+click attacks toward the cursor (hold to keep firing). The game
## decides with which attack. Hovering a monster shows its name and health.

signal item_collected(item: ItemData, item_level: int, rolls: Dictionary, amount: int)
signal player_bitten(from: Vector3, attacker: Object, elements: Array)  # a bite or a shell; attacker may be freed by then; elements: Monster.bite
signal portal_entered(step: int)  # +1 down, 0 out of home
signal stash_opened
signal stash_closed
signal npc_talked
signal attack_requested(target: Vector3)  # the game picks what fires
signal monster_killed(monster: Monster)
signal monster_damaged(amount: float)

const PX := 64.0  # the 2D game's pixels in a metre: stats and data files keep its numbers

const SPIDER := preload("res://monsters/spider.tscn")
const BUG := preload("res://monsters/crystal_bug.tscn")
const SCORPION := preload("res://monsters/scorpion.tscn")
const TANK := preload("res://monsters/tank.tscn")
const INSOLITUS := preload("res://monsters/insolitus.tscn")
const INSOLITUS_GRADE := preload("res://monsters/grades/insolitus.tres")
const ARENA_CELLS := 20  # across, inside the water
const BUG_CHANCE := 0.33      # of the monsters on their own, and of the packs (boss and minions), that are bugs
const SCORPION_CHANCE := 0.2  # the same, for scorpions; the rest are spiders
const TANK_GUARD_CELLS := Vector2(3, 7)  # how far from the waypoint down a tank starts
const BOLT := preload("res://combat/bolt.tscn")
const METEOR := preload("res://combat/meteor.tscn")
const PICKUP := preload("res://items/pickup.tscn")
const WAY_DOWN_SECONDS := 0.8
const WAYPOINT := preload("res://props/waypoint.tscn")
const STASH := preload("res://props/stash.tscn")
const HEARTH := preload("res://props/hearth.tscn")
const NPC := preload("res://npcs/npc.tscn")
const NPC_FROM_START := 3  # cells: he never stands closer to where the player arrives
const QUEST_MARKER := preload("res://npcs/quest_marker.tscn")
const NPC_TURN := deg_to_rad(85)  # seen from an angle: straight at the camera (45) his thin limbs look flat
const CHEST := preload("res://props/chest.tscn")
const BOSS_CHEST := preload("res://props/boss_chest.tscn")
const BARREL := preload("res://props/barrel.tscn")
const CRATE := preload("res://props/crate.tscn")
const LAMP_POST := preload("res://props/lamp_post.tscn")
const EXPLOSION := preload("res://combat/explosion.tscn")
const ClickMarker := preload("res://level/click_marker.gd")
const FloatingText := preload("res://level/floating_text.gd")
const TREES: Array[PackedScene] = [preload("res://tiles/tree_oak.glb"), preload("res://tiles/tree_pine.glb")]
const TREE_TURNS := 16  # frames each kind has in the 2D tree sheet, a turn each
const TREE_TRUNK := 0.25
const TREE_MATERIALS := "res://tiles/materials/%s_%s.tres"

# How dark each layout is: the world's light away from the player (1 = as the theme has it), and how far (m) the lantern
# the player carries reaches. The tighter the layout, the darker.
const LAYOUT_LIGHT := {
	WorldLayout.Layout.OPEN: {ambient = 0.8, reach = 14.0},
	WorldLayout.Layout.WIDE_PATH: {ambient = 0.6, reach = 12.5},
	WorldLayout.Layout.PATH: {ambient = 0.35, reach = 9.4},
}
const HOME_REACH := 11.0  # the lantern's at home, when the mood dims it
const LANTERN_ENERGY := 3.0

const CORNERS: Array[Vector3] = [Vector3(1, 0, 1), Vector3(1, 0, -1), Vector3(-1, 0, 1), Vector3(-1, 0, -1)]
const CLEAR_STEP := 0.25  # metres into a straight walk before what is beside it counts: it may start pushed up against something
const CLICK_RADIUS := 60.0   # px on screen (more when zoomed in): how near a click must land to a monster's or chest's body
const STRIKE_RADIUS := 120.0  # px at the usual zoom: the same for the attacks that fall on one monster
const REACH := 1.7           # m: how close the player must be to open a chest
const AIM_ASSIST := 1.1      # m: a shot this near a monster aims at it
const CAMERA_FOLLOW := 10.0  # higher follows tighter
const ZOOM_USUAL := 13.0     # m of the world from the top of the screen to the bottom, before the wheel changes it
const ZOOM_RANGE := Vector2(5, 18)
const ZOOM_STEP := 1.1
const ZOOM_LIFT := 0.85      # m: zoomed all the way in, the view centers this high (his middle), not on his feet
const PACK_SPREAD_CELLS := 3  # how far from its boss a pack's minion starts
const SKY := 13.0            # m: where lightning comes from
const CHEST_HEIGHT := 0.95   # m: where the robot's arcs start
const FIRE_KNOCKBACK := 2.4
const FIRE_BURST_SECONDS := 0.35
const FIREBALL_BLAST := 0.6  # its explosion's size, of a barrel's
const FIREBALL_BURN := 0.8  # m: the mark it leaves
const BLAST_SOUND := preload("res://audio/sfx/napalm.ogg")
const BLAST_RADIUS := 200.0 / PX  # a barrel's or crate's
const CHARGE_REACH := 14.0  # m: a charged weapon's, about the whole screen at the usual zoom
const CHARGE_WAVE_SECONDS := 0.9  # to get there
const BLAST_DAMAGE := 2.0  # times that of the attack that set it off

@export var size := Vector2i(80, 80)
@export var monster_safe_cells := 12  # no monsters this close to the start

@onready var player: Player = $Player
@onready var camera: Camera3D = $Camera
@onready var _camera_offset := camera.position
@onready var _mist: MeshInstance3D = $Mist
@onready var _environment: Environment = $Environment.environment

static var zoom := ZOOM_USUAL  # what the wheel asks for, the same in every world; the camera's size follows it

var layout: WorldLayout
var _things: Node3D  # monsters, trees, shots, drops: everything but the player, freed with the world
var _walking := false
var _show_marker := false
var _fire_button := MOUSE_BUTTON_NONE  # held down to keep attacking
var _fire_target: Node3D  # the monster, barrel or crate clicked: attacks follow it while the button is held
var has_waypoint := false  # not in Insolitus's arena, until he is dead (the minimap's dot)
var _walking_to: Interactable  # a chest or waypoint clicked
var _hearth: Hearth  # at home only
var npc: Npc  # the one met in this world; null = none
var _open_stash: Stash  # the home chest while its panel is open
var building := false  # the home builder is open: it has the mouse and the camera (home_builder.gd)
var _home_props := {}  # cell -> the tree or lamp post the builder stood there
var _hovered: Node3D  # the target or interactable under the mouse

# --- building ---

## monsters: {count, health, speed, grades: {chances: {MonsterGrade: chance}, normal, boss}, skins: [MonsterSkin],
## tanks, tank_health, packs, pack_size: Vector2i, immunities: [chance of one, chance of two], immune_to: [elements every monster is immune
## to]}. size_scale: times `size` (a Depth Map's). forced: a WorldLayout.Layout (a Depth Map's), or -1 for the seed's own
func generate(world_seed: int, monsters: Dictionary, theme: WorldTheme, size_scale := 1.0, forced := -1) -> void:
	_build(WorldLayout.random(world_seed, Vector2i((Vector2(size) * size_scale).round()), theme, forced))
	var dark: Dictionary = LAYOUT_LIGHT[layout.layout]
	light(dark.ambient, dark.reach, theme.tint, theme.mist_color)
	_place_waypoint(1)
	for cell: Vector2i in layout.trees:
		_plant(cell, layout.trees[cell])
	_place_props()
	_spawn_monsters(monsters)
	_draw_monsters_once()

## Insolitus's arena: him alone in the middle. health and speed: a normal monster's at this depth
func generate_arena(health: float, speed: float, theme: WorldTheme) -> void:
	_build(WorldLayout.arena(ARENA_CELLS, theme))
	var dark: Dictionary = LAYOUT_LIGHT[layout.layout]
	light(dark.ambient, dark.reach, theme.tint, theme.mist_color)
	_place_props()
	var boss := _new_monster(INSOLITUS, {health = health, speed = speed, immunities = [0.0, 0.0], immune_to = []}, INSOLITUS_GRADE, null)
	_add_monster(boss, layout.size / 2)
	boss.died.connect(_open_way_down)
	for thing in _things.get_children():
		if thing is Chest:
			boss.died.connect(thing.unseal)
	_draw_monsters_once()

# Each takes a moment the first time it is drawn, and a pack comes into view together: all of them now, behind the black screen
func _draw_monsters_once() -> void:
	var meshes := []
	for monster: Monster in _things.get_children().filter(func(thing): return thing is Monster):
		meshes.append_array(monster.meshes)
	for mesh: MeshInstance3D in meshes:
		mesh.extra_cull_margin = 16384.0  # never out of view
	for i in 2:
		await get_tree().process_frame
	for mesh in meshes:
		if is_instance_valid(mesh):
			mesh.extra_cull_margin = 0.0

func build_home() -> void:
	_build(WorldLayout.home())
	_place_waypoint(0)
	_home_props = {}
	for cell: Vector2i in HomeLayout.props:
		_add_home_prop(cell)
	_wall_off(layout.edge())
	_mist.show()
	apply_home_mood()
	var stash: Stash = STASH.instantiate()
	stash.position = spot(HomeLayout.chest)
	stash.rotation.y = -PI / 2  # it opens toward the room
	stash.opened.connect(func(): _open_stash = stash; stash_opened.emit())
	stash.closed.connect(func(): _open_stash = null; stash_closed.emit())
	_things.add_child(stash)
	_hearth = _stand(HEARTH, HomeLayout.hearth)
	if building or not Quests.done().is_empty():  # in the builder always, to be moved
		_stand_npc(HomeLayout.npc)
		npc.offers = false

## The player is close enough to the hearth to heal
func by_the_hearth() -> bool:
	return _hearth != null and _hearth.warms(player.position)

## The home again after the builder changed it: whoever and whatever is in it stays where it is
func rebuild_home() -> void:
	var at := player.position
	var view := camera.position
	var view_size := camera.size
	var dropped := _things.get_children().filter(func(thing): return thing is Pickup)
	for pickup: Pickup in dropped:
		_things.remove_child(pickup)
	build_home()
	for pickup: Pickup in dropped:
		_things.add_child(pickup)
		if not layout.is_open(cell_at(pickup.position)):
			pickup.position = spot(layout.nearest_open(cell_at(pickup.position)))
	if layout.is_open(cell_at(at)):
		player.position = at
		player.rest()
	camera.position = view
	camera.size = view_size

## One cell redrawn as HomeLayout has it, while building (rebuild_home() makes it walkable or not, after)
func refresh_home_cell(cell: Vector2i) -> void:
	_draw_tile($Ground, Vector3i(cell.x, -1, cell.y), HomeLayout.tile(&"ground", cell))
	for level in HomeLayout.BLOCKS.size():
		_draw_tile($Walls, Vector3i(cell.x, level, cell.y), HomeLayout.tile(HomeLayout.BLOCKS[level], cell))
	if _home_props.has(cell) and not HomeLayout.props.has(cell):
		_home_props[cell].queue_free()
		_home_props.erase(cell)
	elif HomeLayout.props.has(cell) and not _home_props.has(cell):
		_add_home_prop(cell)

func _draw_tile(map: GridMap, at: Vector3i, tile: Vector2i) -> void:
	if tile == Tiles.NONE:
		map.set_cell_item(at, GridMap.INVALID_CELL_ITEM)
		return
	if not Tiles.id(tile) in map.mesh_library.get_item_list():
		Tiles.add(map.mesh_library, tile)
	map.set_cell_item(at, Tiles.id(tile))

func _add_home_prop(cell: Vector2i) -> void:
	var prop: Dictionary = HomeLayout.props[cell]
	if prop.kind == &"tree":
		_home_props[cell] = _plant(cell, prop.frame)
	else:
		_home_props[cell] = _stand(LAMP_POST, cell)
		_home_props[cell].get_node("Light").light_energy = _lamp_energy(_home_brightness())

func _home_brightness() -> float:
	return HomeLayout.mood.get("brightness", 1.0)

## The home's light, brightness and mist; the lamp posts glow as it gets darker
func apply_home_mood() -> void:
	var mist: Color = HomeLayout.mood.get("mist", layout.theme.mist_color)
	light(_home_brightness(), HOME_REACH, HomeLayout.mood.get("light", layout.theme.tint), mist)
	_mist.material_override.set_shader_parameter("mist", mist)
	for cell: Vector2i in _home_props:
		if HomeLayout.props[cell].kind == &"lamp":
			_home_props[cell].get_node("Light").light_energy = _lamp_energy(_home_brightness())

func _lamp_energy(ambient: float) -> float:
	return (1.0 - ambient) * LANTERN_ENERGY

# Nobody walks onto these cells: the home's floor ends there
func _wall_off(cells: Array[Vector2i]) -> void:
	var edge := StaticBody3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3.ONE * Tiles.CELL
	for cell in cells:
		var shape := CollisionShape3D.new()
		shape.shape = box
		shape.position = spot(cell)
		edge.add_child(shape)
	_things.add_child(edge)

func _build(plan: WorldLayout) -> void:
	if _things:
		_things.free()
	_things = Node3D.new()
	add_child(_things)
	layout = plan
	_open_stash = null
	npc = null
	has_waypoint = false
	stop_walking()

	$Ground.clear()
	$Walls.clear()
	$Ground.mesh_library = Tiles.library(_used([layout.ground]), [Tiles.WATER], Tiles.CELL)
	$Walls.mesh_library = Tiles.library(_used(layout.levels), _used([layout.walls]))
	for cell: Vector2i in layout.ground:
		$Ground.set_cell_item(Vector3i(cell.x, -1, cell.y), Tiles.id(layout.ground[cell]))
	for level in layout.levels.size():
		for cell: Vector2i in layout.levels[level]:
			$Walls.set_cell_item(Vector3i(cell.x, level, cell.y), Tiles.id(layout.levels[level][cell]))

	player.position = spot(layout.start)
	player.rest()
	camera.size = zoom
	camera.position = player.position + _view_from()

# Every different tile in these cell -> tile dictionaries
func _used(from: Array) -> Array[Vector2i]:
	var tiles := {}
	for cells: Dictionary in from:
		for tile: Vector2i in cells.values():
			tiles[tile] = true
	var list: Array[Vector2i] = []
	list.assign(tiles.keys())
	return list

## The world's light at `ambient` brightness, and the lantern's that makes up for it, `reach` metres
func light(ambient: float, reach: float, tint: Color, mist: Color) -> void:
	$Sun.light_color = tint
	$Sun.light_energy = ambient ** 2 * 1.4
	_environment.ambient_light_color = tint
	_environment.ambient_light_energy = ambient ** 2 * 0.8
	_environment.background_color = mist * 0.1
	_environment.background_energy_multiplier = ambient  # what the metal reflects
	var lantern: OmniLight3D = $Player/Lantern
	lantern.light_color = tint.lerp(Color(1, 0.85, 0.65), 0.5)
	lantern.light_energy = _lamp_energy(ambient)
	lantern.omni_range = reach

## `frame`: of the 2D tree sheet, which says the kind and how far it is turned
func new_tree(frame: int) -> Node3D:
	@warning_ignore("integer_division")
	var kind := frame / TREE_TURNS
	var tree := TREES[kind].instantiate()
	tree.rotation.y = (frame % TREE_TURNS) * TAU / TREE_TURNS
	var mesh: MeshInstance3D = tree.find_children("*", "MeshInstance3D")[0]
	for i in mesh.mesh.get_surface_count():
		mesh.set_surface_override_material(i, load(TREE_MATERIALS % [["tree_oak", "tree_pine"][kind], mesh.mesh.surface_get_material(i).resource_name]))
	return tree

func _plant(cell: Vector2i, frame: int) -> Node3D:
	var tree := new_tree(frame)
	tree.position = spot(cell)
	var trunk := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = CylinderShape3D.new()
	shape.shape.radius = TREE_TRUNK
	shape.position.y = 1.0
	trunk.add_child(shape)
	tree.add_child(trunk)
	_things.add_child(tree)
	return tree

func _place_waypoint(step: int) -> Waypoint:
	var waypoint: Waypoint = WAYPOINT.instantiate()
	waypoint.step = step
	waypoint.position = spot(layout.portal)
	waypoint.entered.connect(portal_entered.emit, CONNECT_DEFERRED)
	_things.add_child(waypoint)
	has_waypoint = true
	return waypoint

# Insolitus is dead: the waypoint down grows out of the floor
func _open_way_down() -> void:
	var waypoint := _place_waypoint(1)
	Puff.burst(_things, waypoint.position, Puff.SPARKS, &"lightning", 0.7)
	waypoint.scale = Vector3.ONE * 0.01
	waypoint.create_tween().tween_property(waypoint, "scale", Vector3.ONE, WAY_DOWN_SECONDS).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)

## Ned, somewhere in the open. The same world has him in the same place (its own dice: layout.rng rolls the monsters)
func place_npc(world_seed: int) -> void:
	var taken := {layout.portal: true}
	for thing in _things.get_children():
		if thing is Monster:
			taken[cell_at(thing.position)] = true
	var cells := layout.roomy_cells().filter(func(c): return not taken.has(c) and c.distance_to(layout.start) >= NPC_FROM_START)
	if not cells.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(world_seed)
		_stand_npc(cells[rng.randi() % cells.size()])

func _stand_npc(cell: Vector2i) -> void:
	npc = _stand(NPC, cell)
	npc.rotation.y = NPC_TURN
	npc.talked.connect(npc_talked.emit)
	layout.block_cell(cell)

func _place_props() -> void:
	for cell in layout.lamps:
		_stand(LAMP_POST, cell).get_node("Light").light_energy = _lamp_energy(LAYOUT_LIGHT[layout.layout].ambient)
	for cell: Vector2i in layout.chests:
		var sealed: bool = layout.chests[cell].sealed
		var chest: Chest = (BOSS_CHEST if sealed else CHEST).instantiate()
		chest.sealed = sealed
		chest.locked = layout.chests[cell].locked
		var toward: Vector2i = layout.chests[cell].toward
		chest.rotation.y = atan2(-toward.y, toward.x)  # its front is +X
		chest.position = spot(cell)
		chest.refused.connect(func(): float_text(chest.position, "Insolitus guards it" if chest.sealed else "Needs a key"))
		chest.unlocked.connect(func(): float_text(chest.position, "Key used"))
		chest.get_node("LootDrop").dropped.connect(pop_items)
		chest.get_node("LootDrop").dropped.connect(_drop_quest_things.bind(chest, true).unbind(4))
		_things.add_child(chest)
	_place_explosives(BARREL, layout.barrels, WorldLayout.BARREL_TURNS)
	_place_explosives(CRATE, layout.crates, WorldLayout.CRATE_TURNS)

func _place_explosives(scene: PackedScene, cells: Dictionary, turns: int) -> void:
	for cell: Vector2i in cells:
		var prop: Explosive = _stand(scene, cell)
		prop.rotation.y = cells[cell] * TAU / turns
		prop.exploded.connect(_blow_up.bind(cell))
		prop.get_node("LootDrop").dropped.connect(pop_items)

func _stand(scene: PackedScene, cell: Vector2i) -> Node3D:
	var node: Node3D = scene.instantiate()
	node.position = spot(cell)
	_things.add_child(node)
	return node

# A barrel or crate on `cell` was hit: it blows up, hurting the monsters around it (not the player, nor other barrels),
# and the cell is open again
func _blow_up(damage: float, added: Dictionary, cell: Vector2i) -> void:
	layout.clear_cell(cell)
	explode(spot(cell))
	Music.play_sfx(BLAST_SOUND)
	ring(&"fire", spot(cell), BLAST_RADIUS, damage * BLAST_DAMAGE, 0.0, 0.0, added, &"monsters")

func explode(at: Vector3, size_scale := 1.0) -> void:
	var explosion: Node3D = EXPLOSION.instantiate()
	explosion.position = at
	explosion.size = size_scale
	_things.add_child(explosion)

# --- monsters ---

func _spawn_monsters(monsters: Dictionary) -> void:
	var rng := layout.rng
	var grades: Dictionary = monsters.grades
	var far := layout.reach.keys().filter(func(cell): return cell.distance_to(layout.start) > monster_safe_cells and cell != layout.portal)
	for i in monsters.count:
		var grade: MonsterGrade = _pick(grades.chances, grades.normal)
		var monster := _new_monster(_roll_kind(), monsters, grade, _roll_skin(grade, monsters.skins))
		monster.bite = monster.immune
		_add_monster(monster, far[rng.randi() % far.size()])
	for i in monsters.packs:  # a boss, and normal minions in its skin on the cells around it
		var cell: Vector2i = far[rng.randi() % far.size()]
		var around := far.filter(func(c): return c != cell and c.distance_to(cell) <= PACK_SPREAD_CELLS)
		if around.is_empty():
			around = [cell]
		var skin := _roll_skin(grades.boss, monsters.skins)
		var kind := _roll_kind()
		var pack := [_new_monster(kind, monsters, grades.boss, skin)]
		for j in rng.randi_range(monsters.pack_size.x, monsters.pack_size.y):
			pack.append(_new_monster(kind, monsters, grades.normal, skin))
			pack[-1].display_name += " Minion"
		for monster: Monster in pack:
			monster.pack = pack
			monster.bite = pack[0].immune  # minions bite as their boss does
			_add_monster(monster, cell if monster == pack[0] else around[rng.randi() % around.size()])

	var guard := far.filter(func(c): return c.distance_to(layout.portal) >= TANK_GUARD_CELLS.x and c.distance_to(layout.portal) <= TANK_GUARD_CELLS.y)
	if guard.is_empty():
		guard = far
	for i in monsters.tanks:  # graded, skinned and immune like the rest, but alone
		var grade: MonsterGrade = _pick(grades.chances, grades.normal)
		var tank := _new_monster(TANK, monsters, grade, _roll_skin(grade, monsters.skins))
		tank.health = monsters.tank_health
		tank.bite = tank.immune
		_add_monster(tank, guard[rng.randi() % guard.size()])

# Which monster a lone one or a pack is
func _roll_kind() -> PackedScene:
	var roll := layout.rng.randf()
	if roll < BUG_CHANCE:
		return BUG
	return SCORPION if roll < BUG_CHANCE + SCORPION_CHANCE else SPIDER

# One of `chances` (thing -> chance) by its chance, or `leftover` with what's left
func _pick(chances: Dictionary, leftover: Resource) -> Resource:
	var roll := layout.rng.randf()
	for thing in chances:
		roll -= chances[thing]
		if roll < 0.0:
			return thing
	return leftover

# A skin for a monster of this grade, or none, by the grade's skin_chance
func _roll_skin(grade: MonsterGrade, skins: Array) -> MonsterSkin:
	if layout.rng.randf() >= grade.skin_chance:
		return null
	return skins[layout.rng.randi() % skins.size()]

# None, one or two elements a monster resists (Monster.IMMUNITIES), by monsters.immunities [one, two],
# plus any every monster has (monsters.immune_to)
func _roll_immunities(monsters: Dictionary) -> Array[StringName]:
	var roll := layout.rng.randf()
	var count := 2 if roll < monsters.immunities[1] else (1 if roll < monsters.immunities[0] + monsters.immunities[1] else 0)
	var elements: Array = Monster.IMMUNITIES.keys()
	var picked: Array[StringName] = []
	for i in count:
		picked.append(elements.pop_at(layout.rng.randi() % elements.size()))
	for element: StringName in monsters.immune_to:
		if not element in picked:
			picked.append(element)
	return picked

# Not yet in the world: set anything else on it, then _add_monster()
func _new_monster(kind: PackedScene, monsters: Dictionary, grade: MonsterGrade, skin: MonsterSkin) -> Monster:
	var monster: Monster = kind.instantiate()
	monster.health = monsters.health
	monster.speed_scale = monsters.speed
	monster.grade = grade
	monster.skin = skin
	monster.immune = _roll_immunities(monsters)
	monster.display_name = grade.roll_name(layout.rng, (skin.display_name + " " if skin else "") + monster.display_name)
	return monster

func _add_monster(monster: Monster, cell: Vector2i) -> void:
	monster.position = spot(cell)
	monster.world = self
	monster.bit.connect(func(from: Vector3): player_bitten.emit(from, monster, monster.bite))
	monster.died.connect(monster_killed.emit.bind(monster))
	monster.died.connect(_drop_quest_things.bind(monster, false))
	monster.damaged.connect(monster_damaged.emit)
	monster.get_node("LootDrop").dropped.connect(pop_items)
	_things.add_child(monster)

## The middle of a target (a monster, barrel or crate), where it is aimed at
static func body(target: Node3D) -> Vector3:
	return target.position + Vector3.UP * target.middle

# --- items ---

func _spawn_item(item: ItemData, at: Vector3, item_level: int, rolls: Dictionary, amount := 1, for_quest := false) -> Pickup:
	var pickup: Pickup = PICKUP.instantiate()
	pickup.item = item
	pickup.item_level = item_level
	pickup.rolls = rolls
	pickup.amount = amount
	pickup.for_quest = for_quest
	pickup.player = player
	pickup.position = at
	pickup.collected.connect(func(it: ItemData, _level: int, _rolls: Dictionary, taken: int): Music.play_sfx(it.sound_for(taken)))
	pickup.collected.connect(item_collected.emit)
	_things.add_child(pickup)
	return pickup

# Drops (from a LootDrop) hop out onto open floor next to where they came from
# (a Procured part, if one dropped, last). Coins of a kind come out as one pile.
## Drops hop out of `source` onto the floor around it
func pop_items(source: Node3D, drops: Array[ItemData], item_level: int, procured: ProcuredData) -> void:
	var moves := {}  # item -> how many dropped
	for item in drops:
		moves[item] = moves.get(item, 0) + 1
	for stream in ItemData.sounds_for(moves):  # each kind once; "many" (coins) for more than one
		Music.play_sfx(stream)
	for item: ItemData in moves:
		var piles: bool = item.pile_texture != null
		for i in 1 if piles else moves[item]:
			_spawn_item(item, source.position, item_level, {}, moves[item] if piles else 1).hop_to(_scatter(source.position))
	if procured:
		_spawn_item(procured.part, source.position, item_level, Inventory.procured_rolls(procured, item_level)).hop_to(_scatter(source.position))

# What the quests under way still need has its chance to drop from a monster, or a chest
func _drop_quest_things(source: Node3D, chest: bool) -> void:
	for thing in Quests.wanted():
		if thing.drops(chest):
			Music.play_sfx(thing.item.sound)
			_spawn_item(thing.item, source.position, 1, {}, 1, true).hop_to(_scatter(source.position))

# Somewhere on an open cell beside `at`
func _scatter(at: Vector3) -> Vector3:
	return random_spot_near(at, 1) + Vector3(randf_range(-0.3, 0.3), 0, randf_range(-0.3, 0.3))

## One item let go from the inventory ({item, level, rolls}, Inventory.take_one): it hops from the robot
## to the floor under the mouse (the nearest open floor), and is loot like any other from then on
func drop_item(taken: Dictionary) -> void:
	if taken.is_empty():
		return
	var at := mouse_on_floor()
	if not layout.is_open(cell_at(at)):
		at = spot(layout.nearest_open(cell_at(at)))
	var pickup := _spawn_item(taken.item, player.position, taken.level, taken.rolls)
	pickup.held_off = true
	pickup.hop_to(at)
	Music.play_sfx(taken.item.sound)

# --- cells and places ---

func cell_at(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / Tiles.CELL), floori(at.z / Tiles.CELL))

## The middle of a cell, on the floor
func spot(cell: Vector2i) -> Vector3:
	return Vector3(cell.x + 0.5, 0, cell.y + 0.5) * Tiles.CELL

## Points to walk through for something `clearance` metres wide each way: straight to `to` at any angle, turning only
## where something is in the way. Ends as near as it can get if `to` can't be reached.
func path_between(from: Vector3, to: Vector3, clearance: float) -> PackedVector3Array:
	var cells := layout.path_between(cell_at(from), cell_at(to))
	if cells.is_empty():  # in this very cell, or no cell nearer to it: as far over in this one as he fits
		return PackedVector3Array([_off_the_walls(to, clearance) if cell_at(from) == cell_at(to) else _within_cell(cell_at(from), to, clearance)])
	var points := PackedVector3Array()
	for i in cells.size():  # only where it turns
		if i == 0 or i == cells.size() - 1 or cells[i + 1] - cells[i] != cells[i] - cells[i - 1]:
			points.append(spot(cells[i]))
	if cells[-1] == cell_at(to):
		points[-1] = _off_the_walls(to, clearance)
	if _is_clear(from, points[-1], clearance):
		return PackedVector3Array([points[-1]])
	var path := PackedVector3Array()
	var here := from
	for i in points.size() - 1:
		if not _is_clear(here, points[i + 1], clearance):
			here = points[i]
			path.append(here)
	path.append(points[-1])
	return path

# Whether something that wide can walk straight from one spot to another
func _is_clear(from: Vector3, to: Vector3, clearance: float) -> bool:
	from = from.move_toward(to, CLEAR_STEP)
	for corner: Vector3 in CORNERS:
		var aside := corner * clearance
		if not layout.is_line_open(_in_cells(from + aside), _in_cells(to + aside)):
			return false
	return true

func _in_cells(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z) / Tiles.CELL

func _fits(at: Vector3, clearance: float) -> bool:
	for corner: Vector3 in CORNERS:
		if not layout.is_open(cell_at(at + corner * clearance)):
			return false
	return true

# `at`, or as near to it in its cell as something that wide can stand
func _off_the_walls(at: Vector3, clearance: float) -> Vector3:
	if _fits(at, clearance):
		return at
	return _within_cell(cell_at(at), at, clearance)

# The place in the cell nearest `at` where something that wide stays inside it
func _within_cell(cell: Vector2i, at: Vector3, clearance: float) -> Vector3:
	var room := Vector3.ONE * maxf(Tiles.CELL / 2 - clearance, 0.0)  # wider than a cell: its middle
	var middle := spot(cell)
	return middle + (at - middle).clamp(-room, room)

## The middle of an open cell at most `cells` away (`at` itself if there is none)
func random_spot_near(at: Vector3, cells: int) -> Vector3:
	var open: Array[Vector2i] = []
	for dx in range(-cells, cells + 1):
		for dy in range(-cells, cells + 1):
			var cell := cell_at(at) + Vector2i(dx, dy)
			if (dx != 0 or dy != 0) and layout.reach.has(cell):
				open.append(cell)
	return at if open.is_empty() else spot(open.pick_random())

func stops_shots(at: Vector3) -> bool:
	var cell := cell_at(at)
	return layout.walls.has(cell) or (layout.trees.has(cell) and at.distance_to(spot(cell)) < TREE_TRUNK * 1.5)

# --- mouse ---

## The mouse wheel: a step nearer or further
func zoom_by(steps: int) -> void:
	zoom = clampf(zoom * ZOOM_STEP ** -steps, ZOOM_RANGE.x, ZOOM_RANGE.y)

func reset_zoom() -> void:
	zoom = ZOOM_USUAL

# Where the camera stands from the player
func _view_from() -> Vector3:
	return _camera_offset + Vector3.UP * ZOOM_LIFT * clampf(inverse_lerp(ZOOM_USUAL, ZOOM_RANGE.x, zoom), 0.0, 1.0)

# How much bigger than at the usual zoom everything is drawn
func _magnified() -> float:
	return ZOOM_USUAL / camera.size

# Things drawn bigger are as easy to click; those drawn smaller don't get harder
func _click_radius() -> float:
	return CLICK_RADIUS * maxf(1.0, _magnified())

## `height`: metres above it instead (where shots fly)
func mouse_on_floor(height := 0.0) -> Vector3:
	return on_floor(get_viewport().get_mouse_position(), height)

func on_floor(screen: Vector2, height := 0.0) -> Vector3:
	return Plane(Vector3.UP, height).intersects_ray(camera.project_ray_origin(screen), camera.project_ray_normal(screen))

# The node of `group` whose middle is drawn nearest `at` (on screen), within `radius` px
func _nearest_on_screen(group: StringName, at: Vector2, radius: float) -> Node3D:
	var best: Node3D = null
	for node: Node3D in get_tree().get_nodes_in_group(group):
		var away := camera.unproject_position(node.position + Vector3.UP * node.middle).distance_to(at)
		if group == &"targets":  # a big one is as easy to click as it looks
			away /= maxf(1.0, node.radius / 0.6)
		if away < radius and (group == &"targets" or node.can_interact()):
			radius = away
			best = node
	return best

func _unhandled_input(event: InputEvent) -> void:
	if building:
		return
	var click := event as InputEventMouseButton
	if click == null or not click.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return
	if not click.pressed:
		if click.button_index == MOUSE_BUTTON_LEFT:
			_walking = false
		return
	var target := _nearest_on_screen(&"targets", click.position, _click_radius())
	if _fire_button == MOUSE_BUTTON_RIGHT:  # already attacking with the other button: this one walks
		target = null
	if click.button_index == MOUSE_BUTTON_RIGHT or click.shift_pressed or target:
		_fire_button = click.button_index
		_fire_target = target if click.button_index == MOUSE_BUTTON_LEFT and not click.shift_pressed else null
		return
	_walking_to = null  # a new walk replaces the one to a chest
	var thing: Interactable = _nearest_on_screen(&"interactables", click.position, _click_radius())
	if thing:  # walk up to it; _process opens it on arrival
		_walking_to = thing
		player.path = path_between(player.position, thing.position, player.clearance)
		return
	_walking = true
	_show_marker = true

## Drops any mouse walk or attack in progress
func stop_walking() -> void:
	_walking = false
	_fire_button = MOUSE_BUTTON_NONE
	_walking_to = null
	player.path.clear()

## The builder opens (the player waits where he stands) or closes
func set_building(on: bool) -> void:
	building = on
	stop_walking()
	_set_hovered(false)
	_hovered = null
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	player.hold(on)
	rebuild_home()

## Closes the home chest (its panel closing)
func close_stash() -> void:
	if _open_stash:
		_open_stash.close()

# A dash took him off the path he was walking: on to the same place from here
func _walk_on() -> void:
	if not player.path.is_empty():
		player.path = path_between(player.position, player.path[-1], player.clearance)

func _process(delta: float) -> void:
	if building:
		return
	var catch_up := 1.0 - exp(-CAMERA_FOLLOW * delta)
	camera.size = lerpf(camera.size, zoom, catch_up)
	camera.position = camera.position.lerp(player.get_global_transform_interpolated().origin + _view_from(), catch_up)
	_update_hover()
	if is_instance_valid(_walking_to) and player.position.distance_to(_walking_to.position) < REACH:
		var thing := _walking_to
		_walking_to = null
		player.path.clear()
		thing.interact()
	if _open_stash and player.position.distance_to(_open_stash.position) > REACH * 1.5:
		_open_stash.close()  # walked away
	if _fire_button != MOUSE_BUTTON_NONE:
		if Input.is_mouse_button_pressed(_fire_button):  # the game only fires when the shot interval allows
			var follow: bool = is_instance_valid(_fire_target) and _fire_target.alive()
			attack_requested.emit(_fire_target.position if follow else mouse_on_floor(Bolt.HEIGHT))
		else:  # let go (also when let go over the UI)
			_fire_button = MOUSE_BUTTON_NONE
	if _walking:
		player.path = path_between(player.position, mouse_on_floor(), player.clearance)
		if _show_marker:  # once per click, where the player will actually stop
			_show_marker = false
			var marker := ClickMarker.new()
			marker.position = player.path[-1] if not player.path.is_empty() else player.position
			_things.add_child(marker)

# What is under the mouse lights up. A monster shows its name and health and the cursor turns to a cross, as
# it does over a barrel or crate; a chest or
# waypoint turns it to a hand (or a "no" sign when it won't open).
func _update_hover() -> void:
	var now: Node3D = null
	if get_viewport().gui_get_hovered_control() == null:
		var mouse := get_viewport().get_mouse_position()
		now = _nearest_on_screen(&"targets", mouse, _click_radius())
		if now == null:
			now = _nearest_on_screen(&"interactables", mouse, _click_radius())
	if not is_instance_valid(_hovered):
		_hovered = null
	if now != _hovered:
		_set_hovered(false)
		_hovered = now
		_set_hovered(true)
	var cursor := Input.CURSOR_ARROW
	if _hovered and _hovered.is_in_group(&"targets"):
		cursor = Input.CURSOR_CROSS
	elif _hovered:
		cursor = Input.CURSOR_POINTING_HAND if _hovered.can_open() else Input.CURSOR_FORBIDDEN
	Input.set_default_cursor_shape(cursor)

func _set_hovered(on: bool) -> void:
	if _hovered is Monster:
		_hovered.health_bar.hovered = on
	elif _hovered:
		_hovered.hovered = on

# --- attacks: the game calls these, with every bonus already in the numbers (distances in metres) ---

# The target nearest a spot, within AIM_ASSIST
func _target_near(at: Vector3) -> Node3D:
	at.y = 0.0
	var best: Node3D = null
	var nearest := AIM_ASSIST
	for target: Node3D in get_tree().get_nodes_in_group(&"targets"):
		if target.position.distance_to(at) < nearest:
			nearest = target.position.distance_to(at)
			best = target
	return best

## One bolt toward `target` (aim assist included). slow_percent > 0 chills; burst_radius > 0 makes it a Napalm bolt,
## bursting into fire that wide on the first target it hits; pierces: on through them
func shoot(target: Vector3, damage: float, slow_percent := 0.0, chill_seconds := 0.0, element := &"physical", added := {},
		burst_radius := 0.0, pierces := false, burst_sound: AudioStream = null) -> void:
	var near := _target_near(target)
	var at := near.position if near else Vector3(target.x, 0, target.z)
	player.aim(player.position.direction_to(at))
	var muzzle := player.muzzle()
	var line := Vector3(at.x - muzzle.x, 0, at.z - muzzle.z)  # from the gun, which is off to his side
	var bolt: Bolt = BOLT.instantiate()
	bolt.direction = line.normalized() if line.dot(player.facing) > 0.5 else player.facing  # too near: straight ahead
	bolt.damage = damage
	bolt.slow_percent = slow_percent
	bolt.chill_seconds = chill_seconds
	bolt.element = element
	bolt.added = added
	bolt.pierces = pierces
	bolt.world = self
	if burst_radius > 0.0:
		bolt.burst = func(at: Vector3):
			Music.play_sfx(burst_sound)
			ring(&"fire", at, burst_radius, damage, 0.0, 0.0, added)
	_things.add_child(bolt)
	bolt.fire(player.position, muzzle, line.length())

## Whether nothing that stops a shot stands between two spots on the floor
func can_shoot(from: Vector3, to: Vector3) -> bool:
	var steps := ceili(from.distance_to(to) / (Tiles.CELL / 4.0))
	for i in range(1, steps):
		if stops_shots(from.lerp(to, float(i) / steps)):
			return false
	return true

## The warning on the floor before Insolitus's lightning
func mark_strike(at: Vector3, radius: float, seconds: float) -> StrikeMark:
	return StrikeMark.warn(_things, at, radius, seconds)

## A tank's or scorpion's shell from `muzzle` toward the player; it hurts him like a bite
func fire_shell(shooter: Monster, muzzle: Vector3) -> void:
	var shell: Bolt = BOLT.instantiate()
	shell.direction = shooter.position.direction_to(player.position)
	shell.hit_player = player_bitten.emit.bind(shooter, shooter.bite)
	shell.world = self
	_things.add_child(shell)
	shell.fire(Vector3(muzzle.x, 0, muzzle.z), muzzle, shooter.position.distance_to(player.position))

## The monster, barrel or crate nearest `target` as drawn on screen; null if there is none near or it is more than `reach` from the player
func strike_target(target: Vector3, reach: float) -> Node3D:
	var best := _nearest_on_screen(&"targets", camera.unproject_position(target), STRIKE_RADIUS * _magnified())
	return best if best and best.position.distance_to(player.position) <= reach else null

## A bolt from the sky onto `struck` (Lightning Strike): it hits at once
func strike(struck: Node3D, damage: float, element: StringName, added: Dictionary) -> void:
	player.aim(player.position.direction_to(struck.position))
	arc(struck.position + Vector3.UP * SKY, struck.position)
	FloorMark.leave(_things, struck.position, 0.9, &"lightning")
	struck.hit(damage, 0.0, 0.0, element, added)

## An arc from the player to `first` that splits in two at each target it hits
func arc_fork(first: Node3D, damage: float, jumps: int, reach: float, element: StringName, added: Dictionary) -> void:
	player.aim(player.position.direction_to(first.position))
	var fork := ArcFork.new()
	fork.damage = damage
	fork.jumps = jumps
	fork.reach = reach
	fork.element = element
	fork.added = added
	fork.world = self
	_things.add_child(fork)
	fork.start(player.position + Vector3.UP * CHEST_HEIGHT, first)

## Riposte: an arc from the robot back at `attacker`, lightning damage
func arc_back(attacker: Monster, damage: float) -> void:
	arc(player.position + Vector3.UP * CHEST_HEIGHT, body(attacker))
	attacker.hit(damage, 0.0, 0.0, &"lightning")

func arc(from: Vector3, to: Vector3) -> void:
	var bolt := Lightning.new()
	bolt.from = from
	bolt.to = to
	_things.add_child(bolt)

## Frozen Gale: a ring of frost from the player
func frost_wave(radius: float, damage: float, slow_percent: float, chill_seconds: float, added: Dictionary) -> void:
	ring(&"frost", player.position, radius, damage, slow_percent, chill_seconds, added)

## A ring growing out from `at`, hitting everything of the group `hits` it passes once
func ring(element: StringName, at: Vector3, radius: float, damage: float, slow_percent: float, chill_seconds: float, added: Dictionary,
		hits := &"targets") -> void:
	var wave := RingWave.new()
	wave.element = element
	wave.position = at
	wave.radius = radius
	wave.damage = damage
	wave.slow_percent = slow_percent
	wave.chill_seconds = chill_seconds
	wave.added = added
	wave.hits = hits
	if element == &"fire":
		wave.knockback = FIRE_KNOCKBACK
		wave.seconds = FIRE_BURST_SECONDS
	_things.add_child(wave)

## A charged weapon let go: a wave of `element` from the player over the whole screen, doing `damages` ({element: damage}) to
## every monster it passes. What dies of it adds nothing to the next charge (Monster.blasted)
func discharge(element: StringName, damages: Dictionary) -> void:
	player.cast()
	var wave := RingWave.new()
	wave.element = element
	wave.position = player.position
	wave.radius = CHARGE_REACH
	wave.seconds = CHARGE_WAVE_SECONDS
	wave.hits = &"monsters"
	wave.strike = func(monster: Monster):
		var at := body(monster)
		for part: StringName in damages:
			if part == &"lightning":
				arc(monster.position + Vector3.UP * SKY, at)
			Puff.burst(_things, at, Puff.SHARDS if part == &"frost" else Puff.SPARKS, part)
		monster.blasted = true
		monster.blast(damages)
		monster.blasted = not monster.alive()
	_things.add_child(wave)
	var dome := ShockDome.new()
	dome.element = element
	dome.position = player.position + Vector3.UP * CHEST_HEIGHT
	dome.radius = CHARGE_REACH
	dome.seconds = CHARGE_WAVE_SECONDS
	_things.add_child(dome)

## A molten rock falls from the sky onto `victim`, following it as it falls, and hits it on landing, with `sound`
func fireball(victim: Node3D, damage: float, element: StringName, added: Dictionary, sound: AudioStream) -> void:
	player.aim(player.position.direction_to(victim.position))
	var rock: Meteor = METEOR.instantiate()
	rock.position = victim.position
	rock.target = victim
	rock.landed = func(struck: Node3D):  # the rock hands it back: a freed one can't be captured here
		Music.play_sfx(sound)
		explode(rock.position, FIREBALL_BLAST)
		Puff.burst(_things, rock.position + Vector3.UP * 0.4, Puff.SPARKS, &"fire")
		FloorMark.leave(_things, rock.position, FIREBALL_BURN, &"fire")
		if struck:
			struck.hit(damage, 0.0, 0.0, element, added)
	_things.add_child(rock)

## Text that floats up from above something standing at `at` (e.g. "+10 XP" over a kill)
func float_text(at: Vector3, text: String) -> void:
	var label := FloatingText.new()
	label.text = text
	label.position = at + Vector3.UP * 1.9
	_things.add_child(label)

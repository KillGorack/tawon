extends Node
## Menu -> world at the saved depth. Waypoints only go a depth down; dying
## (or Alt+Q) returns to the menu and Play picks up at the same depth. Life carries between worlds;
## each depth down adds monsters.
## A Waypin takes the player home (the home chest); the world they left is kept, frozen,
## and the home portal brings them back to it exactly as it was. Esc only closes what is open. K opens the skill window. Keys 1-5 use the items on the belt.
## Left click on a monster, right click or Shift+click fires the selected attack (the plain Shot, or a learned one like Cold Snap); Tab
## or a click on its square switches attacks, and the mouse wheel zooms. E casts Frost Aegis once learned. Attacks and
## abilities may cost energy, which refills over time. XP comes from kills, chests and new depths.

@export var themes: Array[WorldTheme] = []  # cycled by depth: theme_for_depth()

@onready var away: World = $World      # the world being explored
@onready var home_world: World = $Home  # the home room; its own world so `away` can be kept
@onready var world := away        # whichever of the two the player is in: only that one is in the tree
@onready var ui = $UI/UI

const MENU_MUSIC := preload("res://audio/music/old_tower_inn.ogg")
const HOME_MUSIC := preload("res://audio/music/bards_tale.ogg")
const LEVEL_UP_SOUND := preload("res://audio/sfx/level_up.ogg")

# Each monster rolls a grade (normal / lieutenant / veteran by their chances at the depth) and maybe a
# skin; bosses only come with packs
const GRADES_DIR := "res://monsters/grades/"
const SKINS_DIR := "res://monsters/skins/"
const NORMAL_GRADE: MonsterGrade = preload("res://monsters/grades/normal.tres")
const BOSS_GRADE: MonsterGrade = preload("res://monsters/grades/boss.tres")
const HEARTH_SECONDS := 3.0  # by the hearth at home, from no life to full
# Insolitus waits in an arena on the way down from every ARENA_EVERY-th depth. It is no depth of its own: he is as strong
# as the one above it
const ARENA_EVERY := 25
# Tanks: from FIRST_TANK_DEPTH, TANK_WORLD_CHANCE of worlds have one guarding the waypoint down;
# TANK_HEALTH monsters' worth of health
const FIRST_TANK_DEPTH := 10
const TANK_WORLD_CHANCE := 0.33
const TANK_HEALTH := 5.0
const NED_WORLD_CHANCE := 0.33  # of the stitched worlds, while he has a quest for the player (QuestData.first_depth) or it is under way
# Packs: from FIRST_PACK_DEPTH one pack per world, and one more every DEPTHS_PER_EXTRA_PACK.
# A pack is a boss with PACK_SIZE normal minions around it, all in the boss's skin
const FIRST_PACK_DEPTH := 25
const DEPTHS_PER_EXTRA_PACK := 25
const PACK_SIZE := Vector2i(4, 6)
# Immunities: from FIRST_IMMUNE_DEPTH a monster may resist one element (ONE_IMMUNITY_CHANCE) or two
# (TWO_IMMUNITIES_CHANCE): see Monster.IMMUNITIES
const FIRST_IMMUNE_DEPTH := 25
const ONE_IMMUNITY_CHANCE := 0.125
const TWO_IMMUNITIES_CHANCE := 0.025

# Weapons (Stats.weapons) are fired with the attack button; buffs (Stats.buffs) are cast with their key.

var life := 0.0
var energy := 0.0
var _attack := 0             # index into Stats.weapons, follows Stats.attack (saved)
var _next_shot_ms := 0
var _ability_ready_ms := {}  # ability id -> when it can be cast again
var _potion_ready_ms := {}   # &"life" / &"energy" -> when that kind of potion works again
var coins_this_world := 0
var at_home := false
var _rebuild_away := false  # the stitched path's world is built again on the way out of home: after a map, or a depth picked
var _in_arena := false  # `away` is Insolitus's arena, below the path's depth
var _map_theme: WorldTheme  # the Depth Map being played's theme (null: the depth's own)
var _map_layout := -1  # and its world.gd Layout (-1: the seed's own)
var _builder: HomeBuilder  # while it is open
var _rehearsed := false  # everything has been drawn once (Rehearsal)
var _busy := false  # a screen fade is running: no input, no travel, no damage

func _ready() -> void:
	ui.play_pressed.connect(_start)
	ui.depth_chosen.connect(_go_to_depth)
	ui.slot_used.connect(use_slot)
	for w in [away, home_world]:
		w.item_collected.connect(_on_item_collected)
		w.player_bitten.connect(_on_player_bitten)
		w.portal_entered.connect(_on_portal_entered)
		w.stash_opened.connect(ui.show_inventory.bind(true))
		w.stash_closed.connect(ui.chest_closed)
		w.monster_damaged.connect(_steal_life)
		w.monster_killed.connect(_charge_up)  # before the XP, which saves it
		w.monster_killed.connect(func(monster: Monster): _gain_xp(Stats.XP_MONSTER * monster.level() * monster.xp_multiplier * DifficultyRamp.current().xp(Stats.world_depth()), monster.position))
		w.monster_killed.connect(Quests.on_kill)
		w.npc_talked.connect(_talk)
		w.attack_requested.connect(attack)
	Quests.goal_reached.connect(func(quest: QuestData): world.float_text(world.player.position, quest.title + " done"))
	Quests.thing_found.connect(func(item: ItemData): world.float_text(world.player.position, item.display_name + " found"))
	ui.reward_claimed.connect(_pay_quest)
	ui.talk_closed.connect(func(): world.process_mode = Node.PROCESS_MODE_INHERIT)
	Stats.leveled_up.connect(_on_leveled_up)
	Stats.changed.connect(_show_life)  # Vitality changes max life
	Stats.changed.connect(_check_attack)  # a reset can take away the selected attack
	Stats.changed.connect(_check_buff)    # ... or the selected buff; the first one learned is selected
	ui.skills_closed.connect(_close_skills)
	ui.ability_pressed.connect(func(i): cast(Stats.buffs[i]))
	ui.attack_cycled.connect(cycle_attack)
	ui.inventory_close_pressed.connect(_toggle_inventory)
	ui.shop_icon_pressed.connect(func(): world.close_stash(); ui.show_shop())
	ui.games_icon_pressed.connect(func(): world.close_stash(); ui.show_games())
	ui.transmuter_icon_pressed.connect(func(): world.close_stash(); ui.show_inventory(false, true))
	ui.skills_icon_pressed.connect(_open_skills)
	ui.build_icon_pressed.connect(_open_builder)
	ui.map_icon_pressed.connect(func(): world.close_stash(); ui.show_inventory(false, false, true))
	ui.map_open_pressed.connect(_open_map)
	ui.set_abilities(Stats.buffs)
	ui.reset_skills_pressed.connect(_reset_skills)
	ui.item_dropped.connect(func(where, key): world.drop_item(Inventory.take_one(where, key)))
	_show_menu("Press Play Game to choose a character.")

func _unhandled_input(event: InputEvent) -> void:
	if _busy or not world.is_inside_tree() or _builder:  # the builder takes its own input
		return
	if ui.depth_picker_open():
		if event.is_action_pressed(&"close"):
			ui.hide_depth_picker()
		return
	if ui.talk_open():
		if event.is_action_pressed(&"close"):
			ui.hide_talk()
		return
	if ui.skills_open():
		if event.is_action_pressed(&"close") or event.is_action_pressed(&"skills"):
			_close_skills()
		return
	if event.is_action_pressed(&"skills"):
		_open_skills()
	elif event.is_action_pressed(&"inventory"):
		_toggle_inventory()
	elif event.is_action_pressed(&"character"):
		_toggle_stats()
	elif event.is_action_pressed(&"close") and ui.panels_open():
		world.close_stash()
		ui.hide_inventory()
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		world.zoom_by(1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
	elif event.is_action_pressed(&"reset_zoom"):
		world.reset_zoom()
	elif event.is_action_pressed(&"change_buff"):  # before cycle_attack: Shift+Tab is a Tab too
		cycle_buff()
	elif event.is_action_pressed(&"cycle_attack"):
		cycle_attack()
	elif event.is_action_pressed(&"leave"):
		world.close_stash()
		ui.hide_inventory()
		_leave("You left depth %d with %d coins found. Play to return there." % [Stats.depth, coins_this_world])
	else:
		for buff in Stats.buffs:
			if (buff.innate or buff.id == Stats.buff) and event.is_action_pressed(Controls.ability_action(buff)):
				cast(buff)
				return
		for slot in Inventory.BELT_SLOTS:
			if event.is_action_pressed(StringName("belt_%d" % (slot + 1))):
				use_slot(slot)
				return

func _show_menu(message: String) -> void:
	_switch_to(null)
	Music.play(MENU_MUSIC)
	Music.play_ambience(null)
	ui.show_menu(message)

# Show and run one world (null: none). The other is out of the tree, so it waits exactly as it was
func _switch_to(target: World) -> void:
	for w: World in [away, home_world]:
		if w != target and w.is_inside_tree():
			remove_child(w)
	if target == null:
		return
	world = target
	if not world.is_inside_tree():
		add_child(world)
		move_child(world, 0)
	world.process_mode = Node.PROCESS_MODE_INHERIT
	world.stop_walking()
	ui.show_home_icons(world == home_world)
	_update_sound()

func _exit_tree() -> void:
	for w: World in [away, home_world]:
		if not w.is_inside_tree():
			w.queue_free()

# Home: its music. A world: its theme's ambience (worlds have no music yet). Called whenever the
# world changes, also when a portal builds a new one in place.
func _update_sound() -> void:
	Music.play(HOME_MUSIC if world == home_world else null)
	Music.play_ambience(away.layout.theme.ambience if world == away and away.layout else null)

# Out of the world to the menu through black; after a death, the death screen first
func _leave(menu_message: String, death_text := "") -> void:
	_busy = true
	world.process_mode = Node.PROCESS_MODE_DISABLED  # freeze it while the screen goes dark
	await ui.fade_out(1.0 if death_text else ui.FADE_SECONDS)
	if death_text:
		await ui.show_death(death_text)
	_show_menu(menu_message)
	await ui.fade_in()
	_busy = false

func _start() -> void:
	if _busy:
		return
	_busy = true
	await ui.fade_out()
	_end_map()  # Play: always the stitched path
	_rebuild_away = true  # the world at the path's depth waits behind the home portal
	life = _max_life()
	energy = Stats.value(&"max_energy")
	_check_attack()
	_go_home()  # Play starts at home, by the chest
	if not _rehearsed:
		_rehearsed = true
		await Rehearsal.play(home_world, NORMAL_GRADE, Stats.load_all(SKINS_DIR)[0])
	_show_life()
	await ui.fade_in()
	_busy = false

# step: +1 down, 0 out of home (first the depth to go to: ui's depth picker)
func _on_portal_entered(step: int) -> void:
	if step == 0:
		ui.show_depth_picker(Stats.depth, Stats.max_depth)
	else:
		_through_black(_travel.bind(step))

# The home portal's depth chosen: the kept world if it is the path's depth, else that depth's world again
func _go_to_depth(to: int) -> void:
	if to != Stats.depth:
		Stats.go_to_depth(to)
		_rebuild_away = true
	_through_black(_travel.bind(0))

# From one world to another (or a new one) while the screen is black
func _through_black(change: Callable) -> void:
	if _busy:
		return
	_busy = true
	world.process_mode = Node.PROCESS_MODE_DISABLED  # freeze it while the screen goes dark
	await ui.fade_out()
	change.call()
	world.process_mode = Node.PROCESS_MODE_INHERIT
	await ui.fade_in()
	_busy = false

func _travel(step: int) -> void:
	if at_home:
		at_home = false
		_switch_to(away)
		if _rebuild_away:  # after a map or a depth picked: the path's world at its depth (its seed)
			_rebuild_away = false
			coins_this_world = 0
			_build(Stats.seed_for(Stats.depth))
			return
		_show_place(away.layout.theme)
		ui.minimap.show_world(away, false)
		return
	if Stats.map_depth > 0:  # a map's waypoint: the map is done, home (the path's depth stays), orbs full
		_go_home()
		life = _max_life()
		energy = Stats.value(&"max_energy")
		_show_life()
		return
	if not _in_arena and Stats.depth % ARENA_EVERY == 0:
		_build_arena()
		return
	Stats.change_depth(step)
	_build(Stats.seed_for(Stats.depth))

func _build_arena() -> void:
	_in_arena = true
	var ramp := DifficultyRamp.current()
	var world_theme := theme_for_depth(Stats.depth)
	away.generate_arena(ramp.health(Stats.depth), ramp.speed(Stats.depth), world_theme)
	_show_place(world_theme)
	ui.minimap.show_world(away)
	_update_sound()

func _end_map() -> void:
	Stats.map_depth = 0
	Stats.map_mods = []
	_map_theme = null
	_map_layout = -1

# The minimap's corners: the world's name ("Ruins", or "Ember Depths Map" in a map) and its depth
func _show_place(world_theme: WorldTheme) -> void:
	ui.show_hud(world_theme.display_name + (" Map" if Stats.map_depth > 0 else ""), ("Below depth %d" if _in_arena else "Depth %d") % Stats.world_depth())

# The Map Table's Open: its map is spent, and that depth's world is played; it ends at home
func _open_map() -> void:
	var rolls := Inventory.take_map()
	if rolls.is_empty():
		return
	ui.hide_inventory()
	Stats.map_depth = rolls.depth
	Stats.map_mods = Inventory.map_mods(rolls)
	_map_theme = Inventory.map_theme(rolls)
	_map_layout = rolls.layout
	_through_black(func():
		at_home = false
		coins_this_world = 0
		_switch_to(away)
		_build(rolls.seed))  # its own world, the same for its copies

func _build(world_seed: int) -> void:
	_in_arena = false
	var depth := Stats.world_depth()
	@warning_ignore("integer_division")
	var monsters := {
		count = DifficultyRamp.current().monster_count(depth),
		health = DifficultyRamp.current().health(depth),
		grades = _grades_at(depth),
		skins = Stats.load_all(SKINS_DIR),
		packs = 1 + (depth - FIRST_PACK_DEPTH) / DEPTHS_PER_EXTRA_PACK if depth >= FIRST_PACK_DEPTH else 0,
		pack_size = PACK_SIZE,
		immunities = [ONE_IMMUNITY_CHANCE, TWO_IMMUNITIES_CHANCE] if depth >= FIRST_IMMUNE_DEPTH else [0.0, 0.0],
	}
	var mods := Stats.map_mods  # a Depth Map's modifiers make it harder
	monsters.count = roundi(monsters.count * MapMod.product(mods, &"monster_count"))
	monsters.health *= MapMod.product(mods, &"monster_health")
	monsters.speed = DifficultyRamp.current().speed(depth) * MapMod.product(mods, &"monster_speed")
	monsters.packs += int(MapMod.sum(mods, &"extra_packs"))
	monsters.pack_size += Vector2i.ONE * int(MapMod.sum(mods, &"extra_minions"))
	for grade in monsters.grades.chances:
		monsters.grades.chances[grade] *= MapMod.product(mods, &"elite_chance")
	monsters.immune_to = mods.map(func(m): return m.immune_to).filter(func(e): return e != &"")
	monsters.tanks = 1 if depth >= FIRST_TANK_DEPTH and _has_tanks(world_seed) else 0
	monsters.tanks += int(MapMod.sum(mods, &"extra_tanks"))
	monsters.tank_health = monsters.health * TANK_HEALTH
	var world_theme: WorldTheme = _map_theme if _map_theme else theme_for_depth(depth)
	away.generate(world_seed, monsters, world_theme, MapMod.product(mods, &"size"), _map_layout)
	if Stats.map_depth == 0:
		_meet_ned(world_seed)
	_show_place(world_theme)
	ui.minimap.show_world(away)
	_update_sound()

func theme_for_depth(depth: int) -> WorldTheme:
	return themes[(depth - 1) % themes.size()]

# Whether this world has tanks (the same answer every time for the same world)
func _has_tanks(world_seed: int) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed
	return rng.randf() < TANK_WORLD_CHANCE

# Ned is in some worlds (the same answer every time for the same world); with a reward to hand over he waits at home (World.build_home)
func _meet_ned(world_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([world_seed, "ned"])
	if (Quests.offered() or not Quests.unfinished().is_empty()) and rng.randf() < NED_WORLD_CHANCE:
		away.place_npc(world_seed)

# He talks: the world pauses
func _talk() -> void:
	world.process_mode = Node.PROCESS_MODE_DISABLED
	ui.show_talk(world.npc)

# The grades: each with its chance at this depth (normal takes what's left), plus normal and boss
func _grades_at(depth: int) -> Dictionary:
	var chances := {}
	for grade in Stats.load_all(GRADES_DIR):
		chances[grade] = grade.chance_at(depth)
	return {chances = chances, normal = NORMAL_GRADE, boss = BOSS_GRADE}

func _go_home() -> void:
	if Stats.map_depth > 0:  # coming home ends a map
		_end_map()
		_rebuild_away = true
	at_home = true
	_switch_to(home_world)
	home_world.build_home()
	ui.show_hud("Home")
	ui.minimap.show_world(home_world)

# The Build icon at home: the builder takes over the screen
func _open_builder() -> void:
	home_world.close_stash()
	ui.hide_inventory()
	home_world.set_building(true)
	ui.visible = false
	_builder = HomeBuilder.new()
	_builder.world = home_world
	_builder.themes = themes
	_builder.done.connect(_close_builder)
	home_world.add_child(_builder)

func _close_builder() -> void:
	_builder.queue_free()
	_builder = null
	home_world.set_building(false)
	ui.visible = true
	ui.minimap.show_world(home_world)

func _on_item_collected(item: ItemData, item_level: int, rolls: Dictionary, amount: int) -> void:
	Inventory.add(item, amount, item_level, rolls)
	if item.currency:
		coins_this_world += amount

# Uses one from a belt slot (the only place things are used from). Potions only when they would help
# (life or energy not full), so none are wasted; the Waypin only away from home.
func use_slot(index: int) -> void:
	var item := Inventory.item_in(Inventory.BELT, index)
	if item == null:
		return
	# a pink potion does both: each half that would help and is off cooldown
	var heals := item.life > 0 and life < _max_life() and _potion_ready(&"life")
	var fills := item.energy > 0 and energy < Stats.value(&"max_energy") and _potion_ready(&"energy")
	if (heals or fills) and Inventory.remove_from_belt(index):
		if heals:
			_start_potion_cooldown(&"life")
			life = minf(life + item.life, _max_life())
			_show_life()
		if fills:
			_start_potion_cooldown(&"energy")
			energy = minf(energy + item.energy, Stats.value(&"max_energy"))
	elif item.teleports_home and not at_home and Inventory.remove_from_belt(index):
		_through_black(_go_home)
	elif item.opens_locks:  # spent by clicking a locked chest, not here
		world.float_text(world.player.position, "Click a locked chest to use a key")
		return
	else:
		return
	Music.play_sfx(item.sound)  # the potion's bottle sound

func _potion_ready(kind: StringName) -> bool:
	return Time.get_ticks_msec() >= _potion_ready_ms.get(kind, 0)

func _start_potion_cooldown(kind: StringName) -> void:
	_potion_ready_ms[kind] = Time.get_ticks_msec() + int(Stats.value(&"potion_cooldown") * 1000)

func _buff(id: StringName) -> BuffSettings:
	return Stats.buffs[Stats.buffs.find_custom(func(b): return b.id == id)]

# Share of damage a defensive buff takes away now (its reduction_per_level by its skill level, up to its max_reduction)
func _reduction(id: StringName) -> float:
	var buff := _buff(id)
	return minf(buff.reduction_per_level * Stats.ability_level(buff), buff.max_reduction)

# A bite is split evenly between its elements (the monster's immunities; none = physical), each cut by
# the player's resistance to it. Frost Aegis takes a share of it away (reduction_per_level per level).
# attacker is untyped: it may have died (been freed) before its bite landed
func _on_player_bitten(from: Vector3, attacker, elements: Array) -> void:
	if life <= 0 or _busy:
		return
	if not world.player.hurt(from):
		return
	var through := 0.0  # share of the bite that gets through the resistances
	for element in elements if not elements.is_empty() else [&"physical"]:
		through += Stats.damage_taken(element) / maxi(elements.size(), 1)
	var damage := DifficultyRamp.current().damage(Stats.world_depth()) * through * MapMod.product(Stats.map_mods, &"monster_damage")
	if is_instance_valid(attacker) and attacker is Monster:
		damage *= attacker.grade.damage
	if world.player.has_buff(&"frost_aegis"):
		damage *= 1.0 - _reduction(&"frost_aegis")
	if world.player.has_buff(&"riposte"):  # takes some away, and arcs lightning back at the attacker
		damage *= 1.0 - _reduction(&"riposte")
		var riposte := _buff(&"riposte")
		if is_instance_valid(attacker) and attacker.alive():
			world.arc_back(attacker, Stats.value(riposte.stat(&"damage")) * Stats.value(&"damage") * Stats.power(riposte))
	life -= damage
	_show_life()
	if life <= 0 and Stats.map_depth > 0:
		_die_in_map.call_deferred()
	elif life <= 0:
		_leave.call_deferred("Play to return to depth %d." % Stats.depth,
			"Depth %d  -  %d coins found" % [Stats.depth, coins_this_world] + _pay_for_death())

# What dying costs (DifficultyRamp's Death): the charge, some XP, never a level, and each worn gem may break (more
# likely when there was no XP into the level left to lose); the death screen's lines for it ("" for nothing lost)
func _pay_for_death() -> String:
	var ramp := DifficultyRamp.current()
	var lines := PackedStringArray()
	var gem_break := ramp.death_gem_break_at_zero if Stats.xp == 0 else ramp.death_gem_break
	if Stats.charge > 0.0:
		lines.append("Charge lost")
		Stats.empty_charge()
	var lost := Stats.lose_xp(ramp.death_xp_loss)
	if lost > 0:
		lines.append("%d XP lost" % lost)
	var broken := Inventory.break_gems(gem_break)
	if not broken.is_empty():
		lines.append("Shattered: " + ", ".join(broken.map(func(gem): return gem.display_name)))
	return "\n" + "\n".join(lines) if not lines.is_empty() else ""

# Dying in a map: home, the map lost (the stitched path is as it was), life full again
func _die_in_map() -> void:
	_busy = true
	world.process_mode = Node.PROCESS_MODE_DISABLED
	await ui.fade_out(1.0)
	await ui.show_death("Map depth %d  -  %d coins found" % [Stats.map_depth, coins_this_world] + _pay_for_death())
	life = _max_life()
	_show_life()
	_go_home()
	await ui.fade_in()
	_busy = false

func _gain_xp(base: float, where: Vector3) -> void:
	var amount := roundi(base * MapMod.product(Stats.map_mods, &"experience"))  # a Depth Map's modifiers
	Stats.add_xp(amount)
	world.float_text(where, "+%d XP" % amount)

# The reward goes into his pockets; what doesn't fit, onto the floor beside him
func _pay_quest(quest: QuestData) -> void:
	Quests.hand_in(quest)
	if quest.xp > 0:
		_gain_xp(quest.xp, world.player.position)
	var given := quest.items()
	for stream in ItemData.sounds_for(given):
		Music.play_sfx(stream)
	for item: ItemData in given:
		var left: Array[ItemData] = []
		left.resize(given[item] - Inventory.add(item, given[item]))
		left.fill(item)
		if not left.is_empty():
			world.pop_items(world.player, left, Stats.depth, null)

func _max_life() -> float:
	return Stats.value(&"max_life")

func _show_life() -> void:
	ui.set_life(life, _max_life())

# Life steal: a share of the damage dealt comes back as life
func _steal_life(damage: float) -> void:
	if life > 0 and Stats.value(&"life_steal") > 0:
		life = minf(life + damage * Stats.value(&"life_steal") / 100.0, _max_life())
		ui.set_life_now(life, _max_life())

func _on_leveled_up(_level: int) -> void:
	Music.play_sfx(LEVEL_UP_SOUND)
	if world.is_inside_tree():
		world.player.level_up_flash()

# The inventory (I) and the character stats (C) do not pause; closing the inventory at the home chest
# closes the chest too, and so does opening the stats (they take its side)
func _toggle_inventory() -> void:
	if ui.inventory_open():
		world.close_stash()
		ui.close_inventory()
	else:
		ui.show_inventory(false)

func _toggle_stats() -> void:
	if ui.stats_open():
		ui.hide_stats()
	else:
		ui.show_stats()  # first: the chest's panel is gone before the chest closes
		world.close_stash()

# The skill window pauses the world
func _open_skills() -> void:
	world.process_mode = Node.PROCESS_MODE_DISABLED
	ui.show_skills()

func _close_skills() -> void:
	ui.hide_skills()
	world.process_mode = Node.PROCESS_MODE_INHERIT

func _process(delta: float) -> void:
	if not (world.is_inside_tree() and world.can_process()):
		return
	energy = minf(energy + Stats.value(&"energy_regen") * delta, Stats.value(&"max_energy"))
	var regen := Stats.value(&"life_regen")  # Recoup
	if world.player.has_buff(&"warmth"):  # Warmth: a share of max life each second
		var warmth := _buff(&"warmth")
		var heal := Stats.value(warmth.stat(&"heal"))
		regen += _max_life() * (minf(heal, warmth.max_heal) if warmth.max_heal > 0.0 else heal) / 100.0
	if life > 0 and life < _max_life() and world.by_the_hearth():
		regen += _max_life() / HEARTH_SECONDS
		if not world.player.has_buff(&"hearth"):  # its mark, until he is healed
			world.player.buff(&"hearth", Hearth.COLOR, (1.0 - life / _max_life()) * HEARTH_SECONDS)
	if life > 0 and life < _max_life() and regen > 0:
		life = minf(life + regen * delta, _max_life())
		ui.set_life_now(life, _max_life())
	var now := Time.get_ticks_msec()
	ui.set_energy(energy, Stats.value(&"max_energy"))
	var states := []
	for b in Stats.buffs:  # Dash and the selected buff are shown
		states.append({learned = Stats.has_ability(b) and (b.innate or b.id == Stats.buff), ready_in_ms = _ability_ready_ms.get(b.id, 0) - now,
			cooldown_ms = Stats.value(b.stat(&"cooldown")) * 1000.0,
			enough_energy = energy >= Stats.cost(b)})
	ui.update_abilities(states)
	var charged := range(Stats.weapons.size()).filter(func(i): return _is_charged(i) and Stats.knows(Stats.weapons[i].id))
	ui.update_charge(null if charged.is_empty() else Stats.weapons[_attack if _attack in charged else charged[0]], Stats.charge)

# True (and takes it) if there is enough energy
func _spend_energy(cost: float) -> bool:
	if energy < cost:
		return false
	energy -= cost
	return true

# ------------------------------------------------------------------ attacks and abilities

# The attacks Tab cycles through: the skill attacks learned, or the plain Shot until there are any
# (after that the Shot only fires on its own, when the selected attack lacks the energy: attack()),
# and the charged weapons only while they are full
func _learned_attacks() -> Array:
	var skills := range(Stats.weapons.size()).filter(func(i): return Stats.weapons[i].id != &"" and Stats.knows(Stats.weapons[i].id))
	var usual := skills.filter(func(i): return not _is_charged(i))
	if usual.is_empty():
		usual = [_shot()]
	return usual + (skills.filter(_is_charged) if Stats.charge >= 1.0 else [])

func _is_charged(i: int) -> bool:
	return Stats.weapons[i].kind == WeaponSettings.Kind.CHARGE

# The plain Shot's index in Stats.weapons: free, always there
func _shot() -> int:
	return Stats.weapons.find_custom(func(w): return w.id == &"")

# The next learned attack (saved, so it is still selected next time)
func cycle_attack() -> void:
	var learned := _learned_attacks()
	var at := learned.find(_attack)
	Stats.select_attack(Stats.weapons[learned[(at + 1) % learned.size()]].id)  # -> _check_attack

var _usual_attack := -1  # the last one selected that isn't a charged weapon: back to it once that is let go

# The saved attack. If Tab no longer offers it (a charged weapon let go, a reset, or the saved Shot once
# a skill attack is learned): the usual one, or the first one learned
func _check_attack() -> void:
	var saved := Stats.weapons.find_custom(func(w): return w.id == Stats.attack)
	var learned := _learned_attacks()
	_attack = saved if saved in learned else (_usual_attack if _usual_attack in learned else learned[0])
	if not _is_charged(_attack):
		_usual_attack = _attack
	if Stats.weapons[_attack].id != Stats.attack:
		Stats.select_attack(Stats.weapons[_attack].id)  # calls back here once, then matches
		return
	ui.show_attack(Stats.weapons[_attack], learned.size() > 1)

# The buffs learned (not Dash), in their order
func _learned_buffs() -> Array:
	return Stats.buffs.filter(func(b): return not b.innate and Stats.knows(b.id))

# Next learned buff for the buff key (saved, so it is still selected next time)
func cycle_buff() -> void:
	var learned := _learned_buffs()
	if learned.size() > 1:
		var at := learned.find_custom(func(b): return b.id == Stats.buff)
		Stats.select_buff(learned[posmod(at + 1, learned.size())].id)

# The saved buff, or the first learned one if it is no longer learned (after a reset), or none
func _check_buff() -> void:
	var learned := _learned_buffs()
	if learned.any(func(b): return b.id == Stats.buff):
		return
	var first: StringName = learned[0].id if not learned.is_empty() else &""
	if first != Stats.buff:
		Stats.select_buff(first)  # calls back here once, then matches

# Fires the selected attack toward `target`, if the shot interval has passed and its energy is there
func attack(target: Vector3) -> void:
	var now := Time.get_ticks_msec()
	if now < _next_shot_ms:
		return
	var w := Stats.weapons[_attack]
	var n := Stats.attack_numbers(w)
	if energy < n.energy or (w.kind == WeaponSettings.Kind.CHARGE and at_home):  # not enough for the selected attack (or a charged one, at home): the free Shot fires instead
		w = Stats.weapons[_shot()]
		n = Stats.attack_numbers(w)
	var reach: float = n.radius / World.PX  # metres
	var struck: Node3D = null  # STRIKE, FORK and METEOR: the monster or barrel it falls on, or the first one the arc hits
	if w.kind in [WeaponSettings.Kind.STRIKE, WeaponSettings.Kind.FORK, WeaponSettings.Kind.METEOR]:
		struck = world.strike_target(target, reach)
		if struck == null:
			world.float_text(world.player.position, "Out of reach")
			_next_shot_ms = now + 500
			return
	if not _spend_energy(n.energy):
		world.float_text(world.player.position, "No energy")
		_next_shot_ms = now + 500  # don't repeat the message on every click
		return
	_next_shot_ms = now + int(n.cooldown * 1000)
	if not w.kind in [WeaponSettings.Kind.METEOR, WeaponSettings.Kind.NAPALM]:  # those sound as they hit
		Music.play_sfx(w.sound)
	var element := w.element if w.element != &"" else &"physical"
	match w.kind:
		WeaponSettings.Kind.RING:  # around the player: the target doesn't matter
			world.frost_wave(reach, n.damage, n.slow, n.chill, n.added)
		WeaponSettings.Kind.STRIKE:
			world.strike(struck, n.damage, element, n.added)
		WeaponSettings.Kind.FORK:
			world.arc_fork(struck, n.damage, n.jumps, reach, element, n.added)
		WeaponSettings.Kind.NAPALM:
			world.shoot(target, n.damage, 0.0, 0.0, element, n.added, reach, false, w.sound)
		WeaponSettings.Kind.CHARGE:
			Stats.empty_charge()
			world.discharge(element, {element: n.damage}.merged(n.added))
		WeaponSettings.Kind.METEOR:
			world.fireball(struck, n.damage, element, n.added, w.sound)
		_:
			world.shoot(target, n.damage, n.slow, n.chill, element, n.added, 0.0, w.pierces)

func cast(buff: BuffSettings) -> void:
	var now := Time.get_ticks_msec()
	if not Stats.has_ability(buff) or now < _ability_ready_ms.get(buff.id, 0) or not _spend_energy(Stats.cost(buff)):
		return
	_ability_ready_ms[buff.id] = now + int(Stats.value(buff.stat(&"cooldown")) * 1000)
	Music.play_sfx(buff.sound)
	if buff.id == &"dash":  # toward the mouse
		world.player.dash(world.player.position.direction_to(world.mouse_on_floor()),
			Stats.value(buff.stat(&"distance")) / World.PX, Stats.value(buff.stat(&"seconds")))
	else:
		world.player.cast()
		world.player.buff(buff.id, Bolt.COLORS[buff.element], Stats.value(buff.stat(&"seconds")))

# A kill's part of the charge (none for what the charged weapon itself killed)
func _charge_up(monster: Monster) -> void:
	var was := Stats.charge
	if not monster.blasted:
		Stats.add_charge(monster.grade.xp)
	if was < 1.0 and Stats.charge >= 1.0:
		world.float_text(world.player.position, "Charge ready")
		_check_attack()  # Tab offers it now

# Spends one Reset Token to get every skill point back
func _reset_skills() -> void:
	if Stats.spent() > 0 and Inventory.remove(Inventory.get_item(&"reset_token")):
		Stats.reset_skills()

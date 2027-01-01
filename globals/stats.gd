extends Node
## The robot's numbers, level and skills: the base everything else builds on.
## Every stat is (base + flat bonuses) * (1 + percent bonuses); skill points are the bonuses.
## The base values are BASE plus the numbers in the weapon and buff files (WeaponSettings, BuffSettings).
## XP from kills, chests and new deepest depths fills levels; each level gives one skill point and
## ATTRIBUTE_POINTS_PER_LEVEL attribute points (spent in the "attributes" tab: Vitality, Energy, Strength, Agility).
## Equipped body parts add their rolled stats (set_gear), and can add levels to skills: "skills_<tab>"
## (e.g. skills_frost) and "skills_all" (every tab but attributes), for skills with at least one point,
## also past max_level. Gems socketed in them add their stats the same way (GemData), and "skill_<id>"
## adds levels to that one skill.
## The charge of the charged weapons (ChargeSettings) is kept here as well.
## The current depth is kept too, so a run picks up where it was (also after dying), and the selected attack.
## Saved to save_path on every change.

signal changed
signal leveled_up(level: int)

const BASE := {
	&"max_life": 100.0,
	&"speed": 260.0,       # px/s; distances in every stat and data file are the 2D game's px, World.PX to a metre
	&"magnet_range": 110.0,  # px
	&"max_energy": 100.0,
	&"energy_regen": 8.0,    # per second
	&"chill_slow": 15.0,     # % of speed taken away by weapons that chill; Cold Snap adds to it
	&"chill_seconds": 2.0,
	&"frost_power": 1.0,     # Frost Genius: multiplies every Frost skill's damage and chill time, divides their cost
	&"lightning_power": 1.0, # Lightning Genius: the same for Lightning skills
	&"fire_power": 1.0,      # Fire Genius: the same for Fire skills
	&"life_regen": 0.0,      # life per second (Recoup)
	&"life_steal": 0.0,      # % of the damage dealt that comes back as life
	&"attack_speed": 1.0,    # 1.5 = 50% faster (Agility), for weapons with attack_speed_applies
	&"damage": 1.0,          # multiplies every attack's damage (Strength)
	&"fire_damage": 0.0,     # flat damage of that element added to every hit (body parts)
	&"frost_damage": 0.0,
	&"lightning_damage": 0.0,
	&"resist_physical": 0.0, # % less damage of each type (capped at MAX_RESIST)
	&"resist_frost": 0.0,
	&"resist_fire": 0.0,
	&"resist_lightning": 0.0,
	&"potion_cooldown": 2.0,  # seconds before another potion of the same kind (life / energy) works
	&"convert_physical": 0.0,  # share of each hit turned into that element (gems in the arms: GemData)
	&"convert_fire": 0.0,
	&"convert_frost": 0.0,
	&"convert_lightning": 0.0,
}
const SKILLS_DIR := "res://skills/data/"
const WEAPONS_DIR := "res://weapons/settings/"
const BUFFS_DIR := "res://buffs/settings/"
const CHARGE_KILLS := 150  # normal monsters that fill the charge; bigger ones count as many times as their XP (MonsterGrade.xp)
const ATTRIBUTES := &"attributes"  # the tab whose points come from ATTRIBUTE_POINTS_PER_LEVEL
const ATTRIBUTE_POINTS_PER_LEVEL := 5
const TAB_UNLOCK_LEVEL := {ATTRIBUTES: 1, &"core": 2, &"frost": 5, &"fire": 5, &"lightning": 5}  # all elements open together: pick one
const MAX_RESIST := 75.0  # %
const MIN_RESIST := -100.0  # %: at worst double damage
const CONVERTS := [&"physical", &"fire", &"frost", &"lightning"]  # elements a hit can be turned into (convert_<element>)
const ADDED_DAMAGE := {&"fire": &"fire_damage", &"frost": &"frost_damage", &"lightning": &"lightning_damage"}  # element -> stat
const MAX_BONUS_LEVELS := 10  # the most levels the parts and gems add to one skill
const MAX_CHILL_SLOW := 75.0  # % of a monster's speed a chill can take away, at most
const MIN_COOLDOWN := 0.1  # s between two uses of an attack, at the fastest
const MINIMUMS := {&"dash_cooldown": 0.5, &"dash_energy": 5.0, &"potion_cooldown": 0.5}  # stats bonuses can't lower past this (s, energy, s)
const MAXIMUMS := {&"speed": 600.0}  # nor raise past this (px/s: much faster, and click-to-walk overshoots its path)
const TIER_LEVEL := {1: 1, 2: 10, 3: 20}  # level a tier of skills opens at (once its tab is open)
const TIER_DEPTH := {3: 200}  # and the depth that must have been reached, for those that ask one
const XP_FIRST_LEVEL := 100
const XP_GROWTH := 1.25  # each level needs this much more XP than the last
const XP_MONSTER := 10  # times the monster's level (Monster.level), its xp_multiplier and DifficultyRamp.xp; the only XP

var save_path := ""  # the character in use (Characters); "" = none, nothing saves
var player_name := ""  # the character's, chosen when it was made
var level := 1
var xp := 0
var points := 0  # skill points; attribute points are attribute_points()
var depth := 1  # the stitched path's: kept whatever maps are played
var max_depth := 1
var seeds := {}  # the stitched path's worlds: depth -> world seed, so going back is the same world
var map_depth := 0  # a Depth Map being played: its depth (0: the stitched path); not saved
var map_mods: Array = []  # and its modifiers (MapMod)

# The depth of the world being played: a map's, else the path's
func world_depth() -> int:
	return map_depth if map_depth > 0 else depth
var attack: StringName = &""  # id of the selected weapon; "" = the plain Shot
var buff: StringName = &""    # id of the selected buff (E); "" = none learned yet
var weapons: Array[WeaponSettings] = []  # by sort_order
var buffs: Array[BuffSettings] = []
var charges := {}  # element -> ChargeSettings
var charge := 0.0  # of the charged weapons: 1 = full

var _skills := {}  # id -> SkillData
var _levels := {}  # id -> int
var _base := {}    # stat -> base value: BASE and the weapon and buff numbers
var _values := {}  # stat -> current value

func _ready() -> void:
	for data in load_all(SKILLS_DIR):
		_skills[data.id] = data
	weapons.assign(load_all(WEAPONS_DIR))
	buffs.assign(load_all(BUFFS_DIR))
	for list in [weapons, buffs]:
		list.sort_custom(func(a, b): return a.sort_order < b.sort_order)
	for w in weapons:
		if w is ChargeSettings:
			charges[w.element] = w
	_base = BASE.duplicate()
	for entry in weapons + buffs:
		for field in entry.STATS:
			_base[entry.stat(field)] = entry.get(field)

# Every resource in a folder, by file name
func load_all(dir: String) -> Array:
	var list := []
	for file in ResourceLoader.list_directory(dir):
		if file.ends_with(".tres"):
			list.append(load(dir + file))
	return list

func value(stat: StringName) -> float:
	return _values[stat]

# A resistance in use, in %: the gear's, less the ramp's penalty at this depth, at most MAX_RESIST and at
# least MIN_RESIST (below 0: more damage). type is physical (Defence), ice, fire or lightning
func resistance(type: StringName) -> float:
	return clampf(value(StringName("resist_" + type)) - DifficultyRamp.current().resist_penalty(world_depth()), MIN_RESIST, MAX_RESIST)

# Share of damage of one type that gets through (1.0 = all of it, 2.0 = double)
func damage_taken(type: StringName) -> float:
	return 1.0 - resistance(type) / 100.0

func xp_to_next() -> int:
	return roundi(XP_FIRST_LEVEL * pow(XP_GROWTH, level - 1))

func add_xp(amount: int) -> void:
	xp += amount
	while xp >= xp_to_next():
		xp -= xp_to_next()
		level += 1
		points += 1
		leveled_up.emit(level)
	_changed()

# Dying: `share` of the XP this level takes is lost, down to the level's start and no further (a level is
# never lost); the XP lost
func lose_xp(share: float) -> int:
	var lost := mini(xp, roundi(xp_to_next() * share))
	xp -= lost
	_changed()
	return lost

# Up (-1) or down (+1)
func change_depth(step: int) -> void:
	depth = maxi(1, depth + step)
	max_depth = maxi(max_depth, depth)
	_changed()

# Back up the stitched path, to a depth already reached (the home portal's choice)
func go_to_depth(to: int) -> void:
	depth = clampi(to, 1, max_depth)
	_changed()

# The stitched path's world at a depth: rolled the first time, the same world ever after
func seed_for(at: int) -> int:
	if not seeds.has(at):
		seeds[at] = randi()
		_changed()
	return seeds[at]

func tab_unlocked(tab: StringName) -> bool:
	return level >= TAB_UNLOCK_LEVEL[tab]

func skills_in(tab: StringName) -> Array[SkillData]:
	var list: Array[SkillData] = []
	list.assign(_skills.values().filter(func(s): return s.tab == tab))
	list.sort_custom(func(a, b): return a.sort_order < b.sort_order)
	return list

# The skill with this id (a weapon's or ability's own skill), or null (an innate one, like Shot)
func skill(id: StringName) -> SkillData:
	return _skills.get(id)

# Points spent in the skill
func skill_level(data: SkillData) -> int:
	return _levels.get(data.id, 0)

# Levels the equipped parts add to a data: only once it has a point; never to attributes
func bonus_levels(data: SkillData) -> int:
	if data.tab == ATTRIBUTES or skill_level(data) == 0:
		return 0
	var total := 0.0
	for bonus in _gear:
		if bonus[0] in [&"skills_all", StringName("skills_" + data.tab), StringName("skill_" + data.id)]:
			total += bonus[1]
	return mini(roundi(total), MAX_BONUS_LEVELS)

# The level the data works at: points spent and the parts' bonus
func effective_level(data: SkillData) -> int:
	return skill_level(data) + bonus_levels(data)

# The level an ability's data works at (0 for an innate one)
func ability_level(ability: BuffSettings) -> int:
	return effective_level(_skills[ability.id]) if _skills.has(ability.id) else 0

# Abilities are learned with their first point
func knows(id: StringName) -> bool:
	return _levels.get(id, 0) > 0

# Whether an ability can be cast: innate, or learned
func has_ability(ability: BuffSettings) -> bool:
	return ability.innate or knows(ability.id)

# Points spent in one tab
func points_in(tab: StringName) -> int:
	var total := 0
	for id in _levels:
		if _skills[id].tab == tab:
			total += _levels[id]
	return total

func tier_open(data: SkillData) -> bool:
	return level >= TIER_LEVEL[data.tier] and max_depth >= TIER_DEPTH.get(data.tier, 1)

# Unspent attribute points: earned by level, less those spent
func attribute_points() -> int:
	return ATTRIBUTE_POINTS_PER_LEVEL * (level - 1) - points_in(ATTRIBUTES)

func spent() -> int:
	var total := 0
	for id in _levels:
		total += _levels[id]
	return total

func can_spend(data: SkillData) -> bool:
	var unspent := attribute_points() if data.tab == ATTRIBUTES else points
	var capped := data.max_level > 0 and skill_level(data) >= data.max_level
	return unspent > 0 and tab_unlocked(data.tab) and tier_open(data) and not capped

# amount: fewer if there aren't that many points left
func spend(data: SkillData, amount := 1) -> void:
	if not can_spend(data):
		return
	while amount > 0 and can_spend(data):
		_levels[data.id] = skill_level(data) + 1
		if data.tab != ATTRIBUTES:
			points -= 1
		amount -= 1
	_changed()

# Energy a weapon or buff costs. A Genius data divides the cost of its element's skills by its bonus.
func cost(entry: Resource) -> float:
	return value(entry.stat(&"energy")) / power(entry)

# A Genius skill (Frost, Fire, Lightning): multiplies its element's skills' damage and chill time (not buffs' time)
func power(entry: Resource) -> float:
	return element_power(entry.element)

# <element>_power (frost_power, fire_power, lightning_power), or 1.0 for an element with no Genius skill
func element_power(element: StringName) -> float:
	return _values.get(StringName("%s_power" % element), 1.0)

# What one use of a weapon does now, with every bonus: damage, added ({element: damage} from the parts'
# added elemental damage), cooldown (s), energy, radius (px), slow (% of speed) and chill (s); the
# attack and the skill window both use this
func attack_numbers(w: WeaponSettings) -> Dictionary:
	var cooldown := value(w.stat(&"cooldown"))
	if w.attack_speed_applies:
		cooldown /= value(&"attack_speed")
	var damage := value(w.stat(&"damage")) * power(w) * value(&"damage")
	var added := added_damage()
	for element in added:
		added[element] *= w.added_share
	var own := w.element if w.element != &"" else &"physical"
	if w.kind == WeaponSettings.Kind.CHARGE:  # many blows at once, all in its own element
		damage = (damage + added.values().reduce(func(a, b): return a + b, 0.0)) * value(w.stat(&"blows"))
		added.clear()
	var shares := _shares(own)
	for element in shares:
		if element != own:
			added[element] = added.get(element, 0.0) + damage * shares[element]
	return {
		damage = damage * shares[own],
		added = added,
		cooldown = maxf(cooldown, MIN_COOLDOWN),
		energy = cost(w),
		radius = minf(value(w.stat(&"radius")), w.max_radius) if w.max_radius > 0.0 else value(w.stat(&"radius")),
		jumps = mini(roundi(value(w.stat(&"jumps"))), w.max_jumps) if w.max_jumps > 0 else roundi(value(w.stat(&"jumps"))),
		slow = minf(value(&"chill_slow"), MAX_CHILL_SLOW) if w.chills else 0.0,
		chill = value(&"chill_seconds") * power(w) if w.chills else 0.0,
	}

# What a hit of this element becomes: {element: share}, its own first. Gems in the arms turn shares into theirs
func _shares(own: StringName) -> Dictionary:
	var shares := {own: 1.0}
	for element in CONVERTS:
		var share := minf(value(StringName("convert_" + element)), shares[own]) if element != own else 0.0  # into its own: nothing
		if share > 0.0:
			shares[element] = share
			shares[own] -= share
	return shares

# A kill's part of the charge, once a charged weapon is learned. Not saved here: the kill's XP saves right after
func add_charge(kills: float) -> void:
	if charges.values().any(func(w): return knows(w.id)):
		charge = minf(1.0, charge + kills / CHARGE_KILLS)

func empty_charge() -> void:
	charge = 0.0
	_changed()

# The parts' added elemental damage on each hit, before the attack's own added_share: {element: damage}, only those above 0
# (each Genius skill boosts its element's, as it does its skills)
func added_damage() -> Dictionary:
	var added := {}
	for element in ADDED_DAMAGE:
		var amount: float = value(ADDED_DAMAGE[element]) * value(&"damage") * element_power(element)
		if amount > 0.0:
			added[element] = amount
	return added

# The selected weapon (the plain Shot if none is selected)
func selected_weapon() -> WeaponSettings:
	var at := weapons.find_custom(func(w): return w.id == attack)
	return weapons[maxi(at, 0)]

func rename(new_name: String) -> void:
	player_name = new_name
	_changed()

func select_buff(id: StringName) -> void:
	buff = id
	_changed()

func select_attack(id: StringName) -> void:
	attack = id
	_changed()

# Every spent point comes back (skill and attribute points)
func reset_skills() -> void:
	for id in _levels:
		if _skills[id].tab != ATTRIBUTES:
			points += _levels[id]
	_levels.clear()
	_changed()

func load_saved() -> void:
	player_name = ""
	level = 1
	xp = 0
	points = 0
	depth = 1
	max_depth = 1
	seeds = {}
	attack = &""
	buff = &""
	charge = 0.0
	_levels.clear()
	var file := ConfigFile.new()
	if file.load(save_path) == OK:
		player_name = file.get_value("progress", "name", "")
		level = file.get_value("progress", "level", 1)
		xp = file.get_value("progress", "xp", 0)
		points = file.get_value("progress", "points", 0)
		depth = file.get_value("progress", "depth", 1)
		max_depth = file.get_value("progress", "max_depth", 1)
		seeds = file.get_value("progress", "seeds", {})
		attack = StringName(file.get_value("progress", "attack", ""))
		buff = StringName(file.get_value("progress", "buff", ""))
		charge = file.get_value("progress", "charge", 0.0)
		for id in file.get_section_keys("skills") if file.has_section("skills") else PackedStringArray():
			if _skills.has(StringName(id)):
				_levels[StringName(id)] = int(file.get_value("skills", id))
			else:  # a skill that no longer exists (e.g. the old Vitality, Aether): its points come back
				points += int(file.get_value("skills", id))
	_recalculate()
	changed.emit()

var _gear: Array = []  # [stat, amount, percent] from the equipped body parts (Inventory)

# The equipped parts' rolled stats, added like skill bonuses
func set_gear(bonuses: Array) -> void:
	_gear = bonuses
	_recalculate()
	changed.emit()

func _recalculate() -> void:
	var bonuses := _gear.duplicate()  # [stat, amount, percent]
	for id in _levels:
		var at := effective_level(_skills[id])
		for bonus in _skills[id].bonuses():  # [stat, per_level, percent]
			bonuses.append([bonus[0], bonus[1] * at, bonus[2]])
	for stat in _base:
		var flat := 0.0
		var pct := 0.0
		for bonus in bonuses:
			if bonus[0] == stat or (bonus[0] == &"resist_all" and stat.begins_with("resist_")):
				if bonus[2]:
					pct += bonus[1]
				else:
					flat += bonus[1]
		_values[stat] = clampf((_base[stat] + flat) * (1.0 + pct), MINIMUMS.get(stat, -INF), MAXIMUMS.get(stat, INF))

func _changed() -> void:
	_recalculate()
	var file := ConfigFile.new()
	file.set_value("progress", "name", player_name)
	file.set_value("progress", "level", level)
	file.set_value("progress", "xp", xp)
	file.set_value("progress", "points", points)
	file.set_value("progress", "depth", depth)
	file.set_value("progress", "max_depth", max_depth)
	file.set_value("progress", "seeds", seeds)
	file.set_value("progress", "attack", attack)
	file.set_value("progress", "buff", buff)
	file.set_value("progress", "charge", charge)
	for id in _levels:
		file.set_value("skills", id, _levels[id])
	if save_path != "":
		file.save(save_path)
	changed.emit()

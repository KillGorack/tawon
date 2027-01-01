extends Node
## What the player carries and what is kept in the home chest, saved on every change: the character's own to
## save_path (set by Characters), the chest and the shop to STASH_PATH (shared by every character).
## Carried things are in slots, each holding one item up to its stack_size:
## - the belt (the bottom bar, keys 1-5): BELT_SLOTS slots of usable items, the only things that can be used.
##   A belt slot keeps its item when it runs out, so pickups of that item refill it.
## - the belly: BELLY_SLOTS slots of anything. Emptied slots are freed.
## - the body: one slot per body part (BODY_PARTS), each taking only a PartData of that part; an empty
##   slot shows the robot's own part. Two slots take a sprocket, one beside each arm.
## Pickups top up belt slots of the same item first, then the belly; with no room they stay on the floor.
## The home chest (the stash) holds any amount of each item.
## Body parts (PartData) are one of a kind: each rolls a grade (GRADES) and its affixes (from AFFIXES_DIR)
## when it is first carried, kept with it wherever it goes; the chest keeps them one by one. Depth Maps
## too, each with the depth it opens (ItemData.keeps_rolls).
## Stock: a prefix. Tuned: a prefix and a different suffix. Bespoke: both, BESPOKE_BOOST times bigger,
## and the part's inherent stat (one of PartData.inherents).
## The equipped parts' rolls are added to the robot's stats (Stats.set_gear).
## - the Map Table (at home): one slot, the Depth Map to open (MAP)
## - Scratch (the chest's last tab): one slot, the body part or Depth Map being worked on with modifiers from the
##   chest. Saved with the chest (STASH_PATH), so every character sees it.
## - the Transmuter (at home): TRANSMUTER_SLOTS slots of anything; transmute() turns them into a recipe's
##   output (RECIPES_DIR) when they match one exactly. What is left in it stays there (it is saved).
## The loot filter: items the player marked "don't pick up" (any kind, body parts and maps too) stay on the
## floor until clicked; everything else is picked up. Saved with the chest (STASH_PATH): one list for every character.
## Money is the coins carried and in the chest (ItemData.value); the home shop (SHOP) sells
## from a stock that refills every restock_minutes.

signal changed

const ITEMS_DIR := "res://items/data/"
const AFFIXES_DIR := "res://items/affixes/"
const RECIPES_DIR := "res://items/recipes/"
const MAP_MODS_DIR := "res://items/map_mods/"
const THEMES_DIR := "res://level/themes/"  # a Depth Map is of one of these
const BELT_SLOTS := 5
const BELLY_SLOTS := 32
const BELT := &"belt"
const STARTING_BELT := {&"waypin": 2, &"key": 2}  # what a new player starts with on the belt
const BELLY := &"belly"
const BODY := &"body"
const CHEST := &"chest"
const TRANSMUTER := &"transmuter"
const SCRATCH := &"scratch"
const TRANSMUTER_SLOTS := 9
const SELLING := &"selling"  # the shop's cells: things put there to sell together
const SELLING_SLOTS := 12
const MAP := &"map"  # the home Map Table's one slot: the Depth Map to open
const MAP_SPREAD := 5  # a map's depth is the depth it dropped at, give or take at most this
const MAP_SPREAD_SD := 2.0  # how far it usually strays (a bell curve): +/-1 and 2 common, 4 and 5 rare
const MAP_MOD_CHANCES := [0.35, 0.4, 0.25]  # of a map having no modifier, one, two (MapMod)
const MAP_MOD_MAX := 5  # the most a map can hold (added with a Map Modifier)
const BODY_PARTS: Array[StringName] = [&"head", &"core", &"weapon_arm", &"claw_arm", &"left_leg", &"right_leg", &"cogpiece", &"sprocket", &"sprocket"]
const GRADES := ["Stock", "Tuned", "Bespoke", "Procured"]
const GRADE_CHANCES := [0.70, 0.25, 0.05]  # how often a new part rolls each grade (never Procured: ProcuredData)
const BESPOKE := 2  # the grade in GRADES
const PROCURED := 3
const PROCURED_DIR := "res://items/procured/"
const BESPOKE_BOOST := 1.5
const SHATTER_CHANCE := 0.05  # a reroll shatters the part instead: it keeps its name, grey, with no stats
const CRACK_CHANCE := 0.1  # a full reroll (ItemData.rerolls_grade) that survives: one of its stats comes out doubled, unmarked
const SHOP: ShopData = preload("res://items/shop/shop.tres")
# How far above the deepest depth reached a No Returns part can be: never more than a boss there drops
const MYSTERY_LEVELS: int = preload("res://monsters/grades/boss.tres").item_level_bonus
var save_path := ""  # the character in use (Characters); "" = none, nothing saves
const STASH_PATH := "user://stash.cfg"  # the home chest and the shop: shared by every character

class Stack:
	var id := &""  # &"" = an empty slot
	var n := 0
	var rolls := {}  # a body part's: {grade, prefix, prefix_value, [suffix, suffix_value], [inherent, inherent_value], level}
	                 # (affixes by stat)

var _items := {}  # id -> ItemData
var _affixes := {}  # stat -> AffixData
var _procured := {}  # id -> ProcuredData
var _stash := {}  # id -> int (not body parts)
var _stash_parts: Array = []  # body parts in the chest: {id, rolls} each
var _slots := {BELT: [], BELLY: [], BODY: [], TRANSMUTER: [], MAP: [], SELLING: [], SCRATCH: []}  # where -> Array of Stack
const SHARED_SLOTS := [SCRATCH]  # saved with the chest (STASH_PATH), not the character
var _recipes: Array[RecipeData] = []
var _map_mods := {}  # id -> MapMod
var _shop_left := {}  # item id -> how many the shop has left (not there = its full stock)
var _shop_restock_at := 0  # unix time
var _skipped := {}  # the loot filter: item id -> true for each item not picked up by walking over it

func _ready() -> void:
	for file in ResourceLoader.list_directory(ITEMS_DIR):
		var item := load(ITEMS_DIR + file) as ItemData
		if item:
			_items[item.id] = item
	for file in ResourceLoader.list_directory(PROCURED_DIR):
		var procured := load(PROCURED_DIR + file) as ProcuredData
		if procured and procured.part:
			_procured[procured.id] = procured
	for file in ResourceLoader.list_directory(AFFIXES_DIR):
		var affix := load(AFFIXES_DIR + file) as AffixData
		if affix:
			_affixes[affix.stat] = affix
	for file in ResourceLoader.list_directory(RECIPES_DIR):
		var recipe := load(RECIPES_DIR + file) as RecipeData
		if recipe:
			_recipes.append(recipe)
	for file in ResourceLoader.list_directory(MAP_MODS_DIR):
		var mod := load(MAP_MODS_DIR + file) as MapMod
		if mod:
			_map_mods[mod.id] = mod

func get_item(id: StringName) -> ItemData:
	return _items[id]

# The slots of the belt, belly or body (read them; change them through the functions here)
func slots(where: StringName) -> Array:
	return _slots[where]

func item_in(where: StringName, index: int) -> ItemData:
	var s: Stack = _slots[where][index]
	return _items[s.id] if s.id != &"" else null

# What is at a place: a slot's item, or in the chest an item id or a body part's index (stash_parts)
func item_at(where: StringName, key) -> ItemData:
	if where == CHEST:
		return _items[_stash_parts[key].id] if key is int else _items[key]
	return item_in(where, key)

# The body parts in the chest: {id, rolls} each, in the order they were stored
func stash_parts() -> Array:
	return _stash_parts

# The rolls of the body part at a place (as item_at); {} for other items
func rolls_at(where: StringName, key) -> Dictionary:
	if where == CHEST:
		return _stash_parts[key].rolls if key is int else {}
	return _slots[where][key].rolls

func is_bespoke(rolls: Dictionary) -> bool:
	return rolls.get("grade", 0) == BESPOKE and not is_shattered(rolls)

# The Procured part these rolls are ({grade = PROCURED, level, procured = its id, gems}); null for others
func procured(rolls: Dictionary) -> ProcuredData:
	return _procured.get(StringName(rolls.get("procured", "")))

# Its picture in a slot or on its card: a Procured part's own icon if it has one, else the item's first frame
func icon(item: ItemData, rolls: Dictionary) -> Texture2D:
	var p := procured(rolls)
	return p.icon if p and p.icon else item.icon()

# The material for that picture: tinted, glowing by grade, grey if shattered (an own icon is not tinted)
func icon_material(rolls: Dictionary) -> ShaderMaterial:
	var p := procured(rolls)
	var color := Color(0, 0, 0, 0) if p and p.icon else tint(rolls)
	return PartData.tint_material(color, glow(rolls), is_shattered(rolls))

# A body part's grade colour (PartData.GRADE_COLORS); transparent for other items
func grade_color(rolls: Dictionary) -> Color:
	return PartData.GRADE_COLORS[rolls.grade] if rolls.has("grade") else Color(0, 0, 0, 0)

# The halo round a part's icon (and on the floor): a Bespoke or Procured part's, in its grade colour;
# transparent for others
func glow(rolls: Dictionary) -> Color:
	return grade_color(rolls) if procured(rolls) or is_bespoke(rolls) else Color(0, 0, 0, 0)

# A boss's Procured drop at the depth being played: one allowed there (min_depth) at random; null for none
func random_procured() -> ProcuredData:
	var allowed := _procured.values().filter(func(p: ProcuredData): return Stats.world_depth() >= p.min_depth)
	return allowed.pick_random() if not allowed.is_empty() else null

# A Procured part's rolls, as it drops
func procured_rolls(p: ProcuredData, level: int) -> Dictionary:
	return {grade = PROCURED, level = level, procured = p.id, gems = []}

# Whether dice, pearls and paint may change the part with these rolls (a Procured part only if it allows it)
func can_change(rolls: Dictionary) -> bool:
	return not is_shattered(rolls) and (procured(rolls) == null or procured(rolls).can_change)

# Replaces the rolls of the body part at a place (as item_at)
func _set_rolls(where: StringName, key, rolls: Dictionary) -> void:
	if where == CHEST:
		_stash_parts[key].rolls = rolls
	else:
		_slots[where][key].rolls = rolls

# A part a reroll broke (SHATTER_CHANCE): no stats, can't be rerolled again until borax repairs it
func is_shattered(rolls: Dictionary) -> bool:
	return rolls.get("shattered", false)

# Whether borax can mend a part with these rolls
func can_repair(rolls: Dictionary) -> bool:
	return is_shattered(rolls) and rolls.grade != PROCURED

# A body part's full name ("Robust Weapon Arm of Longevity"); other items: their name
func full_name(item: ItemData, rolls: Dictionary) -> String:
	if item.opens_map and map_theme(rolls):
		return map_theme(rolls).display_name + " Map"
	if rolls.is_empty() or not item is PartData:
		return item.display_name
	if rolls.has("unknown"):  # No Returns' offers (BLIND_ROLLS)
		return "Unidentified " + item.display_name
	if is_shattered(rolls):
		return "Shattered " + item.display_name
	if procured(rolls):
		return procured(rolls).display_name
	var text := "%s %s" % [_affixes[rolls.prefix].prefix, item.display_name]
	return text + " " + _affixes[rolls.suffix].suffix if rolls.has("suffix") else text

# A body part's tint: the colour picked for it (set_color), else its prefix's (transparent: none, plain)
func tint(rolls: Dictionary) -> Color:
	return rolls.color if rolls.has("color") else prefix_color(rolls)

# Its prefix's colour, whatever it is painted (its name is shown in it)
func prefix_color(rolls: Dictionary) -> Color:
	if procured(rolls):
		return procured(rolls).color
	return _affixes[rolls.prefix].color if rolls.has("prefix") else Color(1, 1, 1, 0)

# Paints the body part at where/key (places as item_at): a colour, transparent for plain (its own metal),
# or null for its prefix's colour again. Looks only: stats never change.
func set_color(where: StringName, key, color: Variant) -> void:
	var rolls := rolls_at(where, key).duplicate()
	if color == null:
		rolls.erase("color")
	else:
		rolls.color = color
	_set_rolls(where, key, rolls)
	_changed()

# A body part's rolled stats as they read: prefix first ("+24 max life", "+2% attack speed")
func roll_lines(rolls: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	for mod: MapMod in map_mods(rolls):  # a Depth Map's modifiers
		lines.append(mod.line())
	for stat in part_stats(rolls):
		lines.append(_affixes[stat[0]].text(stat[1]))
	return lines

# A body part's stats: [stat, value] each, prefix, suffix, inherent (a Procured part: its own, in order)
func part_stats(rolls: Dictionary) -> Array:
	var list := []
	if procured(rolls):
		var p := procured(rolls)
		for affix: AffixData in p.stats:
			if _affixes.has(affix.stat):
				list.append([affix.stat, p.stats[affix]])
		return list
	for key in ["prefix", "suffix", "inherent"]:
		if rolls.has(key):
			list.append([rolls[key], rolls[key + "_value"]])
	return list

# What each of those stats could have rolled on this part, at its item level and grade ("14 to 35"), in the same
# order; none for a Procured part (its stats are set)
func roll_ranges(part: PartData, rolls: Dictionary) -> PackedStringArray:
	var ranges := PackedStringArray()
	if procured(rolls):
		return ranges
	for key in ["prefix", "suffix", "inherent"]:
		if rolls.has(key):
			var ends := _roll_ends(part, rolls, key)
			ranges.append(_affixes[rolls[key]].range_text(ends[0], ends[1]))
	return ranges

# The worst and the best one of its stats ("prefix", "suffix" or "inherent") could have rolled
func _roll_ends(part: PartData, rolls: Dictionary, key: String) -> Array:
	var affix: AffixData = _affixes[rolls[key]]
	var ends := []
	for end in ["_min", "_max"]:
		ends.append(snappedf(part.get(key + end), affix.step) if key == "inherent" \
			else _held(part, affix, affix.grown(affix.get(key + end), rolls.level, _boost(rolls))))
	if absf(ends[0]) > absf(ends[1]):  # one that lowers its stat: -30% is the best
		ends.reverse()
	return ends

# A new body part's grade and stats, each rolled in its range and grown by its item level (the depth
# it was found at, more from a big monster: MonsterGrade.item_level_bonus)
# (a reroll passes the part's grade, to keep it)
# A new one's rolls, for an item that keeps them (keeps_rolls): a body part's at `level`, a map's depth
# (the depth being played, give or take: MAP_SPREAD); {} for others
func new_rolls(item: ItemData, level := Stats.world_depth()) -> Dictionary:
	if item is PartData:
		return roll_part(item as PartData, level)
	if item.opens_map:
		var off := clampi(roundi(randfn(0.0, MAP_SPREAD_SD)), -MAP_SPREAD, MAP_SPREAD)
		return {depth = maxi(1, Stats.world_depth() + off), theme = _random_theme(), layout = randi() % 3,
			mods = _roll_map_mods(), seed = randi()}  # seed: its world, the same each time (and in a copy)
	return {}

# A fresh map's modifiers: none, one or two (MAP_MOD_CHANCES)
func _roll_map_mods() -> Array:
	var mods := _map_mods.keys()
	mods.shuffle()
	var r := randf()
	var picked := 0 if r < MAP_MOD_CHANCES[0] else (1 if r < MAP_MOD_CHANCES[0] + MAP_MOD_CHANCES[1] else 2)
	return mods.slice(0, mini(picked, mods.size()))

func _random_theme() -> String:
	return THEMES_DIR + Array(ResourceLoader.list_directory(THEMES_DIR)).filter(func(f): return f.ends_with(".tres")).pick_random()

# A Depth Map's world theme (its name: "Frost Caverns Map") and its modifiers
func map_theme(rolls: Dictionary) -> WorldTheme:
	return load(rolls.theme) if ResourceLoader.exists(rolls.get("theme", "")) else null

func map_mods(rolls: Dictionary) -> Array:
	return rolls.get("mods", []).filter(func(id): return _map_mods.has(id)).map(func(id): return _map_mods[id])

# The Map Table's map is used up: its rolls ({} if there is none)
func take_map() -> Dictionary:
	var s: Stack = _slots[MAP][0]
	if s.id == &"":
		return {}
	var rolls := s.rolls
	s.n = 0
	_tidy(MAP)
	_changed()
	return rolls

func roll_part(part: PartData, level := Stats.depth, grade := -1) -> Dictionary:
	if grade < 0:
		grade = _roll_grade()
	var rolls := {grade = grade, level = level}
	_roll_line(rolls, part, "prefix")
	if grade > 0:
		_roll_line(rolls, part, "suffix")
	_roll_inherent(rolls, part)
	return rolls

# Rolls one line of a body part's stats anew ("prefix" or "suffix"), at its item level and grade: a stat
# other than its other line's (a suffix: one that has a suffix; an affix without one is prefix-only)
func _roll_line(rolls: Dictionary, part: PartData, line: String) -> void:
	var other: String = "suffix" if line == "prefix" else "prefix"
	var stats := _affixes.keys().filter(func(stat): return not _affixes[stat].inherent_only \
		and stat != rolls.get(other) and (line == "prefix" or _affixes[stat].suffix != ""))
	rolls[line] = _pick_affix(stats)
	rolls[line + "_value"] = _part_roll(part, rolls[line], line == "prefix", rolls.level, _boost(rolls))
	rolls.erase(line + "_base")  # the old stat's (heat)

# How much bigger its grade rolls a prefix or suffix
func _boost(rolls: Dictionary) -> float:
	return BESPOKE_BOOST if rolls.grade == BESPOKE else 1.0

# One of these affix stats at random, by their weights
func _pick_affix(stats: Array) -> StringName:
	var r: float = randf() * stats.reduce(func(sum, stat): return sum + _affixes[stat].weight, 0.0)
	for stat in stats:
		r -= _affixes[stat].weight
		if r < 0.0:
			return stat
	return stats[-1]

# An affix's roll on this part
func _part_roll(part: PartData, stat: StringName, as_prefix: bool, level: int, boost: float) -> float:
	var affix: AffixData = _affixes[stat]
	return _held(part, affix, affix.roll(as_prefix, level, boost))

# On a cogpiece or sprocket a roll is held to its affix's jewellery_cap, if it has one
func _held(part: PartData, affix: AffixData, value: float) -> float:
	if affix.jewellery_cap > 0.0 and part.part in PartData.JEWELLERY:
		value = clampf(value, -affix.jewellery_cap, affix.jewellery_cap)
	return value

# A Bespoke part's inherent stat, if its part has one
func _roll_inherent(rolls: Dictionary, part: PartData) -> void:
	if rolls.grade == BESPOKE and not part.inherents.is_empty():
		var affix: AffixData = part.inherents.pick_random()
		rolls.inherent = affix.stat
		rolls.inherent_value = snappedf(randf_range(part.inherent_min, part.inherent_max), affix.step)

func _roll_grade() -> int:
	var r := randf()
	for grade in GRADE_CHANCES.size():
		r -= GRADE_CHANCES[grade]
		if r < 0.0:
			return grade
	return 0

# Carried in total (belt and belly)
func count(item: ItemData) -> int:
	var total := 0
	for where in [BELT, BELLY]:
		for s: Stack in _slots[where]:
			if s.id == item.id:
				total += s.n
	return total

func stashed(item: ItemData) -> int:
	return _stash.get(item.id, 0)

func can_carry(item: ItemData) -> bool:
	return _room(item) > 0

# How many of `amount` there is room for
func how_many_fit(item: ItemData, amount: int) -> int:
	return mini(amount, _room(item))

# Whether walking over `item` picks it up (else it waits on the floor to be clicked: the loot filter)
func picks_up(item: ItemData) -> bool:
	return not _skipped.has(item.id)

func set_picks_up(item: ItemData, on: bool) -> void:
	if on:
		_skipped.erase(item.id)
	else:
		_skipped[item.id] = true
	_changed()

# Every known item, by sort_order
func all_items() -> Array[ItemData]:
	var list: Array[ItemData] = []
	list.assign(_items.values())
	list.sort_custom(func(a, b): return a.sort_order < b.sort_order)
	return list

# A pickup: tops up the belt, then the belly; returns how many fit
# (a body part keeps `rolls` when given, rolled when it dropped; otherwise its stats are rolled now,
# at `item_level`: the depth, or more from a big monster)
func add(item: ItemData, amount := 1, item_level := Stats.depth, rolls := {}) -> int:
	var placed := _put(item, amount, item_level, rolls)
	if placed > 0:
		_changed()
	return placed

# Spends carried ones (a Reset Token), from the belly first; false if there are not enough
func remove(item: ItemData, amount := 1) -> bool:
	if count(item) < amount:
		return false
	for where in [BELLY, BELT]:
		for s: Stack in _slots[where]:
			if s.id == item.id and amount > 0:
				var used := mini(s.n, amount)
				s.n -= used
				amount -= used
		_tidy(where)
	_changed()
	return true

# ------------------------------------------------------------------ money and the shop

# What all coins are worth, carried and in the chest
func money() -> int:
	var total := 0
	for item in all_items():
		total += (count(item) + stashed(item)) * item.value
	return total

# What the shop sells at the deepest depth reached
func shop_offers() -> Array[ShopEntry]:
	return SHOP.entries.filter(func(e): return e.unlock_depth <= Stats.max_depth)

func shop_left(entry: ShopEntry) -> int:
	_restock_if_due()
	return _shop_left.get(entry.item.id, entry.stock)

func shop_restock_seconds() -> int:
	_restock_if_due()
	return maxi(0, _shop_restock_at - int(Time.get_unix_time_from_system()))

# Pays for one and carries it (into the chest if there is no room); false if sold out or too dear
func buy(entry: ShopEntry) -> bool:
	var left := shop_left(entry)
	if left <= 0 or money() < entry.price:
		return false
	_pay(entry.price)
	_shop_left[entry.item.id] = left - 1
	if _put(entry.item, 1) == 0:
		_stash[entry.item.id] = stashed(entry.item) + 1
	_changed()
	return true

func _restock_if_due() -> void:
	var now := int(Time.get_unix_time_from_system())
	if now >= _shop_restock_at:
		_shop_left.clear()
		_shop_restock_at = now + int(SHOP.restock_minutes * 60.0)

# The body parts the shop sells (not the cogpiece or sprockets): No Returns has one of each, always
func blind_parts() -> Array:
	return all_items().filter(func(item): return item is PartData and not item.part in PartData.JEWELLERY)

# What No Returns asks for a part now: SHOP.blind_price at depth 1, rising evenly with the deepest depth reached
# to SHOP.blind_price_top at SHOP.blind_price_depth, and no further
func blind_price() -> int:
	var t := clampf(float(Stats.max_depth - 1) / (SHOP.blind_price_depth - 1), 0.0, 1.0)
	return roundi(lerpf(SHOP.blind_price, SHOP.blind_price_top, t))

# No Returns: pays blind_price() for a new `part`, rolled only now like a drop (any grade), its item level
# from the deepest depth reached up to MYSTERY_LEVELS above it, and carries it (into the chest if there is no
# room). Its rolls; {} if the money is short
func buy_blind(part: PartData) -> Dictionary:
	var price := blind_price()
	if money() < price:
		return {}
	_pay(price)
	var rolls := roll_part(part, randi_range(Stats.max_depth, Stats.max_depth + MYSTERY_LEVELS))
	if _put(part, 1, rolls.level, rolls) == 0:
		_stash_parts.append({id = part.id, rolls = rolls})
	_changed()
	return rolls

# What the shop pays for one of the item at a place (as item_at): a body part by its grade, anything else
# its sell_price; 0 = it won't buy it (coins: they are money)
func sell_price_at(where: StringName, key) -> int:
	var item := item_at(where, key)
	if item == null or item.currency:
		return 0
	if item is PartData:
		var rolls := rolls_at(where, key)
		return SHOP.part_sell_prices[0 if is_shattered(rolls) else rolls.get("grade", 0)]
	return item.sell_price

# Sells the item at a place to the shop: one, or with `whole` the whole stack; paid into the chest in the
# shop's coins. What it paid (0: nothing sold)
func sell(where: StringName, key, whole := false) -> int:
	var price := sell_price_at(where, key)
	if price <= 0:
		return 0
	var item := item_at(where, key)
	var amount := 1
	if item.keeps_rolls():
		if where == CHEST:
			_stash_parts.remove_at(key)
		else:
			_slots[where][key].n = 0
	elif where == CHEST:
		amount = stashed(item) if whole else 1
		_stash[item.id] = stashed(item) - amount
	else:
		var s: Stack = _slots[where][key]
		amount = s.n if whole else 1
		s.n -= amount
	if where != CHEST:
		_tidy(where)
	_give_coins(price * amount)
	_changed()
	return price * amount

# What the shop's cells would sell for together
func selling_price() -> int:
	var total := 0
	for i in SELLING_SLOTS:
		total += sell_price_at(SELLING, i) * _slots[SELLING][i].n
	return total

# Sells everything in the shop's cells. What it paid
func sell_all() -> int:
	var total := 0
	for i in SELLING_SLOTS:
		total += sell(SELLING, i, true)
	return total

# Spends the cheapest coins and gems first (the chest's before the carried ones); change for the
# last one comes back in the shop's change coins, largest first, into the chest
func _pay(amount: int) -> void:
	var money_items := all_items().filter(func(item): return item.value > 0)
	money_items.sort_custom(func(a, b): return a.value < b.value)
	var left := amount
	for item: ItemData in money_items:
		if left <= 0:
			break
		var use := mini(count(item) + stashed(item), ceili(float(left) / item.value))
		var from_chest := mini(use, stashed(item))
		_stash[item.id] = stashed(item) - from_chest
		if use > from_chest:
			remove(item, use - from_chest)
		left -= use * item.value
	_give_coins(-left)  # left is minus the change owed

# `amount` in the shop's change coins, largest first, into the chest
func _give_coins(amount: int) -> void:
	var change := SHOP.change.duplicate()
	change.sort_custom(func(a, b): return a.value > b.value)
	for item: ItemData in change:
		while amount >= item.value:
			_stash[item.id] = stashed(item) + 1
			amount -= item.value

# On the belt in total
func belt_count(item: ItemData) -> int:
	var total := 0
	for s: Stack in _slots[BELT]:
		if s.id == item.id:
			total += s.n
	return total

# Uses one of the item from the first belt slot that has it; false if none is on the belt
func spend_from_belt(item: ItemData) -> bool:
	for i in BELT_SLOTS:
		if _slots[BELT][i].id == item.id and remove_from_belt(i):
			return true
	return false

# Uses one from a belt slot; false if it is empty
func remove_from_belt(index: int) -> bool:
	var s: Stack = _slots[BELT][index]
	if s.n <= 0:
		return false
	s.n -= 1
	_changed()
	return true

# Whether `item` rerolls the body part at where/key: a Reroll Die any part that isn't shattered, a pearl
# (ItemData.rerolls_line) only a part that has its line (a Stock part has no suffix, only a Bespoke an inherent)
func can_reroll(item: ItemData, where: StringName, key) -> bool:
	if item == null or not item_at(where, key) is PartData:
		return false
	var rolls := rolls_at(where, key)
	if item.repairs:
		return can_repair(rolls)
	if not can_change(rolls):
		return false
	return item.rerolls_parts or (item.rerolls_line != "" and rolls.has(item.rerolls_line))

# A Reroll Die (ItemData.rerolls_parts) at from/from_key dropped on the body part at where/key (places as
# item_at): spends the die and rolls all the part's stats anew, keeping its grade and item level.
# A pearl (ItemData.rerolls_line) rolls only its line anew, and never shatters.
# Borax (ItemData.repairs) does what the die does, but only to a shattered part, and never shatters it.
# returns &"rerolled", &"shattered" (SHATTER_CHANCE) or &"" (nothing done: not one on a part it rerolls)
func reroll(from: StringName, from_key, where: StringName, key) -> StringName:
	var die := item_at(from, from_key)
	if not can_reroll(die, where, key):
		return &""
	var part := item_at(where, key) as PartData
	var old := rolls_at(where, key)
	if die.rerolls_line != "":
		var rerolled := old.duplicate()
		if die.rerolls_line == "inherent":
			_roll_inherent(rerolled, part)
		else:
			_roll_line(rerolled, part, die.rerolls_line)
		_set_rolls(where, key, rerolled)
		_spend(from, from_key, die)
		_changed()
		return &"rerolled"
	var shatters := not die.repairs and randf() < SHATTER_CHANCE
	var grade: int = -1 if die.rerolls_grade else old.grade  # -1: a new grade too
	var rolls := {grade = old.grade, level = old.level, shattered = true} if shatters else roll_part(part, old.level, grade)
	if die.rerolls_grade and not shatters and randf() < CRACK_CHANCE:
		var doubled: String = ["prefix_value", "suffix_value", "inherent_value"].filter(func(k): return rolls.has(k)).pick_random()
		rolls[doubled] *= 2.0
	for kept in ["gems", "color"]:  # socketed gems stay in; its paint stays on
		if old.has(kept):
			rolls[kept] = old[kept]
	_set_rolls(where, key, rolls)
	_spend(from, from_key, die)
	_changed()
	return &"shattered" if shatters else &"rerolled"

# Whether `item` (coal: ItemData.raises_level) raises the item level of the body part at where/key: one that can
# be changed, below the deepest depth reached
func can_heat(item: ItemData, where: StringName, key) -> bool:
	return item != null and item.raises_level > 0 and item_at(where, key) is PartData \
		and can_change(rolls_at(where, key)) and rolls_at(where, key).get("level", Stats.max_depth) < Stats.max_depth

# Spends the coal at from/from_key to raise the item level of the body part at where/key (as can_heat), no
# higher than the deepest depth. Its prefix and suffix grow as if they had been rolled there; never lower.
func heat(from: StringName, from_key, where: StringName, key) -> bool:
	var coal := item_at(from, from_key)
	if not can_heat(coal, where, key):
		return false
	var part := item_at(where, key) as PartData
	var rolls := rolls_at(where, key).duplicate()
	var level: int = mini(rolls.level + coal.raises_level, Stats.max_depth)
	for line in ["prefix", "suffix"]:
		if rolls.has(line):
			var affix: AffixData = _affixes[rolls[line]]
			var old: float = rolls[line + "_value"]
			if not rolls.has(line + "_base"):  # the roll before it grew, kept so that rounding doesn't add up lump by lump
				var ends := [affix.get(line + "_min"), affix.get(line + "_max")]
				rolls[line + "_base"] = clampf(old / (affix.growth(rolls.level) * _boost(rolls)), ends.min(), ends.max())
			var grown := _held(part, affix, affix.grown(rolls[line + "_base"], level, _boost(rolls)))
			if absf(grown) > absf(old):  # a doubled stat can be past its cap already
				rolls[line + "_value"] = grown
	rolls.level = level
	_set_rolls(where, key, rolls)
	_spend(from, from_key, coal)
	_changed()
	return true

# The stat of a body part furthest from its best roll ("prefix", "suffix" or "inherent"); "" if all are there
func _weakest(part: PartData, rolls: Dictionary) -> String:
	var weakest := ""
	var least := 1.0 - 0.001
	for key in ["prefix", "suffix", "inherent"]:
		if rolls.has(key):
			var ends := _roll_ends(part, rolls, key)
			var share := 1.0 if is_equal_approx(ends[0], ends[1]) else inverse_lerp(ends[0], ends[1], rolls[key + "_value"])
			if share < least:
				least = share
				weakest = key
	return weakest

# Whether `item` (chromium: ItemData.polishes) improves the body part at where/key: one that can be changed,
# with a stat short of its best roll
func can_polish(item: ItemData, where: StringName, key) -> bool:
	return item != null and item.polishes and item_at(where, key) is PartData and can_change(rolls_at(where, key)) \
		and procured(rolls_at(where, key)) == null and _weakest(item_at(where, key), rolls_at(where, key)) != ""

# Spends the chromium at from/from_key to move the weakest stat of the body part at where/key (as can_polish)
# halfway to its best roll, by at least one step
func polish(from: StringName, from_key, where: StringName, key) -> bool:
	var chromium := item_at(from, from_key)
	if not can_polish(chromium, where, key):
		return false
	var part := item_at(where, key) as PartData
	var rolls := rolls_at(where, key).duplicate()
	var line := _weakest(part, rolls)
	var best: float = _roll_ends(part, rolls, line)[1]
	var value: float = rolls[line + "_value"]
	rolls[line + "_value"] = snappedf(move_toward(value, best, maxf(absf(best - value) / 2.0, _affixes[rolls[line]].step)), _affixes[rolls[line]].step)
	rolls.erase(line + "_base")  # coal grows it from here (heat)
	_set_rolls(where, key, rolls)
	_spend(from, from_key, chromium)
	_changed()
	return true

# The gems socketed in a body part (ids, in socket order); its other sockets are empty
func gems(rolls: Dictionary) -> Array:
	return rolls.get("gems", [])

# What the gems socketed in a body part add: [stat, amount] each (GemData.bonus_in); none in a shattered one
func gem_bonuses(part: PartData, rolls: Dictionary) -> Array:
	var list := []
	if part == null or is_shattered(rolls):
		return list
	for id in gems(rolls):
		var gem := _items[id] as GemData
		if gem and not gem.bonus_in(part.part).is_empty():
			list.append(gem.bonus_in(part.part))
	return list

# A gem's bonus as it reads: "+10 max life", "5% of hits turned to fire", "+1 to Frost Genius"
func gem_bonus_text(bonus: Array) -> String:
	var stat: String = bonus[0]
	if _affixes.has(bonus[0]):
		return _affixes[bonus[0]].text(bonus[1])
	if stat.begins_with("convert_"):
		return "%d%% of hits turned to %s" % [roundi(bonus[1] * 100), stat.trim_prefix("convert_")]
	if stat.begins_with("skill_") and Stats.skill(StringName(stat.trim_prefix("skill_"))):
		return "%+d to %s" % [roundi(bonus[1]), Stats.skill(StringName(stat.trim_prefix("skill_"))).display_name]
	return "%s %+.2f" % [stat, bonus[1]]

# Dying: each gem socketed in a worn part breaks with `chance` (gone, its socket empty again); the gems broken
func break_gems(chance: float) -> Array[ItemData]:
	var broken: Array[ItemData] = []
	for s: Stack in _slots[BODY]:
		var kept := []
		for id in gems(s.rolls):
			if randf() < chance:
				broken.append(_items[id])
			else:
				kept.append(id)
		if kept.size() == gems(s.rolls).size():
			continue
		s.rolls = s.rolls.duplicate()
		s.rolls.gems = kept
	if not broken.is_empty():
		_changed()
	return broken

# Whether `item` is a gem that fits the body part at where/key: one with an empty socket, not shattered
func can_socket(item: ItemData, where: StringName, key) -> bool:
	var part := item_at(where, key) as PartData
	if item == null or not item.socketable or part == null or is_shattered(rolls_at(where, key)):
		return false
	return gems(rolls_at(where, key)).size() < PartData.SOCKETS.get(part.part, 0)

# Spends the gem at from/from_key into the next empty socket of the body part at where/key (as can_socket).
# Only a craft bench recipe takes it out again.
func socket(from: StringName, from_key, where: StringName, key) -> bool:
	var gem := item_at(from, from_key)
	if not can_socket(gem, where, key):
		return false
	var rolls := rolls_at(where, key).duplicate()
	rolls.gems = gems(rolls) + [gem.id]
	_set_rolls(where, key, rolls)
	_spend(from, from_key, gem)
	_changed()
	return true

# Whether `item` does something dropped on the Depth Map at where/key: the Reroll Die (d6) rerolls its
# modifiers, a Map Modifier adds one while it has fewer than MAP_MOD_MAX
func can_modify_map(item: ItemData, where: StringName, key) -> bool:
	var target := item_at(where, key)
	if item == null or target == null or not target.opens_map:
		return false
	if item.adds_map_mod:
		return rolls_at(where, key).get("mods", []).size() < MAP_MOD_MAX
	return item.rerolls_parts and not item.rerolls_grade

# Uses `from`'s item on the Depth Map at where/key (as can_modify_map); maps never shatter
func modify_map(from: StringName, from_key, where: StringName, key) -> bool:
	var item := item_at(from, from_key)
	if not can_modify_map(item, where, key):
		return false
	var rolls := rolls_at(where, key).duplicate()
	if item.adds_map_mod:
		var missing := _map_mods.keys().filter(func(id): return not id in rolls.get("mods", []))
		rolls.mods = rolls.get("mods", []) + [missing.pick_random()]
	else:
		rolls.mods = _roll_map_mods()
	_set_rolls(where, key, rolls)
	_spend(from, from_key, item)
	_changed()
	return true

# Whether `stone` (an Echostone: ItemData.copy_odds) can copy the item in belly or Scratch slot `key`: never
# another Echostone. In the belly only with room for the most copies it can make, so a lucky roll is never
# lost; Scratch's copies go to the chest, which always has room.
func can_copy(stone: ItemData, where: StringName, key) -> bool:
	if stone == null or stone.copy_odds.is_empty() or not where in [BELLY, SCRATCH] or not key is int:
		return false
	var target := item_in(where, key)
	var p := procured(rolls_at(where, key))
	if p and not p.can_copy:
		return false
	return target != null and target.copy_odds.is_empty() and (where == SCRATCH or _room_in(BELLY, target) >= stone.copy_odds.size())

# How many more of `item` fit in `where`: its stacks' room, and empty slots
func _room_in(where: StringName, item: ItemData) -> int:
	var room := 0
	for s: Stack in _slots[where]:
		if s.id == &"":
			room += item.stack_size
		elif s.id == item.id and not item.keeps_rolls():
			room += item.stack_size - s.n
	return room

# Uses the Echostone at from/from_key on the item in belly or Scratch slot `key` (as can_copy): 1 to 5 exact
# copies (a part's rolls and socketed gems, a map's world) into the belly (from Scratch: the chest), one item
# copied, never a whole stack. How many were made (0: nothing done)
func copy_item(from: StringName, from_key, where: StringName, key: int) -> int:
	var stone := item_at(from, from_key)
	if not can_copy(stone, where, key):
		return 0
	var target := item_in(where, key)
	var rolls := rolls_at(where, key)
	var r: float = randf() * Array(stone.copy_odds).reduce(func(sum, w): return sum + w, 0.0)
	var copies := 1
	while copies < stone.copy_odds.size() and r >= stone.copy_odds[copies - 1]:
		r -= stone.copy_odds[copies - 1]
		copies += 1
	_spend(from, from_key, stone)
	if where == SCRATCH:  # only parts and maps are worked on there
		for i in copies:
			_stash_parts.append({id = target.id, rolls = rolls.duplicate(true)})
	elif target.keeps_rolls():
		for i in copies:
			_put_in(BELLY, target, 1, 1, rolls.duplicate(true))
	else:
		_put_in(BELLY, target, copies)
	_changed()
	return copies

# Whether `item` does something used on the item at where/key: a reroll, coal, chromium, a map modifier or a copy
func can_use_on(item: ItemData, where: StringName, key) -> bool:
	return can_reroll(item, where, key) or can_heat(item, where, key) or can_polish(item, where, key) \
		or can_modify_map(item, where, key) or can_copy(item, where, key)

# One of `item` used up from where it lies
func _spend(from: StringName, from_key, item: ItemData) -> void:
	if from == CHEST:
		_stash[item.id] -= 1
	else:
		_slots[from][from_key].n -= 1
		_tidy(from)

# Destroys what is at where/key: a slot's whole stack, or a body part or Depth Map in the chest (its index).
# The chest's stacks of other items stay (a slip would lose a whole hoard).
func destroy(where: StringName, key: Variant) -> void:
	if where == CHEST and not key is int:
		return
	if where == CHEST:
		_stash_parts.remove_at(key)
	else:
		_slots[where][key].n = 0
		_tidy(where)
	_changed()

# Takes one of what is at where/key out (a slot's, or the chest's), to drop on the floor:
# {item, level, rolls}, or {} if nothing is there
func take_one(where: StringName, key: Variant) -> Dictionary:
	var item := item_at(where, key)
	if item == null:
		return {}
	var rolls := rolls_at(where, key).duplicate(true)
	if where == CHEST and key is int:
		_stash_parts.remove_at(key)
	elif where == CHEST:
		if stashed(item) <= 0:
			return {}
		_stash[item.id] = stashed(item) - 1
	else:
		_slots[where][key].n -= 1
		_tidy(where)
	_changed()
	return {item = item, level = rolls.get("level", Stats.depth), rolls = rolls}

# Destroys every map in the chest whose depth is in first..last; how many went
func destroy_maps(first: int, last: int) -> int:
	var before := _stash_parts.size()
	_stash_parts = _stash_parts.filter(func(p): return not (_items[p.id].opens_map and p.rolls.get("depth", 0) >= first and p.rolls.get("depth", 0) <= last))
	if _stash_parts.size() != before:
		_changed()
	return before - _stash_parts.size()

# Whether item (with these rolls) may go in that slot: the belt takes usable items, a body slot only its own part,
# Scratch only what can be worked on
func fits(where: StringName, index: int, item: ItemData, rolls := {}) -> bool:
	match where:
		BELT:
			return item.is_usable()
		BODY:
			return item is PartData and item.part == BODY_PARTS[index]
		MAP:
			return item.opens_map
		SCRATCH:
			return item.opens_map or (item is PartData and (can_change(rolls) or can_repair(rolls)))
		SELLING:  # only what the shop buys
			return not item.currency and (item is PartData or item.sell_price > 0)
	return true

# The slot in `where` that `item` would go to: one of the same item with room, else the first empty
# one; -1 if neither
func slot_for(where: StringName, item: ItemData) -> int:
	var stacks: Array = _slots[where]
	var same := stacks.find_custom(func(s): return s.id == item.id and s.n < item.stack_size and item.stack_size > 1)
	return same if same != -1 else stacks.find_custom(func(s): return s.id == &"")

# The recipe the Transmuter's cells hold: exactly its kinds of item (in any order) and at least one
# batch of it (`batches`: how many times over); null if none
func transmuter_recipe() -> RecipeData:
	return _transmuter_match()[0]

# [recipe or null, batches, the cell of the part it empties (RecipeData.empties_sockets) or -1]
func _transmuter_match() -> Array:
	var have := {}
	var socketed := []  # cells holding a body part with gems in it
	for i in TRANSMUTER_SLOTS:
		var s: Stack = _slots[TRANSMUTER][i]
		if s.id != &"":
			have[s.id] = have.get(s.id, 0) + s.n
			if not gems(s.rolls).is_empty():
				socketed.append(i)
	for recipe in _recipes:
		if recipe.empties_sockets:  # one batch, for exactly one socketed part (left out of the count)
			if socketed.size() != 1:
				continue
			var part_id: StringName = _slots[TRANSMUTER][socketed[0]].id
			var rest := have.duplicate()
			rest[part_id] -= 1
			if rest[part_id] == 0:
				rest.erase(part_id)
			var wants := {}
			for item in recipe.inputs:
				wants[item.id] = wants.get(item.id, 0) + 1
			if rest.keys().size() == wants.keys().size() and wants.keys().all(func(id): return rest.get(id, 0) >= wants[id]):
				return [recipe, 1, socketed[0]]
			continue
		var needs := {}
		for item in recipe.inputs:
			needs[item.id] = needs.get(item.id, 0) + 1
		if needs.keys().size() != have.keys().size() or not needs.keys().all(func(id): return have.has(id)):
			continue
		var batches: int = needs.keys().map(func(id): return have[id] / needs[id]).min()
		if batches > 0:
			return [recipe, batches, -1]
	return [null, 0, -1]

# The Transmuter's cells -> as many of their recipe's output as they make (what is left over stays);
# the recipe, or null if none matched
func transmute() -> RecipeData:
	var found := _transmuter_match()
	var recipe: RecipeData = found[0]
	if recipe == null:
		return null
	for item in recipe.inputs:  # one of each listed input per batch
		var left: int = found[1]
		for s: Stack in _slots[TRANSMUTER]:
			if s.id == item.id and left > 0:
				var n := mini(left, s.n)
				s.n -= n
				left -= n
	if found[2] >= 0:  # the part's gems are destroyed; the part stays
		_slots[TRANSMUTER][found[2]].rolls.erase("gems")
	_tidy(TRANSMUTER)
	if recipe.output == null:
		_changed()
		return recipe
	var made: int = recipe.output_count * found[1]
	var placed := _put_in(TRANSMUTER, recipe.output, made)
	_put(recipe.output, made - placed)  # no room left in the cells: carried instead
	_changed()
	return recipe

# Moves a stack (or `amount` of it; -1 = all) from a belt, belly or body slot (key: its index) or from the
# chest (key: the item id, or a body part's index in stash_parts) to another slot or the chest (key
# ignored). Onto the same item it tops it up; onto an empty slot it moves there; slot onto slot with
# another item, they swap (when each fits).
# Returns how many moved.
func move(from: StringName, from_key, to: StringName, to_key, amount := -1) -> int:
	var src: Stack
	if from == CHEST:
		src = Stack.new()
		if from_key is int:
			src.id = _stash_parts[from_key].id
			src.n = 1
			src.rolls = _stash_parts[from_key].rolls
		else:
			src.id = from_key
			src.n = stashed(_items[from_key])
	else:
		src = _slots[from][from_key]
	if src.id == &"" or (from == to and from_key == to_key):
		return 0
	var item: ItemData = _items[src.id]
	var n := src.n if amount < 0 else mini(amount, src.n)
	if to == CHEST:
		if from == CHEST:
			return 0
		if item.keeps_rolls():
			_stash_parts.append({id = src.id, rolls = src.rolls})
		else:
			_stash[src.id] = stashed(item) + n
		src.n -= n
	else:
		var dst: Stack = _slots[to][to_key]
		if not fits(to, to_key, item, src.rolls):
			return 0
		if dst.id == src.id and item.stack_size > 1:  # top up
			n = mini(n, item.stack_size - dst.n)
			dst.n += n
			src.n -= n
		elif dst.id == &"":
			n = mini(n, item.stack_size)
			dst.id = src.id
			dst.n = n
			dst.rolls = src.rolls
			src.n -= n
			if from == BELT and src.n == 0:  # the belt slot itself moved
				src.id = &""
		elif from != CHEST and n == src.n and fits(from, from_key, _items[dst.id], dst.rolls):  # swap
			var other := [dst.id, dst.n, dst.rolls]
			dst.id = src.id
			dst.n = src.n
			dst.rolls = src.rolls
			src.id = other[0]
			src.n = other[1]
			src.rolls = other[2]
			n = dst.n
		else:
			return 0
	if from == CHEST:
		if from_key is int:
			_stash_parts.remove_at(from_key)
		else:
			_stash[src.id] = src.n
	_tidy(from)
	_tidy(to)
	_changed()
	return n

# Chest -> carried, as a pickup would go (belt first); `amount` or as many as fit (-1)
func take(item: ItemData, amount := -1) -> int:
	var moved := _put(item, stashed(item) if amount < 0 else mini(amount, stashed(item)))
	_stash[item.id] = stashed(item) - moved
	_changed()
	return moved

# Everything in the belly -> the chest (the belt is left as it is); returns item -> amount moved
func store_all() -> Dictionary:
	var moves := {}
	for s: Stack in _slots[BELLY]:
		if s.id != &"":
			moves[_items[s.id]] = moves.get(_items[s.id], 0) + s.n
			if _items[s.id].keeps_rolls():
				_stash_parts.append({id = s.id, rolls = s.rolls})
			else:
				_stash[s.id] = _stash.get(s.id, 0) + s.n
			s.n = 0
	_tidy(BELLY)
	_changed()
	return moves

# The Sort button: the belly's stacks of one item joined (up to its stack_size) and put in order at the
# front, body parts after them; the chest's body parts put in the same order
func organize() -> void:
	var counts := {}  # id -> amount, not body parts
	var parts: Array = []  # {id, rolls}
	for s: Stack in _slots[BELLY]:
		if s.id == &"":
			continue
		if _items[s.id].keeps_rolls():
			parts.append({id = s.id, rolls = s.rolls})
		else:
			counts[s.id] = counts.get(s.id, 0) + s.n
		s.n = 0
	_tidy(BELLY)
	var i := 0
	for item: ItemData in all_items():
		var left: int = counts.get(item.id, 0)
		while left > 0:
			var s: Stack = _slots[BELLY][i]
			s.id = item.id
			s.n = mini(left, item.stack_size)
			left -= s.n
			i += 1
	parts.sort_custom(_part_before)
	for part in parts:
		var s: Stack = _slots[BELLY][i]
		s.id = part.id
		s.n = 1
		s.rolls = part.rolls
		i += 1
	_stash_parts.sort_custom(_part_before)
	_changed()

# Body parts in order: by part (BODY_PARTS), then best grade, then highest level
func _part_before(a: Dictionary, b: Dictionary) -> bool:
	if not (_items[a.id] is PartData and _items[b.id] is PartData):  # maps after the parts, deepest first
		if (_items[a.id] is PartData) != (_items[b.id] is PartData):
			return _items[a.id] is PartData
		return a.rolls.get("depth", 0) > b.rolls.get("depth", 0)
	var pa := BODY_PARTS.find(StringName((_items[a.id] as PartData).part))
	var pb := BODY_PARTS.find(StringName((_items[b.id] as PartData).part))
	if pa != pb:
		return pa < pb
	if a.rolls.get("grade", 0) != b.rolls.get("grade", 0):
		return a.rolls.get("grade", 0) > b.rolls.get("grade", 0)
	return a.rolls.get("level", 0) > b.rolls.get("level", 0)

# A belt slot dragged off the belt: what it holds goes to the belly, then the slot is freed (it stays
# if the belly has no room for all of it)
func clear_belt_slot(index: int) -> void:
	var s: Stack = _slots[BELT][index]
	if s.id == &"":
		return
	var item: ItemData = _items[s.id]
	s.n -= _put_in(BELLY, item, s.n)
	if s.n == 0:
		s.id = &""
	_changed()

# How many more of item could be carried
func _room(item: ItemData) -> int:
	var room := 0
	for s: Stack in _slots[BELT]:
		if s.id == item.id:
			room += item.stack_size - s.n
	for s: Stack in _slots[BELLY]:
		if s.id == item.id or s.id == &"":
			room += item.stack_size - s.n
	return room

# Belt slots of the item, then the belly; returns how many fit
func _put(item: ItemData, amount: int, item_level := Stats.depth, rolls := {}) -> int:
	var placed := 0
	for s: Stack in _slots[BELT]:
		if s.id == item.id:
			var n := mini(amount - placed, item.stack_size - s.n)
			s.n += n
			placed += n
	return placed + _put_in(BELLY, item, amount - placed, item_level, rolls)

# Into stacks of the item first, then empty slots
func _put_in(where: StringName, item: ItemData, amount: int, item_level := Stats.depth, rolls := {}) -> int:
	var placed := 0
	for empty in [false, true]:
		for s: Stack in _slots[where]:
			if s.id == (&"" if empty else item.id) and placed < amount:
				var n := mini(amount - placed, item.stack_size - s.n)
				s.id = item.id
				s.n += n
				placed += n
				if item.keeps_rolls() and s.rolls.is_empty():  # a new one: the rolls it dropped with, or rolled now
					s.rolls = rolls if not rolls.is_empty() else new_rolls(item, item_level)
	return placed

# Belly and body slots at 0 are freed (belt slots keep their item)
func _tidy(where: StringName) -> void:
	if where in [BELLY, BODY, TRANSMUTER, MAP, SELLING, SCRATCH]:
		for s: Stack in _slots[where]:
			if s.n <= 0:
				s.id = &""
				s.n = 0
				s.rolls = {}

func load_saved() -> void:
	_stash.clear()
	_stash_parts.clear()
	_shop_left = {}
	_shop_restock_at = 0
	_skipped = {}
	for where in _slots:
		_slots[where].clear()
		for i in {BELT: BELT_SLOTS, BELLY: BELLY_SLOTS, BODY: BODY_PARTS.size(), TRANSMUTER: TRANSMUTER_SLOTS, MAP: 1, SELLING: SELLING_SLOTS, SCRATCH: 1}[where]:
			_slots[where].append(Stack.new())
	var shared := ConfigFile.new()
	if shared.load(STASH_PATH) == OK:
		_read(shared, "stash", _stash)
		for part in shared.get_value("stash_parts", "list", []):
			if _items.has(StringName(part.id)):
				_stash_parts.append({id = StringName(part.id), rolls = _valid_rolls(part.rolls, _items[StringName(part.id)])})
		_shop_left = shared.get_value("shop", "left", {})
		_shop_restock_at = shared.get_value("shop", "restock_at", 0)
		for where in SHARED_SLOTS:
			_read_slots(shared, where)
		for id in shared.get_value("loot_filter", "skipped", []):
			if _items.has(StringName(id)):
				_skipped[StringName(id)] = true
	var file := ConfigFile.new()
	if file.load(save_path) == OK:
		for where in _slots:
			if not where in SHARED_SLOTS:
				_read_slots(file, where)
	else:  # no save: a new player
		var i := 0
		for id in STARTING_BELT:
			_slots[BELT][i].id = id
			_slots[BELT][i].n = STARTING_BELT[id]
			i += 1
	_push_gear()
	changed.emit()

# One place's slots from a save file, checked: items that no longer exist or don't fit are left out
func _read_slots(file: ConfigFile, where: StringName) -> void:
	var ids: PackedStringArray = file.get_value(where, "ids", PackedStringArray())
	var counts: PackedInt32Array = file.get_value(where, "counts", PackedInt32Array())
	var rolls: Array = file.get_value(where, "rolls", [])
	for i in mini(ids.size(), _slots[where].size()):
		var id := StringName(ids[i])
		if _items.has(id) and fits(where, i, _items[id]):
			_slots[where][i].id = id
			_slots[where][i].n = mini(counts[i] if i < counts.size() else 0, _items[id].stack_size)
			_slots[where][i].rolls = _valid_rolls(rolls[i] if i < rolls.size() else {}, _items[id])
	_tidy(where)

# Saved rolls, checked against what still exists in the game files: a map whose theme is gone gets a
# new one and drops lost modifiers; a part drops lost gems, and rolls new stats if its affixes are gone
func _valid_rolls(rolls: Dictionary, item: ItemData) -> Dictionary:
	if item.opens_map:
		if not map_theme(rolls):
			rolls.theme = _random_theme()
		rolls.mods = rolls.get("mods", []).filter(func(id): return _map_mods.has(id))
		return rolls
	if not item is PartData:
		return {}
	if rolls.has("gems"):
		rolls.gems = rolls.gems.filter(func(id): return _items.has(StringName(id))).map(func(id): return StringName(id)) \
			.slice(0, PartData.SOCKETS.get((item as PartData).part, 0))
	if is_shattered(rolls) or procured(rolls):
		return rolls
	if rolls.has("prefix") and _affixes.has(rolls.prefix) and _affixes.has(rolls.get("suffix", rolls.prefix)):
		if not _affixes.has(rolls.get("inherent", rolls.prefix)):
			rolls.erase("inherent")
		if not rolls.has("inherent"):  # its inherent stat was removed from the game: a new one
			_roll_inherent(rolls, item as PartData)
		return rolls
	return roll_part(item as PartData)

# The equipped parts' rolls -> the robot's stats
var _gear_pushed = null

func _push_gear() -> void:
	var bonuses := []
	for s: Stack in _slots[BODY]:
		if s.id != &"" and not is_shattered(s.rolls):
			for stat in part_stats(s.rolls):
				bonuses.append([stat[0], stat[1], _affixes[stat[0]].percent])
			for bonus in gem_bonuses(_items[s.id] as PartData, s.rolls):
				bonuses.append([bonus[0], bonus[1], _affixes[bonus[0]].percent if _affixes.has(bonus[0]) else false])
	if bonuses != _gear_pushed:  # stats only change with the body parts
		_gear_pushed = bonuses
		Stats.set_gear(bonuses)

func _read(file: ConfigFile, section: String, into: Dictionary) -> void:
	if not file.has_section(section):
		return
	for id in file.get_section_keys(section):
		if _items.has(StringName(id)):
			into[StringName(id)] = into.get(StringName(id), 0) + int(file.get_value(section, id))

var _saving := false  # a save is waiting for the end of this frame

# After any change: saved, gear pushed to Stats and `changed` sent once at the end of the frame, however many
# changes it had (a pile of coins pulled in at once is one save, not one each)
func _changed() -> void:
	if not _saving:
		_saving = true
		_save.call_deferred()

func _save() -> void:
	_saving = false
	var shared := ConfigFile.new()
	for id in _stash:
		if _stash[id] > 0:
			shared.set_value("stash", id, _stash[id])
	shared.set_value("stash_parts", "list", _stash_parts)
	shared.set_value("shop", "left", _shop_left)
	shared.set_value("shop", "restock_at", _shop_restock_at)
	shared.set_value("loot_filter", "skipped", _skipped.keys())
	var file := ConfigFile.new()
	for where in _slots:
		var ids := PackedStringArray()
		var counts := PackedInt32Array()
		var rolls := []
		for s: Stack in _slots[where]:
			ids.append(s.id)
			counts.append(s.n)
			rolls.append(s.rolls)
		var to := shared if where in SHARED_SLOTS else file
		to.set_value(where, "ids", ids)
		to.set_value(where, "counts", counts)
		to.set_value(where, "rolls", rolls)
	if save_path != "":
		shared.save(STASH_PATH)
		file.save(save_path)
	_push_gear()
	changed.emit()

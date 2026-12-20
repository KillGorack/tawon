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
## - the Transmuter (at home): TRANSMUTER_SLOTS slots of anything; transmute() turns them into a recipe's
##   output (RECIPES_DIR) when they match one exactly. What is left in it stays there (it is saved).
## Money is the coins and gems carried and in the chest (ItemData.value); the home shop (SHOP) sells
## from a stock that refills every restock_minutes.

signal changed

const ITEMS_DIR := "res://Items/data/"
const AFFIXES_DIR := "res://Items/affixes/"
const RECIPES_DIR := "res://Items/recipes/"
const MAP_MODS_DIR := "res://Items/map_mods/"
const THEMES_DIR := "res://Levels/themes/"  # a Depth Map is of one of these
const BELT_SLOTS := 5
const BELLY_SLOTS := 32
const BELT := &"belt"
const STARTING_BELT := {&"waypin": 2, &"key": 2}  # what a new player starts with on the belt
const BELLY := &"belly"
const BODY := &"body"
const CHEST := &"chest"
const TRANSMUTER := &"transmuter"
const TRANSMUTER_SLOTS := 9
const SELLING := &"selling"  # the shop's cells: things put there to sell together
const SELLING_SLOTS := 12
const MAP := &"map"  # the home Map Table's one slot: the Depth Map to open
const MAP_SPREAD := 5  # a map's depth is the depth it dropped at, give or take at most this
const MAP_SPREAD_SD := 2.0  # how far it usually strays (a bell curve): +/-1 and 2 common, 4 and 5 rare
const MAP_MOD_CHANCES := [0.35, 0.4, 0.25]  # of a map having no modifier, one, two (MapMod)
const MAP_MOD_MAX := 5  # the most a map can hold (added with a Map Modifier)
const BODY_PARTS: Array[StringName] = [&"head", &"core", &"weapon_arm", &"claw_arm", &"left_leg", &"right_leg", &"cogpiece", &"sprocket", &"sprocket"]
const GRADES := ["Stock", "Tuned", "Bespoke"]
const GRADE_CHANCES := [0.70, 0.25, 0.05]  # how often a new part rolls each grade
const BESPOKE := 2  # the grade in GRADES
const BESPOKE_BOOST := 1.5
const SHATTER_CHANCE := 0.05  # a reroll shatters the part instead: it keeps its name, grey, with no stats
const CRACK_CHANCE := 0.1  # a full reroll (ItemData.rerolls_grade) that survives: one of its stats comes out doubled, unmarked
const SHOP: ShopData = preload("res://Items/shop/shop.tres")
var save_path := ""  # the character in use (Characters); "" = none, nothing saves
const STASH_PATH := "user://stash.cfg"  # the home chest and the shop: shared by every character

class Stack:
	var id := &""  # &"" = an empty slot
	var n := 0
	var rolls := {}  # a body part's: {grade, prefix, prefix_value, [suffix, suffix_value], [inherent, inherent_value], level}
	                 # (affixes by stat)

var _items := {}  # id -> ItemData
var _affixes := {}  # stat -> AffixData
var _stash := {}  # id -> int (not body parts)
var _stash_parts: Array = []  # body parts in the chest: {id, rolls} each
var _slots := {BELT: [], BELLY: [], BODY: [], TRANSMUTER: [], MAP: [], SELLING: []}  # where -> Array of Stack
var _recipes: Array[RecipeData] = []
var _map_mods := {}  # id -> MapMod
var _shop_left := {}  # item id -> how many the shop has left (not there = its full stock)
var _shop_restock_at := 0  # unix time
var _shop_parts: Array = []  # the body parts the shop has for sale: {id, rolls} each

func _ready() -> void:
	for file in ResourceLoader.list_directory(ITEMS_DIR):
		var item := load(ITEMS_DIR + file) as ItemData
		if item:
			_items[item.id] = item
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

# A part a reroll broke (SHATTER_CHANCE): no stats, can't be rerolled again
func is_shattered(rolls: Dictionary) -> bool:
	return rolls.get("shattered", false)

# A body part's full name ("Robust Weapon Arm of Longevity"); other items: their name
func full_name(item: ItemData, rolls: Dictionary) -> String:
	if item.opens_map and map_theme(rolls):
		return map_theme(rolls).display_name + " Map"
	if rolls.is_empty() or not item is PartData:
		return item.display_name
	if is_shattered(rolls):
		return "Shattered " + item.display_name
	var text := "%s %s" % [_affixes[rolls.prefix].prefix, item.display_name]
	return text + " " + _affixes[rolls.suffix].suffix if rolls.has("suffix") else text

# A body part's tint: the colour picked for it (set_color), else its prefix's (transparent: none, plain)
func tint(rolls: Dictionary) -> Color:
	return rolls.color if rolls.has("color") else prefix_color(rolls)

# Its prefix's colour, whatever it is painted (its name is shown in it)
func prefix_color(rolls: Dictionary) -> Color:
	return _affixes[rolls.prefix].color if rolls.has("prefix") else Color(1, 1, 1, 0)

# Paints the body part at where/key (places as item_at): a colour, transparent for plain (its own metal),
# or null for its prefix's colour again. Looks only: stats never change.
func set_color(where: StringName, key, color: Variant) -> void:
	var rolls := rolls_at(where, key).duplicate()
	if color == null:
		rolls.erase("color")
	else:
		rolls.color = color
	if where == CHEST:
		_stash_parts[key].rolls = rolls
	else:
		_slots[where][key].rolls = rolls
	_changed()

# A body part's rolled stats as they read: prefix first ("+24 max life", "+2% attack speed")
func roll_lines(rolls: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	for mod: MapMod in map_mods(rolls):  # a Depth Map's modifiers
		lines.append("%s: %s" % [mod.display_name, mod.about])
	if rolls.has("prefix"):
		lines.append(_affixes[rolls.prefix].text(rolls.prefix_value))
	if rolls.has("suffix"):
		lines.append(_affixes[rolls.suffix].text(rolls.suffix_value))
	if rolls.has("inherent"):
		lines.append(_affixes[rolls.inherent].text(rolls.inherent_value))
	return lines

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

# weak: its stats from the weaker half of their ranges (the shop's parts)
func roll_part(part: PartData, level := Stats.depth, grade := -1, weak := false) -> Dictionary:
	if grade < 0:
		grade = _roll_grade()
	var boost := BESPOKE_BOOST if grade == BESPOKE else 1.0
	var stats := _affixes.keys().filter(func(stat): return not _affixes[stat].inherent_only)
	var prefix := _pick_affix(stats)
	var rolls := {grade = grade, level = level, prefix = prefix, prefix_value = _part_roll(part, prefix, true, level, boost, weak)}
	if grade > 0:  # a different stat, one with a suffix (an affix without one is prefix-only)
		var suffix := _pick_affix(stats.filter(func(stat): return stat != prefix and _affixes[stat].suffix != ""))
		rolls.suffix = suffix
		rolls.suffix_value = _part_roll(part, suffix, false, level, boost, weak)
	_roll_inherent(rolls, part)
	return rolls

# One of these affix stats at random, by their weights
func _pick_affix(stats: Array) -> StringName:
	var r: float = randf() * stats.reduce(func(sum, stat): return sum + _affixes[stat].weight, 0.0)
	for stat in stats:
		r -= _affixes[stat].weight
		if r < 0.0:
			return stat
	return stats[-1]

# An affix's roll on this part: on a cogpiece or sprocket held to its jewellery_cap, if it has one
func _part_roll(part: PartData, stat: StringName, as_prefix: bool, level: int, boost: float, weak: bool) -> float:
	var affix: AffixData = _affixes[stat]
	var value := affix.roll(as_prefix, level, boost, weak)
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
	for grade in GRADES.size():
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

# What all coins and gems are worth, carried and in the chest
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
		_stock_parts()
		_shop_restock_at = now + int(SHOP.restock_minutes * 60.0)

# New body parts for sale: SHOP.part_count random ones, Stock grade, weak rolls, at the deepest depth reached
func _stock_parts() -> void:
	var parts := all_items().filter(func(item): return item is PartData and not item.part in PartData.JEWELLERY)
	_shop_parts = []
	for i in SHOP.part_count:
		var part: PartData = parts.pick_random()
		_shop_parts.append({id = part.id, rolls = roll_part(part, Stats.max_depth, 0, true)})

# The body parts for sale ({id, rolls} each)
func shop_parts() -> Array:
	_restock_if_due()
	return _shop_parts

# Pays SHOP.part_price for the shop's part at `index` and carries it (into the chest if there is no room);
# false if it is too dear
func buy_part(index: int) -> bool:
	if index >= shop_parts().size() or money() < SHOP.part_price:
		return false
	_pay(SHOP.part_price)
	var bought: Dictionary = _shop_parts.pop_at(index)
	var part: ItemData = _items[bought.id]
	if _put(part, 1, bought.rolls.level, bought.rolls) == 0:
		_stash_parts.append(bought)
	_changed()
	return true

# What the shop pays for one of the item at a place (as item_at): a body part by its grade, anything else
# its sell_price; 0 = it won't buy it (coins and gems: they are money)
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

# A Reroll Die (ItemData.rerolls_parts) at from/from_key dropped on the body part at where/key (places as
# item_at): spends the die and rolls all the part's stats anew, keeping its grade and item level.
# False (nothing changes) if it is not a die on a part.
# returns &"rerolled", &"shattered" (SHATTER_CHANCE) or &"" (nothing done)
func reroll(from: StringName, from_key, where: StringName, key) -> StringName:
	var die := item_at(from, from_key)
	var part := item_at(where, key) as PartData
	if die == null or not die.rerolls_parts or part == null or is_shattered(rolls_at(where, key)):
		return &""
	var old := rolls_at(where, key)
	var shatters := randf() < SHATTER_CHANCE
	var grade: int = -1 if die.rerolls_grade else old.grade  # -1: a new grade too
	var rolls := {grade = old.grade, level = old.level, shattered = true} if shatters else roll_part(part, old.level, grade)
	if die.rerolls_grade and not shatters and randf() < CRACK_CHANCE:
		var doubled: String = ["prefix_value", "suffix_value", "inherent_value"].filter(func(k): return rolls.has(k)).pick_random()
		rolls[doubled] *= 2.0
	for kept in ["gems", "color"]:  # socketed gems stay in; its paint stays on
		if old.has(kept):
			rolls[kept] = old[kept]
	if where == CHEST:
		_stash_parts[key].rolls = rolls
	else:
		_slots[where][key].rolls = rolls
	_spend(from, from_key, die)
	_changed()
	return &"shattered" if shatters else &"rerolled"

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
	if where == CHEST:
		_stash_parts[key].rolls = rolls
	else:
		_slots[where][key].rolls = rolls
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
	if where == CHEST:
		_stash_parts[key].rolls = rolls
	else:
		_slots[where][key].rolls = rolls
	_spend(from, from_key, item)
	_changed()
	return true

# Whether `stone` (an Echostone: ItemData.copy_odds) can copy the item in belly slot `key`: never another
# Echostone, and only with room in the belly for the most copies it can make, so a lucky roll is never lost
func can_copy(stone: ItemData, where: StringName, key) -> bool:
	if stone == null or stone.copy_odds.is_empty() or where != BELLY or not key is int:
		return false
	var target := item_in(BELLY, key)
	return target != null and target.copy_odds.is_empty() and _room_in(BELLY, target) >= stone.copy_odds.size()

# How many more of `item` fit in `where`: its stacks' room, and empty slots
func _room_in(where: StringName, item: ItemData) -> int:
	var room := 0
	for s: Stack in _slots[where]:
		if s.id == &"":
			room += item.stack_size
		elif s.id == item.id and not item.keeps_rolls():
			room += item.stack_size - s.n
	return room

# Uses the Echostone at from/from_key on the item in belly slot `key` (as can_copy): 1 to 5 exact copies
# (a part's rolls and socketed gems, a map's world) into the belly, one item copied, never a whole stack.
# How many were made (0: nothing done)
func copy_item(from: StringName, from_key, key: int) -> int:
	var stone := item_at(from, from_key)
	if not can_copy(stone, BELLY, key):
		return 0
	var target := item_in(BELLY, key)
	var rolls := rolls_at(BELLY, key)
	var r: float = randf() * Array(stone.copy_odds).reduce(func(sum, w): return sum + w, 0.0)
	var copies := 1
	while copies < stone.copy_odds.size() and r >= stone.copy_odds[copies - 1]:
		r -= stone.copy_odds[copies - 1]
		copies += 1
	_spend(from, from_key, stone)
	if target.keeps_rolls():
		for i in copies:
			_put_in(BELLY, target, 1, 1, rolls.duplicate(true))
	else:
		_put_in(BELLY, target, copies)
	_changed()
	return copies

# One of `item` used up from where it lies
func _spend(from: StringName, from_key, item: ItemData) -> void:
	if from == CHEST:
		_stash[item.id] -= 1
	else:
		_slots[from][from_key].n -= 1
		_tidy(from)

# Destroys the body part or Depth Map at where/key (belly or body slot, or chest index); other items stay
func destroy(where: StringName, key: Variant) -> void:
	if not item_at(where, key).keeps_rolls():
		return
	if where == CHEST:
		_stash_parts.remove_at(key)
	else:
		_slots[where][key].n = 0
		_tidy(where)
	_changed()

# Destroys every map in the chest whose depth is in first..last; how many went
func destroy_maps(first: int, last: int) -> int:
	var before := _stash_parts.size()
	_stash_parts = _stash_parts.filter(func(p): return not (_items[p.id].opens_map and p.rolls.get("depth", 0) >= first and p.rolls.get("depth", 0) <= last))
	if _stash_parts.size() != before:
		_changed()
	return before - _stash_parts.size()

# Whether item may go in that slot: the belt takes usable items, a body slot only its own part
func fits(where: StringName, index: int, item: ItemData) -> bool:
	match where:
		BELT:
			return item.is_usable()
		BODY:
			return item is PartData and item.part == BODY_PARTS[index]
		MAP:
			return item.opens_map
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
		if not fits(to, to_key, item):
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
		elif from != CHEST and n == src.n and fits(from, from_key, _items[dst.id]):  # swap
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
	if where in [BELLY, BODY, TRANSMUTER, MAP, SELLING]:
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
	_shop_parts = []
	for where in _slots:
		_slots[where].clear()
		for i in {BELT: BELT_SLOTS, BELLY: BELLY_SLOTS, BODY: BODY_PARTS.size(), TRANSMUTER: TRANSMUTER_SLOTS, MAP: 1, SELLING: SELLING_SLOTS}[where]:
			_slots[where].append(Stack.new())
	var shared := ConfigFile.new()
	if shared.load(STASH_PATH) == OK:
		_read(shared, "stash", _stash)
		for part in shared.get_value("stash_parts", "list", []):
			if _items.has(StringName(part.id)):
				_stash_parts.append({id = StringName(part.id), rolls = _valid_rolls(part.rolls, _items[StringName(part.id)])})
		_shop_left = shared.get_value("shop", "left", {})
		_shop_restock_at = shared.get_value("shop", "restock_at", 0)
		_shop_parts = shared.get_value("shop", "parts", []).filter(func(p): return _items.has(StringName(p.id)) and _items[StringName(p.id)] is PartData)
	var file := ConfigFile.new()
	if file.load(save_path) == OK:
		for where in _slots:
			var ids: PackedStringArray = file.get_value(where, "ids", PackedStringArray())
			var counts: PackedInt32Array = file.get_value(where, "counts", PackedInt32Array())
			var rolls: Array = file.get_value(where, "rolls", [])
			for i in mini(ids.size(), _slots[where].size()):
				var id := StringName(ids[i])
				if _items.has(id) and fits(where, i, _items[id]):
					_slots[where][i].id = id
					_slots[where][i].n = mini(counts[i] if i < counts.size() else 0, _items[id].stack_size)
					_slots[where][i].rolls = _valid_rolls(rolls[i] if i < rolls.size() else {}, _items[id])
		_tidy(BELLY)
		_tidy(BODY)
		_tidy(TRANSMUTER)
		_tidy(MAP)
		_tidy(SELLING)
	else:  # no save: a new player
		var i := 0
		for id in STARTING_BELT:
			_slots[BELT][i].id = id
			_slots[BELT][i].n = STARTING_BELT[id]
			i += 1
	_push_gear()
	changed.emit()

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
	if is_shattered(rolls):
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
		if s.rolls.has("prefix"):  # not empty or shattered
			bonuses.append([s.rolls.prefix, s.rolls.prefix_value, _affixes[s.rolls.prefix].percent])
			for key in ["suffix", "inherent"]:
				if s.rolls.has(key):
					bonuses.append([s.rolls[key], s.rolls[key + "_value"], _affixes[s.rolls[key]].percent])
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
	shared.set_value("shop", "parts", _shop_parts)
	var file := ConfigFile.new()
	for where in _slots:
		var ids := PackedStringArray()
		var counts := PackedInt32Array()
		var rolls := []
		for s: Stack in _slots[where]:
			ids.append(s.id)
			counts.append(s.n)
			rolls.append(s.rolls)
		file.set_value(where, "ids", ids)
		file.set_value(where, "counts", counts)
		file.set_value(where, "rolls", rolls)
	if save_path != "":
		shared.save(STASH_PATH)
		file.save(save_path)
	_push_gear()
	changed.emit()

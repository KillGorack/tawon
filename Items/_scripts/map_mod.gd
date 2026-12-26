class_name MapMod
extends Resource
## One Depth Map modifier, one file per modifier in res://Items/map_mods/. Every one makes the map's
## world harder; most pay back with better loot. A map rolls up to Inventory.MAP_MODS_MAX of them
## (no two the same). Multipliers stack by multiplying, the others by adding (product() / sum()).

@export var id: StringName
@export var display_name := ""  # its line on the map's tooltip, before `about`
@export var about := ""  # what it does, in short ("+60% monsters, +15% items")

@export_group("Harder")
@export var monster_count := 1.0  # times the monsters on their own
@export var monster_health := 1.0
@export var monster_damage := 1.0  # times what a bite or shell does
@export var monster_speed := 1.0
@export var extra_packs := 0  # more bosses, each with its minions
@export var extra_minions := 0  # more minions in each pack
@export var elite_chance := 1.0  # times the chance of a Lieutenant or Veteran
@export var extra_tanks := 0
@export var immune_to: StringName = &""  # every monster immune to this element (Monster.IMMUNITIES)
@export var size := 1.0  # times the world's width and height

@export_group("Loot")
@export var item_quantity := 0.0  # each item dropped may drop twice: this chance
@export var part_chance := 1.0  # times a monster's chance of a body part
@export var item_level := 0  # added to the item level of the parts it drops
@export var boost_items: Array[ItemData] = []  # these drop `boost` times as often (0: never)
@export var boost := 1.0
@export var experience := 1.0  # times the XP monsters give

# Its line on the map's card and on the screen while the map is played
func line() -> String:
	return "%s: %s" % [display_name, about]

static func product(mods: Array, field: StringName) -> float:
	var total := 1.0
	for mod in mods:
		total *= mod.get(field)
	return total

static func sum(mods: Array, field: StringName) -> float:
	var total := 0.0
	for mod in mods:
		total += mod.get(field)
	return total

# How often an item drops in a world with these mods (LootTable.roll)
static func boost_for(mods: Array, item: ItemData) -> float:
	var total := 1.0
	for mod in mods:
		if item in mod.boost_items:
			total *= mod.boost
	return total

class_name LootDrop
extends Node
## Add as a child of anything that drops items (chest, monster...). Call drop() when it
## should pay out; the world listens to `dropped` and pops the items onto the floor.

signal dropped(source: Node2D, items: Array[ItemData], item_level: int, procured: ProcuredData)

const LEVEL_SPREAD := 3  # a dropped part's item level is up to this many levels either side

@export var loot: LootTable

# Rolls `loot`, or another table when given one. `bonus`: each item dropped gets this chance of
# a second copy (0.5 = about half as much again). `part_chance`: of one random body part too, whose
# item level is the depth plus `level_bonus`, give or take LEVEL_SPREAD
# (a Depth Map's modifiers add to all three: MapMod). `procured_chance`: of a Procured part too (a boss's)
func drop(table: LootTable = null, bonus := 0.0, part_chance := 0.0, level_bonus := 0, procured_chance := 0.0) -> void:
	bonus += MapMod.sum(Stats.map_mods, &"item_quantity")
	part_chance *= MapMod.product(Stats.map_mods, &"part_chance")
	level_bonus += int(MapMod.sum(Stats.map_mods, &"item_level"))
	var items := (table if table else loot).roll()
	for item in items.duplicate():
		if randf() < bonus:
			items.append(item)
	if randf() < part_chance:
		items.append(Inventory.all_items().filter(func(item): return item is PartData and not item.part in PartData.JEWELLERY).pick_random())
	var procured := Inventory.random_procured() if randf() < procured_chance else null
	dropped.emit(get_parent(), items, maxi(1, Stats.world_depth() + level_bonus + randi_range(-LEVEL_SPREAD, LEVEL_SPREAD)), procured)

class_name LootTable
extends Resource
## What a chest (or anything else) can drop. Each entry rolls on its own.

@export var entries: Array[LootEntry] = []

# What drops at the current depth (LootEntry.chance_at), some more or less often in a Depth Map (MapMod)
func roll() -> Array[ItemData]:
	var drops: Array[ItemData] = []
	for entry in entries:
		if randf() < entry.chance_at(Stats.world_depth()) * MapMod.boost_for(Stats.map_mods, entry.item):
			for i in randi_range(entry.min_amount, entry.max_amount):
				drops.append(entry.item)
	return drops

class_name LootTable
extends Resource
## What a chest (or anything else) can drop. Each entry rolls on its own.

@export var entries: Array[LootEntry] = []

func roll() -> Array[ItemData]:
	var drops: Array[ItemData] = []
	for entry in entries:
		if randf() < entry.chance:
			for i in randi_range(entry.min_amount, entry.max_amount):
				drops.append(entry.item)
	return drops

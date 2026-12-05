class_name LootEntry
extends Resource
## One line of a loot table: this item drops with `chance` (0..1), between min and max of it.

@export var item: ItemData
@export_range(0.0, 1.0) var chance := 1.0
@export var min_amount := 1
@export var max_amount := 1

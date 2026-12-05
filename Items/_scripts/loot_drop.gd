class_name LootDrop
extends Node
## Add as a child of anything that drops items (chest, spider...). Call drop() when it
## should pay out; the world listens to `dropped` and pops the items onto the floor.

signal dropped(source: Node2D, items: Array[ItemData])

@export var loot: LootTable

# Rolls `loot`, or another table when given one. `bonus`: each item dropped gets this chance of
# a second copy (0.5 = about half as much again)
func drop(table: LootTable = null, bonus := 0.0) -> void:
	var items := (table if table else loot).roll()
	for item in items.duplicate():
		if randf() < bonus:
			items.append(item)
	dropped.emit(get_parent(), items)

@tool
class_name CollectGoal
extends QuestGoal
## Find things that monsters and chests drop. They go to the quest, not into the bag.

## A row for each thing: Add Element, then click it and pick New QuestFind
@export var things: Array[QuestFind] = []

func text() -> String:
	return "Find:"

func progress_text(got: Dictionary) -> String:
	var found := 0
	var all := 0
	for thing in finds():
		found += mini(got.get(thing.item.id, 0), thing.amount)
		all += thing.amount
	return "Found %d / %d" % [found, all]

func is_done(got: Dictionary) -> bool:
	return finds().all(func(thing): return got.get(thing.item.id, 0) >= thing.amount)

# A row still empty in the Inspector is left out
func finds() -> Array[QuestFind]:
	return things.filter(func(thing): return thing != null and thing.item != null)

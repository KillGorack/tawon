class_name QuestData
extends Resource
## One quest: a file in quests/data/. Any file there is in the game; its file name is how a save remembers it, so don't
## rename one players may have. The easy way to a new one: duplicate a file and change it.

## Its name, on the talk box and the screen
@export var title := ""
## Offered from this depth on
@export_range(1, 1000) var first_depth := 1
## The quest to finish before this one is offered. Empty: none
@export var after: QuestData
## What to do. A new one: click it and pick a goal, such as New KillGoal
@export var goal: QuestGoal

@export_group("What he says")
## Offering it. A line with only --- starts a new page (the player clicks Next)
@export_multiline var offer := ""
## When talked to before it is finished (--- works here too)
@export_multiline var underway := ""
## Handing over the reward (--- works here too)
@export_multiline var done := ""

@export_group("Reward")
@export var xp := 0
## Gold Coins
@export var coins := 0
## Any file from items/data/. Empty: no item
@export var item: ItemData
@export var item_amount := 1

func id() -> String:
	return resource_path.get_file().get_basename()

## What he says, cut at the lines with only ---
func pages(text: String) -> Array[String]:
	var list: Array[String] = [""]
	for line in text.split("\n"):
		if line.strip_edges() == "---":
			list.append("")
		else:
			list[-1] += line + "\n"
	list.assign(list.map(func(page): return page.strip_edges()).filter(func(page): return page != ""))
	return list if not list.is_empty() else [""] as Array[String]

## item -> how many of it
func items() -> Dictionary:
	var list := {}
	if coins > 0:
		list[Inventory.get_item(&"coin_gold")] = coins
	if item:
		list[item] = list.get(item, 0) + item_amount
	return list

## "100 XP, 5 x Gold Coin"
func reward_text() -> String:
	var parts := PackedStringArray()
	if xp > 0:
		parts.append("%d XP" % xp)
	var given := items()
	for thing: ItemData in given:
		parts.append("%d x %s" % [given[thing], thing.display_name] if given[thing] > 1 else thing.display_name)
	return ", ".join(parts)

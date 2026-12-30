@tool
class_name QuestFind
extends Resource
## One of the things a CollectGoal asks for. It only drops while the quest is under way and more of it is needed.

enum From {MONSTERS, CHESTS, BOTH}

## A file from quests/items/, or any from items/data/
@export var item: ItemData
@export_range(1, 1000) var amount := 1
## How rare: 200 = one in every 200 monsters (or chests) drops it
@export_range(1, 10000) var one_in := 100
@export var from := From.BOTH

func drops(chest: bool) -> bool:
	return from != (From.MONSTERS if chest else From.CHESTS) and randf() * one_in < 1.0

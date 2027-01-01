extends Node
## The character's quests: those under way and how far each is, and those finished. Any number can be under way; the next offered
## is the first file in quests/data/ (by name) that is neither, whose `after` is finished, and deep enough. Saved to save_path on
## every change.

signal changed
signal goal_reached(quest: QuestData)
signal thing_found(item: ItemData)  # and there are more to find

const DIR := "res://quests/data/"

var save_path := ""  # the character in use (Characters); "" = none, nothing saves
var under_way := {}  # QuestData -> what is done of its goal (QuestGoal): a name -> how many; the oldest first
var _finished: Array = []  # ids
var _all := []

func _ready() -> void:
	_all = Stats.load_all(DIR)
	for quest: QuestData in _all.filter(func(q): return q.goal == null):
		push_warning("The quest %s has no Goal: left out" % quest.id())
		_all.erase(quest)

func load_saved() -> void:
	var file := ConfigFile.new()
	file.load(save_path)
	_finished = file.get_value("quests", "finished", [])
	var saved: Dictionary = file.get_value("quests", "under_way", {})
	var single: String = file.get_value("quests", "current", "")  # saved when there was only one at a time
	if single != "":
		saved = {single: file.get_value("quests", "got", {})}
	under_way = {}
	for id: String in saved:
		for quest: QuestData in _all.filter(func(q): return q.id() == id):
			under_way[quest] = saved[id]
	changed.emit()

func _changed() -> void:
	if save_path != "":
		var saved := {}
		for quest: QuestData in under_way:
			saved[quest.id()] = under_way[quest]
		var file := ConfigFile.new()
		file.set_value("quests", "finished", _finished)
		file.set_value("quests", "under_way", saved)
		file.save(save_path)
	changed.emit()

## The quest he has for you now; null = none
func offered() -> QuestData:
	for quest: QuestData in _all:
		if Stats.depth >= quest.first_depth and not quest in under_way and not quest.id() in _finished \
				and (quest.after == null or quest.after.id() in _finished):
			return quest
	return null

## What is done of a quest's goal
func got(quest: QuestData) -> Dictionary:
	return under_way.get(quest, {})

func is_done(quest: QuestData) -> bool:
	return quest in under_way and quest.goal.is_done(under_way[quest])

func is_finished(id: String) -> bool:
	return id in _finished

## Those with a reward waiting
func done() -> Array:
	return under_way.keys().filter(is_done)

## Those with something left to do
func unfinished() -> Array:
	return under_way.keys().filter(func(quest): return not is_done(quest))

func accept(quest: QuestData) -> void:
	under_way[quest] = {}
	_changed()

func on_kill(monster: Monster) -> void:
	for quest: QuestData in unfinished():
		if quest.goal.counts_kill(monster):
			_add(quest, KillGoal.KILLS)

## The things still to find
func wanted() -> Array[QuestFind]:
	var list: Array[QuestFind] = []
	for quest: QuestData in unfinished():
		list.append_array(_missing(quest))
	return list

func wants(item: ItemData) -> bool:
	return wanted().any(func(thing): return thing.item == item)

## One found: it goes to the oldest quest that needs it
func find(item: ItemData) -> void:
	for quest: QuestData in unfinished():
		if _missing(quest).any(func(thing): return thing.item == item):
			_add(quest, item.id)
			if not is_done(quest):
				thing_found.emit(item)
			return

func _missing(quest: QuestData) -> Array[QuestFind]:
	return quest.goal.finds().filter(func(thing): return got(quest).get(thing.item.id, 0) < thing.amount)

func _add(quest: QuestData, what: StringName) -> void:
	under_way[quest][what] = got(quest).get(what, 0) + 1
	_changed()
	if is_done(quest):
		goal_reached.emit(quest)

## The finished quest is closed; the caller pays its reward
func hand_in(quest: QuestData) -> void:
	under_way.erase(quest)
	_finished.append(quest.id())
	_changed()

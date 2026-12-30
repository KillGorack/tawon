class_name Npc
extends Interactable
## Ned. He turns up in the stitched worlds (game.gd) and gives quests (Quests), and pays for them at the player's home. The gear
## over his head shows how they stand.

const NAME := "Ned"

signal talked

## What he says when he has no quest
@export_multiline var no_quest := ""

## false (at home): he pays, and has no new quests
var offers := true:
	set(value):
		offers = value
		_mark()

@onready var marker: QuestMarker = $Marker

func _ready() -> void:
	var anim: AnimationPlayer = $Model.find_children("*", "AnimationPlayer")[0]
	anim.play("idle")
	Quests.changed.connect(_mark)
	_mark()

func _mark() -> void:
	marker.state = state()

## How things stand with him, here: a reward comes before a new quest, and that before those under way
func state() -> QuestMarker.State:
	if not Quests.done().is_empty():
		return QuestMarker.State.DONE
	if offers and Quests.offered():
		return QuestMarker.State.NEW
	return QuestMarker.State.NONE if Quests.under_way.is_empty() else QuestMarker.State.UNDERWAY

func interact() -> void:
	talked.emit()

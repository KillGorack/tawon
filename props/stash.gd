class_name Stash
extends Interactable
## The home chest. interact() opens the lid and emits `opened`, which shows the stash panel; close() (the panel's Close
## button, or walking away) shuts it again.

signal opened
signal closed

const LID_OPEN := deg_to_rad(50.0)  # as in its .blend
const LID_SECONDS := 0.3
const SOUND := preload("res://audio/sfx/chest_creak.ogg")

@onready var lid: Node3D = $Model/lid

var is_open := false

func can_interact() -> bool:
	return not is_open

func interact() -> void:
	is_open = true
	Music.play_sfx(SOUND)
	_turn_lid(LID_OPEN)
	opened.emit()

func close() -> void:
	if is_open:
		is_open = false
		_turn_lid(0.0)
		closed.emit()

func _turn_lid(angle: float) -> void:
	create_tween().tween_property(lid, "rotation:z", angle, LID_SECONDS)

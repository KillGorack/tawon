extends StaticBody2D
## The home chest. interact() (clicked, walked up to) opens the lid and emits `opened`, which shows
## the stash panel; close() (the panel's Close button, or walking away) shuts it again.

signal opened
signal closed

@export var lid_seconds := 0.3
@export var open_sound: AudioStream

@onready var sprite: Sprite2D = $Sprite2D

var is_open := false

func can_interact() -> bool:
	return not is_open

func can_open() -> bool:
	return true

func interact() -> void:
	if is_open:
		return
	is_open = true
	Music.play_sfx(open_sound)
	create_tween().tween_property(sprite, "frame", sprite.hframes - 1, lid_seconds)
	opened.emit()

func close() -> void:
	if not is_open:
		return
	is_open = false
	create_tween().tween_property(sprite, "frame", 0, lid_seconds)
	closed.emit()

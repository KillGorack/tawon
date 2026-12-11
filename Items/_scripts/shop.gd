extends StaticBody2D
## The home shop: a hole in the wall (placeholder art). interact() (clicked, walked up to) emits
## `opened`, which shows the shop panel; close() (its Close button, or walking away) shuts it.
## Same calls as the home chest (stash.gd), so the world treats them alike.

signal opened
signal closed

@onready var sprite: Sprite2D = $Sprite2D

var is_open := false

func can_interact() -> bool:
	return not is_open

func can_open() -> bool:
	return true

func interact() -> void:
	if not is_open:
		is_open = true
		opened.emit()

func close() -> void:
	if is_open:
		is_open = false
		closed.emit()

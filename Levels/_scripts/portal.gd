extends Area2D
## A waypoint: a way out of a world. Lies flat on the floor; stepping on it emits `entered(step)`:
## +1 goes a level deeper, 0 leaves home.

signal entered(step: int)

var step := 1

func _on_body_entered(body: Node2D) -> void:
	if body is Player:
		entered.emit(step)

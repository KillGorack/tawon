class_name Waypoint
extends Interactable
## A way out of a world, flat on the floor. interact() emits `entered(step)`: +1 goes a level deeper, 0 leaves home.
## Walking across it does nothing.

signal entered(step: int)

var step := 1

func interact() -> void:
	entered.emit(step)

extends Node2D
## A waypoint: a way out of a world. Lies flat on the floor. Clicking it walks the player there
## (like a chest, see world.gd) and interact() emits `entered(step)`: +1 goes a level deeper,
## 0 leaves home. Walking across it does nothing.

signal entered(step: int)

@onready var sprite: Sprite2D = $Sprite2D

var step := 1

func can_interact() -> bool:
	return true

func can_open() -> bool:
	return true

func interact() -> void:
	entered.emit(step)

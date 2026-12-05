extends Node2D
## Small health bar drawn above a creature. Hidden until it has taken damage.

const SIZE := Vector2(48, 6)
const BACK := Color("1b100a")  # Near Black
const FILL := Color(0.85, 0.15, 0.1)

var _fraction := 1.0

func set_fraction(fraction: float) -> void:
	visible = fraction < 1.0
	_fraction = clampf(fraction, 0.0, 1.0)
	queue_redraw()

func _draw() -> void:
	var rect := Rect2(-SIZE / 2, SIZE)
	draw_rect(rect.grow(1), BACK)
	draw_rect(Rect2(rect.position, Vector2(SIZE.x * _fraction, SIZE.y)), FILL)

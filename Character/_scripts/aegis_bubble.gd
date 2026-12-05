extends Node2D
## Frost Aegis: an ice bubble around the robot while it blocks damage. Blinks in its last half
## second, then frees itself. The player is shielded as long as this node exists.

const COLOR := Color(0.6, 0.85, 1.0)
const RADIUS := 62.0
const CENTER := Vector2(0, -46)   # around the robot's body, not its feet
const BLINK_SECONDS := 0.5

var seconds := 2.0
var _left := 0.0

func _ready() -> void:
	_left = seconds
	z_index = 1

func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		queue_free()
		return
	visible = _left > BLINK_SECONDS or int(_left * 12.0) % 2 == 0
	queue_redraw()

func _draw() -> void:
	var pulse := 1.0 + 0.04 * sin(Time.get_ticks_msec() / 150.0)
	var r := RADIUS * pulse
	draw_circle(CENTER, r, Color(COLOR, 0.16))
	draw_arc(CENTER, r, 0.0, TAU, 64, Color(COLOR, 0.85), 3.0, true)
	draw_arc(CENTER, r * 0.82, PI * 1.15, PI * 1.55, 16, Color(Color.WHITE, 0.7), 4.0, true)  # glint

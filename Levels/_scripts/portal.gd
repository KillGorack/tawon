extends Area2D
## A waypoint: a way out of a world. Lies flat on the floor; stepping on it emits `entered(step)`:
## +1 goes a level deeper (white), -1 goes back up (blue), 0 leaves home (white).

signal entered(step: int)

# Frames of waypoint.png, in the order _dev/waypoint/render_waypoint.py renders them
const FRAME_BLUE := 1
const FRAME_WHITE := 6
const WHITE_GLOW := Color(1.0, 1.0, 1.0)
const BLUE_GLOW := Color(0.3, 0.5, 1.0)

var step := 1

func _ready() -> void:
	var up := step < 0
	$Sprite2D.frame = FRAME_BLUE if up else FRAME_WHITE
	$PointLight2D.color = BLUE_GLOW if up else WHITE_GLOW

func _on_body_entered(body: Node2D) -> void:
	if body is Player:
		entered.emit(step)

extends Node2D
## Riposte: a ring of lightning flat on the floor around the robot's feet while it lasts, crackling
## along its edge. Blinks in its last half second, then frees itself. The player is riposting as long as
## this node exists. Drawn under the robot (it is its first child).

const RADIUS := 52.0
const FLATTEN := 0.5      # a circle on the iso floor
const CRACKLES := 5       # arcs running round the ring at a time
const CRACKLE_TURN := 0.9 # of the ring each covers, in radians
const TURNS_PER_SECOND := 0.35
const BLINK_SECONDS := 0.5
const CORE := Color(0.95, 0.97, 1.0)
const GLOW := Color(0.55, 0.6, 1.0)  # as the Lightning bolts

var seconds := 4.0
var _left := 0.0

func _ready() -> void:
	_left = seconds
	var look := CanvasItemMaterial.new()
	look.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	look.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = look
	get_parent().move_child(self, 0)  # under the robot's sprite

func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		queue_free()
		return
	visible = _left > BLINK_SECONDS or int(_left * 12.0) % 2 == 0
	queue_redraw()

func _on_ring(angle: float, out := 0.0) -> Vector2:
	return Vector2(cos(angle), sin(angle) * FLATTEN) * (RADIUS + out)

func _draw() -> void:
	var pulse := 0.85 + 0.15 * sin(Time.get_ticks_msec() / 120.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, FLATTEN))  # the soft pool of light
	for i in 4:
		draw_circle(Vector2.ZERO, RADIUS * (1.15 - i * 0.2), Color(GLOW, 0.08 * pulse))
	draw_arc(Vector2.ZERO, RADIUS, 0.0, TAU, 64, Color(GLOW, 0.55 * pulse), 3.0, true)
	draw_set_transform(Vector2.ZERO)
	var turn := Time.get_ticks_msec() / 1000.0 * TURNS_PER_SECOND * TAU
	for i in CRACKLES:  # jagged arcs running round the edge, new zigzags every frame
		var start := turn + TAU * i / CRACKLES
		var points := PackedVector2Array()
		for k in 7:
			points.append(_on_ring(start + CRACKLE_TURN * k / 6.0, randf_range(-6.0, 6.0)))
		draw_polyline(points, Color(GLOW, 0.6), 4.0, true)
		draw_polyline(points, CORE, 1.5, true)

class_name LightningBolt
extends Node2D
## A jagged bolt from `from` onto the spot it stands on: from above the top of the screen with a flash
## on the ground (Lightning Strike), or between monsters (Arc Fork's arcs). Redrawn with a new zigzag a few times while it fades.
## Frees itself when done.

const HEIGHT := 520.0   # px above the target the bolt starts
const STEPS := 12       # zigzag points
const JITTER := 22.0    # px sideways each point can wander
const SECONDS := 0.3
const CORE := Color(0.95, 0.97, 1.0)
const GLOW := Color(0.55, 0.6, 1.0)  # the Lightning tab's violet-blue
const FLATTEN := 0.57  # iso floor: a circle on the ground is this much shorter than wide

var from := Vector2(0, -HEIGHT)  # where it starts, from this node
var ground_flash := true
var _fade := 1.0
var _points := PackedVector2Array()
var _since_zig := 0.0

func _ready() -> void:
	z_index = 10  # over everything standing
	var look := CanvasItemMaterial.new()
	look.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	look.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED  # night doesn't dim it
	material = look
	_zig()
	var tween := create_tween()
	tween.tween_property(self, "_fade", 0.0, SECONDS).set_ease(Tween.EASE_IN)
	tween.tween_callback(queue_free)

func _process(delta: float) -> void:
	_since_zig += delta
	if _since_zig > 0.06:
		_since_zig = 0.0
		_zig()
	queue_redraw()

func _zig() -> void:
	_points.clear()
	var across := from.orthogonal().normalized()
	var steps := maxi(3, roundi(STEPS * from.length() / HEIGHT))
	for i in steps + 1:
		var t := float(i) / steps
		var wander := 0.0 if i == 0 or i == steps else randf_range(-JITTER, JITTER)
		_points.append(from * (1.0 - t) + across * wander)

func _draw() -> void:
	var glow := Color(GLOW, 0.35 * _fade)
	if ground_flash:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, FLATTEN))
		draw_circle(Vector2.ZERO, 60.0 * (0.6 + 0.4 * _fade), Color(GLOW, 0.3 * _fade))
		draw_circle(Vector2.ZERO, 22.0, Color(CORE, 0.5 * _fade))
		draw_set_transform(Vector2.ZERO)
	else:  # a small spark where the arc lands
		draw_circle(Vector2.ZERO, 14.0 * (0.5 + 0.5 * _fade), Color(GLOW, 0.5 * _fade))
	draw_polyline(_points, glow, 14.0, true)
	draw_polyline(_points, Color(GLOW, 0.7 * _fade), 6.0, true)
	draw_polyline(_points, Color(CORE, _fade), 2.5, true)

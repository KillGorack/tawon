class_name Lightning
extends MeshInstance3D
## A jagged bolt from `from` to `to`: out of the sky (Lightning Strike) or between monsters (Arc Recursion, Riposte).
## It has side branches, and is redrawn with a new zigzag a few times while it fades, and lights what is around its end. Frees itself when done.

const STEP := 0.7     # metres between zigzag points
const JITTER := 0.3   # metres sideways each point can wander
const LAYERS := {0.5: Color(1.0, 0.55, 0.0, 0.6), 0.18: Color(1.0, 0.72, 0.08, 1.0), 0.06: Color(1.0, 1.0, 0.95, 1.0)}  # width -> colour: a wide glow, the bolt, a white core
const FORK_EVERY := 4     # zigzag points for each side branch
const FORK_LENGTH := 1.6  # metres
const SECONDS := 0.3
const ZIG_SECONDS := 0.06

var from := Vector3.ZERO
var to := Vector3.ZERO
var _fade := 1.0
var _zig_left := 0.0
var _look := StandardMaterial3D.new()
var _light := OmniLight3D.new()

func _ready() -> void:
	_look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_look.cull_mode = BaseMaterial3D.CULL_DISABLED
	_look.vertex_color_use_as_albedo = true
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	mesh = ImmediateMesh.new()
	_light.light_color = Bolt.COLORS[&"lightning"]
	_light.omni_range = 5.0
	_light.position = to + Vector3.UP * 0.6
	add_child(_light)
	Puff.burst.call_deferred(get_parent(), to, Puff.SPARKS, &"lightning")
	var tween := create_tween()
	tween.tween_property(self, "_fade", 0.0, SECONDS).set_ease(Tween.EASE_IN)
	tween.tween_callback(queue_free)

func _process(delta: float) -> void:
	_look.albedo_color = Color(1, 1, 1, _fade)
	_light.light_energy = 6.0 * _fade
	_zig_left -= delta
	if _zig_left <= 0.0:
		_zig_left = ZIG_SECONDS
		zig()

func zig() -> void:
	var view := get_viewport().get_camera_3d().global_basis.z
	var steps := maxi(3, roundi(from.distance_to(to) / STEP))
	var points := PackedVector3Array()
	for i in steps + 1:
		var wander := Vector3.ZERO
		if i > 0 and i < steps:
			wander = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * JITTER
		points.append(from.lerp(to, float(i) / steps) + wander)
	var forks: Array[PackedVector3Array] = []
	for i in range(2, steps - 1, FORK_EVERY):  # side branches, on and outward from the bolt
		var out := (to - from).normalized() * 0.6 + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized()
		var fork := PackedVector3Array([points[i]])
		for j in 3:
			fork.append(fork[-1] + out * FORK_LENGTH / 3 + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * JITTER * 0.5)
		forks.append(fork)
	var drawing: ImmediateMesh = mesh
	drawing.clear_surfaces()
	drawing.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _look)
	for width: float in LAYERS:
		_draw_line(drawing, points, width, LAYERS[width], view)
		for fork in forks:
			_draw_line(drawing, fork, width * 0.5, LAYERS[width], view)
	drawing.surface_end()

# Flat bands turned to the camera, solid in the middle and fading to their edges
func _draw_line(drawing: ImmediateMesh, points: PackedVector3Array, width: float, color: Color, view: Vector3) -> void:
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		for side: Vector3 in [(b - a).cross(view).normalized() * width / 2, (a - b).cross(view).normalized() * width / 2]:
			for corner: Vector3 in [a, a + side, b, b, a + side, b + side]:
				drawing.surface_set_color(color if corner == a or corner == b else Color(color, 0.0))
				drawing.surface_add_vertex(corner)

class_name Puff
extends GPUParticles3D
## Every attack's particles. Puff.burst(): one go, where something is hit. Puff.trail(): streams from what it is added to
## until end_trail(). Both free themselves.

const SHADER := preload("res://combat/puff.gdshader")
const SPARKS := {amount = 22, seconds = 0.45, size = 0.13, speed = Vector2(2.5, 7.0), spread = 90.0, gravity = -12.0, ragged = 0.0}
const SHARDS := {amount = 16, seconds = 0.5, size = 0.17, speed = Vector2(2.0, 5.0), spread = 90.0, gravity = -11.0, ragged = 0.0}
const STREAK := {amount = 26, seconds = 0.16, size = 0.16, speed = Vector2(0.0, 0.3), spread = 180.0, gravity = 0.0, ragged = 0.0}
const MIST := {amount = 44, seconds = 0.45, size = 0.5, speed = Vector2(0.1, 0.6), spread = 180.0, gravity = -0.6, ragged = 1.0}

# Its colours as it ages. Deep, not bright: the tone mapping turns bright ones white
const COLORS := {
	&"physical": [Color(1, 0.8, 0.45), Color(1, 0.45, 0.08), Color(0.6, 0.15, 0.02, 0)],
	&"fire": [Color(1, 0.5, 0.06), Color(0.95, 0.18, 0.01), Color(0.16, 0.05, 0.04, 0)],
	&"frost": [Color(0.9, 0.98, 1), Color(0.3, 0.65, 1), Color(0.15, 0.4, 0.9, 0)],
	&"lightning": [Color(1, 0.95, 0.6), Color(1, 0.62, 0.02), Color(0.7, 0.3, 0, 0)],
}

static var _looks := {}  # [kind, element, across, behind] -> its process material: made once

## `across`: metres from the middle it may start
static func burst(into: Node, at: Vector3, kind: Dictionary, element: StringName, across := 0.1) -> void:
	var puff := Puff.new(kind, element, across)
	puff.one_shot = true
	puff.explosiveness = 0.9
	puff.position = at
	puff.finished.connect(puff.queue_free)
	into.add_child(puff)
	puff.emitting = true

## `behind`: metres it moves in a frame (backward is +Z), filled evenly so a fast one leaves no gaps
static func trail(onto: Node3D, kind: Dictionary, element: StringName, across: float, behind: float) -> Puff:
	var puff := Puff.new(kind, element, across, behind)
	onto.add_child(puff)
	return puff

func _init(kind: Dictionary, element: StringName, across: float, behind := 0.0) -> void:
	amount = kind.amount
	lifetime = kind.seconds
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	fixed_fps = 0
	interpolate = false
	var key := [kind, element, across, behind]
	if not _looks.has(key):
		_looks[key] = _make_process(kind, element, across, behind)
	process_material = _looks[key]
	draw_pass_1 = _quad(kind.ragged)
	visibility_aabb = AABB(Vector3.ONE * -8.0, Vector3.ONE * 16.0)

## What it streams from is going: the last of it fades where it is
func end_trail() -> void:
	reparent(get_parent().get_parent())
	emitting = false
	get_tree().create_timer(lifetime, false).timeout.connect(queue_free)

static func _make_process(kind: Dictionary, element: StringName, across: float, behind: float) -> ParticleProcessMaterial:
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = across
	if behind > 0.0:
		process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		process.emission_box_extents = Vector3(across, across, behind / 2)
		process.emission_shape_offset = Vector3(0, 0, behind / 2)
	process.direction = Vector3.UP
	process.spread = kind.spread
	process.initial_velocity_min = kind.speed.x
	process.initial_velocity_max = kind.speed.y
	process.gravity = Vector3.UP * kind.gravity
	process.angle_max = 360.0
	process.scale_min = kind.size * 0.6
	process.scale_max = kind.size * 1.2
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 1))
	shrink.add_point(Vector2(1, 0.25))
	process.scale_curve = CurveTexture.new()
	process.scale_curve.curve = shrink
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray(COLORS[element])
	ramp.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	process.color_ramp = GradientTexture1D.new()
	process.color_ramp.gradient = ramp
	return process

static var _quads := {}  # ragged -> the mesh of one particle

static func _quad(ragged: float) -> QuadMesh:
	if not _quads.has(ragged):
		var look := ShaderMaterial.new()
		look.shader = SHADER
		look.set_shader_parameter("ragged", ragged)
		_quads[ragged] = QuadMesh.new()
		_quads[ragged].material = look
	return _quads[ragged]

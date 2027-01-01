class_name ShockDome
extends Node3D
## What a charged weapon's blast looks like above the floor (RingWave is the ring on it): see-through domes racing out from
## the robot one after another, torn and lumpy, round a white-hot core,
## with smoke and debris thrown out along the floor. Only for show. Frees itself when done.

const DOME := preload("res://combat/shock_dome.gdshader")
const CORE := preload("res://combat/shock_core.gdshader")
const LATE := [0.0, 0.16, 0.34]  # seconds each dome starts after the first
const REACH := [1.0, 0.72, 0.45]  # and how far it gets, of `radius`
const CORE_SIZE := 7.0  # metres across
const CORE_SECONDS := 0.7
const SMOKE := {amount = 90, seconds = 1.1, size = 1.1, speed = Vector2(3.0, 11.0), spread = 90.0, gravity = -1.0, ragged = 1.0}
const DEBRIS := {amount = 60, seconds = 1.0, size = 0.16, speed = Vector2(5.0, 15.0), spread = 80.0, gravity = -14.0, ragged = 0.0}

var element := &"lightning"
var radius := 14.0
var seconds := 0.9  # the first dome's, as its RingWave's

func _ready() -> void:
	var tween := create_tween().set_parallel()
	for i in LATE.size():
		var ball := SphereMesh.new()
		ball.radial_segments = 96
		ball.rings = 48
		var dome := _mesh(ball, DOME)
		dome.scale = Vector3.ONE * 0.01
		tween.tween_property(dome, "scale", Vector3.ONE * radius * REACH[i] * 2.0, seconds).set_delay(LATE[i]) \
			.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		_fade(tween, dome, seconds, LATE[i])
	var square := QuadMesh.new()
	square.size = Vector2.ONE * CORE_SIZE
	_fade(tween, _mesh(square, CORE), CORE_SECONDS, 0.0)
	for kind in [SMOKE, DEBRIS]:
		Puff.burst(self, Vector3.ZERO, kind, element, 0.6)
	tween.chain().tween_callback(queue_free)

func _mesh(mesh: Mesh, shader: Shader) -> MeshInstance3D:
	var look := ShaderMaterial.new()
	look.shader = shader
	look.set_shader_parameter("color", Bolt.COLORS[element])
	look.set_shader_parameter("seed", randf() * 50.0)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = look
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance

func _fade(tween: Tween, instance: MeshInstance3D, over: float, late: float) -> void:
	tween.tween_method(func(left: float): instance.material_override.set_shader_parameter("fade", left), 1.0, 0.0, over) \
		.set_delay(late).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)

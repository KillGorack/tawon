class_name FloorMark
extends MeshInstance3D
## What an attack leaves on the floor: a burn that glows and cools. Fades and frees itself.

const SHADER := preload("res://combat/floor_mark.gdshader")
const SECONDS := 3.5
const COOL_SECONDS := 1.2
const GLOWS := {&"fire": Color(1, 0.3, 0.03), &"lightning": Color(1, 0.72, 0.1)}

static func leave(into: Node, at: Vector3, radius: float, element: StringName) -> void:
	var mark := FloorMark.new()
	mark.mesh = PlaneMesh.new()
	mark.mesh.size = Vector2.ONE * radius * 2.0
	mark.cast_shadow = SHADOW_CASTING_SETTING_OFF
	mark.position = Vector3(at.x, 0.03, at.z)
	var look := ShaderMaterial.new()
	look.shader = SHADER
	look.set_shader_parameter("seed", randf() * 100.0)
	look.set_shader_parameter("size", radius)
	look.set_shader_parameter("glow", GLOWS[element])
	look.set_shader_parameter("heat", 1.0)
	look.set_shader_parameter("fade", 1.0)
	mark.material_override = look
	into.add_child(mark)
	var tween := mark.create_tween().set_parallel()
	tween.tween_property(look, "shader_parameter/heat", 0.0, COOL_SECONDS)
	tween.tween_property(look, "shader_parameter/fade", 0.0, SECONDS).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.chain().tween_callback(mark.queue_free)

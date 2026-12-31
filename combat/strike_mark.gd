class_name StrikeMark
extends MeshInstance3D
## Where lightning is about to land: static crackling round the spot, flaring up until it does. Frees itself then.

const SHADER := preload("res://combat/strike_mark.gdshader")
const ROOM := 1.25  # the drawn square reaches this far past `radius`, for the threads

static func warn(into: Node, at: Vector3, radius: float, seconds: float) -> StrikeMark:
	var mark := StrikeMark.new()
	mark.mesh = PlaneMesh.new()
	mark.mesh.size = Vector2.ONE * radius * ROOM * 2.0
	mark.cast_shadow = SHADOW_CASTING_SETTING_OFF
	mark.position = Vector3(at.x, 0.04, at.z)
	var look := ShaderMaterial.new()
	look.shader = SHADER
	look.set_shader_parameter("room", ROOM)
	look.set_shader_parameter("seed", randf() * 100.0)
	look.set_shader_parameter("filled", 0.0)
	mark.material_override = look
	into.add_child(mark)
	var tween := mark.create_tween()
	tween.tween_property(look, "shader_parameter/filled", 1.0, seconds)
	tween.tween_callback(mark.queue_free).set_delay(0.05)
	return mark

extends MeshInstance3D
## Ring on the floor where a click sends the player; shrinks and fades, then frees itself.

const COLOR := Color("cfbda8")  # Soft Sand
const RADIUS := 0.37
const SECONDS := 0.5

func _ready() -> void:
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.albedo_color = COLOR
	mesh = TorusMesh.new()
	mesh.outer_radius = RADIUS
	mesh.inner_radius = RADIUS - 0.05
	mesh.material = look
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	position.y = 0.03
	scale = Vector3(1.4, 0.2, 1.4)
	var tween := create_tween().set_parallel()
	tween.tween_property(self, "scale", Vector3(0.7, 0.2, 0.7), SECONDS)
	tween.tween_property(look, "albedo_color:a", 0.0, SECONDS)
	tween.chain().tween_callback(queue_free)

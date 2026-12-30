class_name FlameTail
extends MeshInstance3D
## The one flame streaming off anything that burns as it flies: a Fireball, a Napalm bolt, a tank's or scorpion's shell.

const SHADER := preload("res://combat/flame_tail.gdshader")
const HEAD := 0.12  # how far along it the thing's middle is (as in the shader)

static var _look: ShaderMaterial

## Add `onto` to the tree first. `back`: the way it streams, in the world; `size`: metres wide and long
static func add(onto: Node3D, back: Vector3, size: Vector2) -> void:
	if _look == null:
		_look = ShaderMaterial.new()
		_look.shader = SHADER
	var tail := FlameTail.new()
	tail.mesh = QuadMesh.new()
	tail.mesh.size = size
	tail.mesh.center_offset.y = size.y * (0.5 - HEAD)
	tail.mesh.material = _look
	tail.cast_shadow = SHADOW_CASTING_SETTING_OFF
	onto.add_child(tail)
	var side := back.cross(onto.get_viewport().get_camera_3d().global_basis.z).normalized()
	tail.global_basis = Basis(side, back, side.cross(back))  # flat to the camera

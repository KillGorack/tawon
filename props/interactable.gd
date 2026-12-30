class_name Interactable
extends Node3D
## Something the player clicks and walks up to (world.gd), which then calls interact(). Lights up under the mouse.
## A barrel or crate (Explosive) only lights up: a click attacks it.

const HOVER := Color(1.5, 1.5, 1.5)  # times its own colours

@export var middle := 0.3  # metres up: where a click must land near

var hovered := false:
	set(value):
		hovered = value
		for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
			if mesh.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:  # not a glow: its whole square would light up
				mesh.material_overlay = _light if value else null

static var _light := _make_light()

static func _make_light() -> StandardMaterial3D:
	var light := StandardMaterial3D.new()
	light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	light.blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	light.albedo_color = HOVER
	light.cull_mode = BaseMaterial3D.CULL_DISABLED  # some pieces are inside out
	return light

func _init() -> void:
	add_to_group(&"interactables")

func can_interact() -> bool:
	return true

## Whether interact() would do something: the cursor is a hand, or a "no" sign
func can_open() -> bool:
	return true

func interact() -> void:
	pass

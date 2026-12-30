class_name Body
extends Node3D
## Grunch's model. Its meshes are his body parts: each part of PARTS is one or more of them, and wears the colour of
## what is equipped there (Inventory's body slots); an empty slot shows his own.

const PARTS := {
	&"head": ["head", "head_dome"],
	&"core": ["core"],
	&"weapon_arm": ["weapon_upper_arm", "weapon_forearm"],
	&"claw_arm": ["claw_upper_arm", "claw_forearm"],
	&"left_leg": ["left_thigh", "left_shin", "left_foot"],
	&"right_leg": ["right_thigh", "right_shin", "right_foot"],
}
const PAINT := "paint"  # the material a part's colour goes on; the others stay bare metal
const SHATTERED := Color(0.3, 0.3, 0.3)  # a shattered part's

@onready var meshes := find_children("*", "MeshInstance3D")

func _ready() -> void:
	Inventory.changed.connect(_dress)
	_dress()

func _dress() -> void:
	for part: StringName in PARTS:
		var rolls := Inventory.rolls_at(Inventory.BODY, Inventory.BODY_PARTS.find(part))
		paint(_meshes_of(part), color_of(rolls))

## The colour a part with these rolls wears; transparent for its own
static func color_of(rolls: Dictionary) -> Color:
	return SHATTERED if Inventory.is_shattered(rolls) else Inventory.tint(rolls)

func _meshes_of(part: StringName) -> Array:
	return meshes.filter(func(mesh): return String(mesh.name) in PARTS[part])

## `color` on the painted metal of these meshes; transparent: their own
static func paint(on: Array, color: Color) -> void:
	for mesh: MeshInstance3D in on:
		for i in mesh.mesh.get_surface_count():
			var material: BaseMaterial3D = mesh.mesh.surface_get_material(i)
			if material.resource_name != PAINT:
				continue
			if color.a > 0.0:
				material = material.duplicate()
				material.albedo_color = Color(color, 1.0)
			mesh.set_surface_override_material(i, material)

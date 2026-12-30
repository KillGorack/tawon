class_name PartData
extends ItemData
## A body part for the robot: a file in res://items/data/ like any item (dropped, picked up, kept in the
## belly or the chest), one per belly slot. Equipped in its body slot, that part
## of the robot's model wears its colour (body.gd).
## A cogpiece or sprocket (the robot's jewellery) is worn the same way but has no model: only its stats
## count. See JEWELLERY.

@export_enum("head", "core", "weapon_arm", "claw_arm", "left_leg", "right_leg", "cogpiece", "sprocket") var part := "head"
@export var inherents: Array[AffixData] = []  # a Bespoke part's own extra stat: one of these, at random,
                                              # rolled from inherent_min to inherent_max
@export var inherent_min := 0.0  # (no depth growth)
@export var inherent_max := 0.0

const SOCKETS := {"head": 4, "core": 4, "weapon_arm": 4, "claw_arm": 4, "left_leg": 4, "right_leg": 4}  # gem sockets per part
const JEWELLERY := ["cogpiece", "sprocket"]  # parts with no model, not dropped as random body parts
const TINT_SHADER := preload("res://items/shaders/part_tint.gdshader")
# Each grade's colour (Inventory.GRADES): its name, card border, and (Bespoke, Procured) halo
const GRADE_COLORS: Array[Color] = [Color("6e7b8b"), Color("8c5a3c"), Color("d6dbdf"), Color("ffa000")]

func _init() -> void:
	stack_size = 1

func keeps_rolls() -> bool:
	return true

# A material that tints a part's icon with `color`, with
# `glow` a halo of that colour around it (Inventory.glow), with `grey` grey and faded (shattered); null for none
static func tint_material(color: Color, glow := Color(0, 0, 0, 0), grey := false) -> ShaderMaterial:
	if color.a <= 0.0 and glow.a <= 0.0 and not grey:
		return null
	var material := ShaderMaterial.new()
	material.shader = TINT_SHADER
	material.set_shader_parameter("grey", grey)
	material.set_shader_parameter("tint_color", color)
	material.set_shader_parameter("strength", 1.0 if color.a > 0.0 else 0.0)
	if glow.a > 0.0:
		material.set_shader_parameter("glow_color", glow)
	return material

class_name MonsterSkin
extends Resource
## A recolour any monster can wear (Gold, Steel...): one file per skin in res://monsters/skins/.
## The skin shader maps the model's dark-to-light onto `ramp`, so one model makes every skin.

const SHADER := preload("res://monsters/skin.gdshader")

@export var display_name := ""
@export var ramp: GradientTexture1D  # the model's darkest to lightest becomes this
@export var extra_loot: LootTable    # rolled once more when it dies; empty = none

# `own`: the material it goes over; `brightest`: the lightest its texture gets (Monster.brightest)
func make_material(own: BaseMaterial3D, brightest: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("ramp", ramp)
	material.set_shader_parameter("brightest", brightest)
	material.set_shader_parameter("albedo_texture", own.albedo_texture)
	material.set_shader_parameter("albedo_color", own.albedo_color)
	return material

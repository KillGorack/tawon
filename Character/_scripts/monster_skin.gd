class_name MonsterSkin
extends Resource
## A recolour any monster can wear (Gold, Steel...): one file per skin in res://Character/skins/.
## The skin shader maps the sheet's dark-to-light onto `ramp`, so one sheet makes every skin.

const SHADER := preload("res://Character/shaders/skin.gdshader")

@export var display_name := ""
@export var ramp: GradientTexture1D  # the sheet's darkest to lightest becomes this
@export var extra_loot: LootTable    # rolled once more when it dies; empty = none

func make_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("ramp", ramp)
	return material

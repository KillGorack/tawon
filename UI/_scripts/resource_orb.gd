extends Control
## Glass orb over a liquid shader. set_value(0..1) animates the liquid level;
## set_value_now() sets it straight away (for values that change every frame).

@export var deep_color := Color(0.02, 0.06, 0.22)
@export var glow_color := Color(0.25, 0.65, 1.0)

@onready var liquid: ColorRect = $Liquid

func _ready() -> void:
	liquid.material.set_shader_parameter("deep_color", deep_color)
	liquid.material.set_shader_parameter("glow_color", glow_color)

func set_value(value: float) -> void:
	create_tween().tween_property(liquid.material, "shader_parameter/fill", clampf(value, 0.0, 1.0), 0.4)

func set_value_now(value: float) -> void:
	liquid.material.set_shader_parameter("fill", clampf(value, 0.0, 1.0))

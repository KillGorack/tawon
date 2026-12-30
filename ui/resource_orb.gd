extends Control
## Glass orb over a liquid shader. set_value(amount, max) animates the liquid level;
## set_value_now() sets it straight away (for values that change every frame).
## Hovering it shows the amount ("45 / 100") in the middle.

@export var deep_color := Color(0.02, 0.06, 0.22)
@export var glow_color := Color(0.25, 0.65, 1.0)

@onready var liquid: ColorRect = $Liquid

var _amount: Label

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_PASS  # to know when it is hovered
	_amount = Label.new()
	_amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_amount.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_amount.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_amount.add_theme_constant_override("outline_size", 6)
	_amount.add_theme_color_override("font_outline_color", Color("1b100a"))
	_amount.hide()
	add_child(_amount)
	mouse_entered.connect(_amount.show)
	mouse_exited.connect(_amount.hide)
	liquid.material.set_shader_parameter("deep_color", deep_color)
	liquid.material.set_shader_parameter("glow_color", glow_color)
	liquid.material.set_shader_parameter("seed", randf() * 100.0)  # each orb swirls its own way

func set_value(amount: float, max_amount: float) -> void:
	_show_amount(amount, max_amount)
	create_tween().tween_property(liquid.material, "shader_parameter/fill", clampf(amount / max_amount, 0.0, 1.0), 0.4)

func set_value_now(amount: float, max_amount: float) -> void:
	_show_amount(amount, max_amount)
	liquid.material.set_shader_parameter("fill", clampf(amount / max_amount, 0.0, 1.0))

func _show_amount(amount: float, max_amount: float) -> void:
	_amount.text = "%d / %d" % [floori(amount), roundi(max_amount)]

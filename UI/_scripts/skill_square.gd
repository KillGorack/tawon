class_name SkillSquare
extends Button
## A square on the bottom bar for an attack or ability: its icon (its name while it has none), its key
## top-left, and a dark sweep that unwinds clockwise while it cools down.

const SIZE := Vector2(72, 72)  # as the belt slots (ui.gd SLOT_SIZE)
const SWEEP_COLOR := Color(0, 0, 0, 0.6)

var _icon := TextureRect.new()
var _placeholder := Label.new()
var _key := Label.new()
var _sweep := Control.new()  # over the icon
var _left := 0.0  # share of the cooldown still to go: 1 = just cast, 0 = ready

func _init() -> void:
	custom_minimum_size = SIZE
	theme_type_variation = &"BarSquare"
	focus_mode = Control.FOCUS_NONE
	clip_contents = true
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 1)  # inside the border
	add_child(_icon)
	_placeholder.theme_type_variation = &"SlotLabel"
	_placeholder.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_placeholder.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_placeholder.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_placeholder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 4)
	add_child(_placeholder)
	_sweep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sweep.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sweep.draw.connect(_draw_sweep)
	add_child(_sweep)
	_key.theme_type_variation = &"SlotLabel"
	_key.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 4)
	add_child(_key)

func show_skill(display_name: String, texture: Texture2D, key := "") -> void:
	_icon.texture = texture
	_placeholder.text = "" if texture else display_name
	_key.text = key
	tooltip_text = display_name if key == "" else "%s (%s)" % [display_name, key]

# left: the share of the cooldown still to go (0 = ready)
func set_cooldown(left: float) -> void:
	left = clampf(left, 0.0, 1.0)
	if left != _left:
		_left = left
		_sweep.queue_redraw()

func _draw_sweep() -> void:
	if _left <= 0.0:
		return
	var center := size / 2.0
	var radius := size.length()  # past the corners; clip_contents trims it to the square
	var points := PackedVector2Array([center])
	var steps := ceili(_left * 32.0)
	for i in steps + 1:  # from 12 o'clock, clockwise, over what is left
		var angle := -PI / 2.0 + TAU * (1.0 - _left) + TAU * _left * i / steps
		points.append(center + Vector2.from_angle(angle) * radius)
	_sweep.draw_colored_polygon(points, SWEEP_COLOR)

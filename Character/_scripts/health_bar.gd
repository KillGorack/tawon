extends Node2D
## Small health bar drawn above a creature, with its name just above. Hidden until it has taken damage.

const SIZE := Vector2(48, 6)
const BACK := Color("1b100a")  # Near Black
const FILL := Color(0.85, 0.15, 0.1)
const NAME_SIZE := 16
const NAME_OUTLINE := 4
const NAME_GAP := 4  # between the bar's top and the name's baseline
const GLOW_SPEED := 4.0  # how fast a glowing name pulses

var title := ""
var title_color := Color.WHITE
var title_glows := false  # pulses (a boss)
var _fraction := 1.0

func set_fraction(fraction: float) -> void:
	visible = fraction < 1.0
	_fraction = clampf(fraction, 0.0, 1.0)
	queue_redraw()

func _process(_delta: float) -> void:
	if title_glows and visible:
		queue_redraw()

func _draw() -> void:
	var rect := Rect2(-SIZE / 2, SIZE)
	draw_rect(rect.grow(1), BACK)
	draw_rect(Rect2(rect.position, Vector2(SIZE.x * _fraction, SIZE.y)), FILL)
	if title:
		var font := ThemeDB.fallback_font
		var width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE).x
		var at := Vector2(-width / 2, rect.grow(1).position.y - NAME_GAP)
		draw_string_outline(font, at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE, NAME_OUTLINE, BACK)
		var color := title_color
		if title_glows:
			color = color.lerp(Color.WHITE, 0.25 + 0.25 * sin(Time.get_ticks_msec() / 1000.0 * GLOW_SPEED))
		draw_string(font, at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE, color)

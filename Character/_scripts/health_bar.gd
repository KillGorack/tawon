extends Node2D
## Small health bar drawn above a creature, with its name just above (and any immunities, smaller, between
## the two). Hidden until it has taken damage
## or the mouse is over it (set_hovered); always hidden once it is dead.

const SIZE := Vector2(48, 6)
const BACK := Color("1b100a")  # Near Black
const FILL := Color(0.85, 0.15, 0.1)
const NAME_SIZE := 16
const NAME_OUTLINE := 4
const NAME_GAP := 4  # between the bar's top and the name's baseline
const GLOW_SPEED := 4.0  # how fast a glowing name pulses
const TAG_SIZE := 13  # the lines under the name (immunities)

var title := ""
var title_color := Color.WHITE
var title_glows := false  # pulses (a boss)
var debug_line := ""  # TEMPORARY (balancing): a monster's numbers, over its name
var tags: Array = []  # [text, colour] lines between the name and the bar, smaller
var _fraction := 1.0
var _hovered := false

func set_fraction(fraction: float) -> void:
	_fraction = clampf(fraction, 0.0, 1.0)
	_update_visible()
	queue_redraw()

func set_hovered(hovered: bool) -> void:
	_hovered = hovered
	_update_visible()

func _update_visible() -> void:
	visible = _fraction > 0.0 and (_fraction < 1.0 or _hovered)

func _process(_delta: float) -> void:
	if title_glows and visible:
		queue_redraw()

func _draw() -> void:
	var rect := Rect2(-SIZE / 2, SIZE)
	draw_rect(rect.grow(1), BACK)
	draw_rect(Rect2(rect.position, Vector2(SIZE.x * _fraction, SIZE.y)), FILL)
	var font := ThemeDB.fallback_font
	var baseline := rect.grow(1).position.y - NAME_GAP
	for i in range(tags.size() - 1, -1, -1):  # bottom up, the first just under the name
		var tag_width := font.get_string_size(tags[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, TAG_SIZE).x
		var tag_at := Vector2(-tag_width / 2, baseline)
		draw_string_outline(font, tag_at, tags[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, TAG_SIZE, NAME_OUTLINE, BACK)
		draw_string(font, tag_at, tags[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, TAG_SIZE, tags[i][1])
		baseline -= TAG_SIZE + 2
	if title:
		var width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE).x
		var at := Vector2(-width / 2, baseline)
		draw_string_outline(font, at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE, NAME_OUTLINE, BACK)
		var color := title_color
		if title_glows:
			color = color.lerp(Color.WHITE, 0.25 + 0.25 * sin(Time.get_ticks_msec() / 1000.0 * GLOW_SPEED))
		draw_string(font, at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE, color)
		baseline -= NAME_SIZE + 2
	if debug_line:
		var debug_width := font.get_string_size(debug_line, HORIZONTAL_ALIGNMENT_LEFT, -1, TAG_SIZE).x
		var debug_at := Vector2(-debug_width / 2, baseline)
		draw_string_outline(font, debug_at, debug_line, HORIZONTAL_ALIGNMENT_LEFT, -1, TAG_SIZE, NAME_OUTLINE, BACK)
		draw_string(font, debug_at, debug_line, HORIZONTAL_ALIGNMENT_LEFT, -1, TAG_SIZE, Color.WHITE)

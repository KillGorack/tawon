extends Node2D
## Short text (e.g. "+10 XP") that rises and fades over a spot in the world, then frees itself.
## With `rises` off it just stays (a hover hint) until freed.

const RISE := 50.0
const SECONDS := 1.0
const FONT_SIZE := 22
const OUTLINE := 5

var text := ""
var color := Color("e8c872")
var rises := true

func _ready() -> void:
	z_index = 2  # over creatures and their health bars
	if not rises:
		return
	var tween := create_tween().set_parallel()
	tween.tween_property(self, "position:y", position.y - RISE, SECONDS).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(self, "modulate:a", 0.0, SECONDS).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(queue_free)

func _draw() -> void:
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	var at := Vector2(-width / 2, 0)
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, OUTLINE, Color("1b100a"))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, color)

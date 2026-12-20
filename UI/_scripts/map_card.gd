class_name MapCard
extends Control
## A Depth Map drawn as a trading card (its hover popup and the Map Table): the capture of its theme and
## generator in the art window, under the card's base (bezel and stone panel, recoloured in the game's
## browns: theme_metal.gdshader) and its frame (rendered neutral grey), tinted by its theme (WorldTheme.card_tint).
## Text: the generator in the top bar, the theme's name in the bar under the art, the modifiers in the
## panel and the depth in the box at the bottom right. Zones are px on the 360 x 504 card.

const SIZE := Vector2(360, 504)
const BASE := preload("res://Graphics/ui/cards/map_card_base.png")
const FRAME := preload("res://Graphics/ui/cards/map_card_frame.png")
const ART_DIR := "res://Graphics/ui/cards/art/"  # <theme file>_<generator key>.png (world.gd LAYOUT_KEYS)
const ART := Rect2(20, 40, 320, 245)  # behind the frame's art window (29-330 x 53-275), a little bigger
const TITLE := Rect2(99, 23, 162, 24)
const NAME := Rect2(38, 281, 285, 27)
const TEXT := Rect2(33, 328, 294, 106)
const LEVEL := Rect2(270, 438, 61, 36)
const WORLD := preload("res://Levels/_scripts/world.gd")
const BASE_COLOURS := preload("res://UI/shaders/theme_metal.gdshader")
const THEME := preload("res://UI/theme/norkelp.tres")
const LINE_SPACING := 3  # a Label's default gap between lines  # the base's greys in the game's browns

static func make(rolls: Dictionary) -> MapCard:
	var card := MapCard.new()
	card.custom_minimum_size = SIZE
	card.size = SIZE
	var theme_res := Inventory.map_theme(rolls)
	var layout: int = rolls.get("layout", 0)
	var art := TextureRect.new()
	var art_path := ART_DIR + "%s_%s.png" % [theme_res.resource_path.get_file().get_basename() if theme_res else "ruins",
		WORLD.LAYOUT_KEYS[layout]]
	art.texture = load(art_path) if ResourceLoader.exists(art_path) else null
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	card._place(art, ART)
	for layer in [BASE, FRAME]:
		var image := TextureRect.new()
		image.texture = layer
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		if layer == FRAME:
			image.self_modulate = theme_res.card_tint if theme_res else Color(0.69, 0.44, 0.125)
		else:
			image.material = ShaderMaterial.new()
			image.material.shader = BASE_COLOURS
		card._place(image, Rect2(Vector2.ZERO, SIZE))
	card._text(WORLD.LAYOUT_NAMES[layout], TITLE, 15)
	card._text(theme_res.display_name if theme_res else "Depth Map", NAME, 18)
	card._text(str(rolls.get("depth", 1)), LEVEL, 22)
	var lines := PackedStringArray()
	for mod: MapMod in Inventory.map_mods(rolls):
		lines.append("%s: %s" % [mod.display_name, mod.about])
	var text := "\n".join(lines) if not lines.is_empty() else "No modifiers"
	var body := card._text(text, TEXT, _fitting_size(text))
	body.add_theme_color_override("font_color", Color(0.12, 0.08, 0.05))  # dark ink on the stone
	body.add_theme_constant_override("outline_size", 0)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	return card

# The largest text size, 14 down to 10, at which `text` wraps inside the stone panel (up to 5 modifiers)
static func _fitting_size(text: String) -> int:
	var font: Font = THEME.default_font
	for font_size in range(14, 9, -1):
		var lines := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, TEXT.size.x, font_size, -1,
			TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND).y / font.get_height(font_size)
		if lines * (font.get_height(font_size) + LINE_SPACING) <= TEXT.size.y:
			return font_size
	return 10

func _place(node: Control, rect: Rect2) -> void:
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.position = rect.position
	node.size = rect.size
	add_child(node)

func _text(text: String, rect: Rect2, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.add_theme_font_size_override("font_size", font_size)
	_place(label, rect)
	return label

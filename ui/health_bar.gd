class_name HealthBar
extends Node2D
## Small health bar over its 3D parent, with its name just above (and any immunities, smaller, between the two).
## Hidden until it has taken damage or the mouse is over it (hovered). In a crowd, a name that would cover another's is
## left out: the one under the mouse always shows, then the higher rank.

const SIZE := Vector2(48, 6)
const BACK := Color("1b100a")  # Near Black
const FILL := Color(0.85, 0.15, 0.1)
const NAME_SIZE := 16
const OUTLINE := 4
const GAP := 4  # between the bar's top and the line over it
const TAG_SIZE := 13  # the lines under the name (immunities)
const NAME_FADE := 0.15  # seconds a name takes to come or go
const GLOW_SPEED := 4.0  # how fast a glowing name pulses

@export var height := 1.3  # metres over the parent's feet

var title := ""
var title_color := Color.WHITE
var title_glows := false  # pulses (a boss)
var tags: Array = []  # [text, colour] lines between the name and the bar
var rank := 0.0  # whose name goes first in a crowd
var hovered := false
var fraction := 1.0:
	set(value):
		fraction = clampf(value, 0.0, 1.0)
		queue_redraw()

var _named := false  # there is room for its name
var _name_shown := 0.0  # 0 to 1, as it fades
var _name_size := Vector2.ZERO  # with the lines under it: measured once
static var _arranged := -1  # the frame the names were last given room in

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # it is put in place every frame
	add_to_group(&"health_bars")

func _process(delta: float) -> void:
	if _arranged != Engine.get_process_frames():
		_arranged = Engine.get_process_frames()
		_arrange(get_tree().get_nodes_in_group(&"health_bars"))
	if not visible:
		return
	var before := _name_shown
	_name_shown = move_toward(_name_shown, float(_named), delta / NAME_FADE)
	if title_glows or _name_shown != before:
		queue_redraw()

# Puts every bar over its parent, then gives the names room, the most wanted first
static func _arrange(bars: Array) -> void:
	for bar: HealthBar in bars:
		bar._follow()
	bars = bars.filter(func(bar): return bar.visible)
	bars.sort_custom(func(a, b): return a._before(b))
	var taken: Array[Rect2] = []
	for bar: HealthBar in bars:
		var room := bar._name_room()
		bar._named = taken.all(func(other): return not other.intersects(room))
		bar.z_index = int(bar._named) + int(bar.hovered)  # names over the other bars
		if bar._named:
			taken.append(room)

func _follow() -> void:
	var was := visible
	visible = fraction > 0.0 and (fraction < 1.0 or hovered)
	if not visible:
		return
	if not was:
		_name_shown = 0.0
	position = get_viewport().get_camera_3d().unproject_position((get_parent() as Node3D).get_global_transform_interpolated().origin + Vector3.UP * height)

func _before(other: HealthBar) -> bool:
	if hovered != other.hovered:
		return hovered
	if rank != other.rank:
		return rank > other.rank
	return get_instance_id() < other.get_instance_id()  # always the same way round, so names don't flicker

# What its name and the lines under it cover on the screen
func _name_room() -> Rect2:
	if _name_size == Vector2.ZERO:
		var font := ThemeDB.fallback_font
		_name_size.x = font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE).x
		for tag in tags:
			_name_size.x = maxf(_name_size.x, font.get_string_size(tag[0], HORIZONTAL_ALIGNMENT_LEFT, -1, TAG_SIZE).x)
		_name_size.y = NAME_SIZE + GAP + tags.size() * (TAG_SIZE + GAP) + SIZE.y
	return Rect2(position + Vector2(-_name_size.x / 2, SIZE.y / 2 - _name_size.y), _name_size)

func _draw() -> void:
	var rect := Rect2(-SIZE / 2, SIZE)
	draw_rect(rect.grow(1), BACK)
	draw_rect(Rect2(rect.position, Vector2(SIZE.x * fraction, SIZE.y)), FILL)
	if _name_shown == 0.0:
		return
	var baseline := rect.grow(1).position.y - GAP
	for tag in tags:
		_line(tag[0], tag[1], TAG_SIZE, baseline)
		baseline -= TAG_SIZE + GAP
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * GLOW_SPEED)
	_line(title, title_color.lerp(Color.WHITE, 0.5 * pulse) if title_glows else title_color, NAME_SIZE, baseline)

func _line(text: String, color: Color, font_size: int, baseline: float) -> void:
	var font := ThemeDB.fallback_font
	var at := Vector2(-font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x / 2, baseline)
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, OUTLINE, Color(BACK, _name_shown))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(color, _name_shown))

extends Node2D
## Fireball: a molten rock that falls from above the top of the screen onto its `target` (following it while it
## falls), its shadow growing under it, and calls `landed` there, then flashes on the ground as Lightning Strike
## does, in fire's colours. Frees itself once the flash is gone.

const FALL_SECONDS := 0.32
const FROM := Vector2(-160, -620)  # where it falls from, from the spot: up and a little to the left
const FLATTEN := 0.57  # iso floor: a circle on the ground is this much shorter than wide
const ROCK := Color(0.25, 0.1, 0.06)
const GLOW := Color(1.0, 0.45, 0.1)
const HOT := Color(1.0, 0.85, 0.45)
const FLASH_SECONDS := 0.4

var target: Node2D  # followed while it falls; may be freed meanwhile (it then lands where it was)
var landed: Callable  # (at: Vector2, struck: Node2D) -> void; struck is null if the target died while it fell
var _fall := 0.0  # 0 at the top, 1 down
var _flash := 0.0  # after landing: 1, fading to 0

func _ready() -> void:
	z_index = 10  # over everything standing
	var tween := create_tween()
	tween.tween_property(self, "_fall", 1.0, FALL_SECONDS).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(func():
		landed.call(position, target if is_instance_valid(target) else null)
		target = null  # the flash stays where it landed
		var look := CanvasItemMaterial.new()
		look.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		look.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED  # night doesn't dim it
		material = look
		_flash = 1.0)
	tween.tween_property(self, "_flash", 0.0, FLASH_SECONDS).set_ease(Tween.EASE_IN)
	tween.tween_callback(queue_free)

func _process(_delta: float) -> void:
	if is_instance_valid(target):
		position = target.position
	queue_redraw()

func _draw() -> void:
	if _flash > 0.0:  # landed: the flash on the ground, as Lightning Strike's
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, FLATTEN))
		var reach := 80.0 * (0.6 + 0.4 * _flash)
		for i in 5:  # soft-edged: rings of light, fainter outward
			draw_circle(Vector2.ZERO, reach * (1.0 - i * 0.17), Color(GLOW, 0.18 * _flash))
		draw_circle(Vector2.ZERO, 20.0, Color(HOT, 0.8 * _flash))
		return
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, FLATTEN))  # its shadow, darker as it comes down
	draw_circle(Vector2.ZERO, 14.0 + 26.0 * _fall, Color(0, 0, 0, 0.4 * _fall))
	draw_set_transform(Vector2.ZERO)
	var at := FROM * (1.0 - _fall)
	var back := FROM.normalized()
	for i in 5:  # the fiery tail, widest and faintest first
		draw_line(at, at + back * (170.0 - i * 30.0), Color(GLOW.lerp(HOT, i / 5.0), 0.12 + i * 0.14), 40.0 - i * 7.0, true)
	draw_circle(at, 30.0, Color(GLOW, 0.25))  # its heat haze
	draw_circle(at, 22.0, Color(GLOW, 0.7))
	draw_circle(at, 17.0, ROCK)
	draw_circle(at + Vector2(-5, -4), 6.0, Color(0.45, 0.15, 0.06))  # a lump on the rock
	draw_arc(at, 17.0, PI * 0.55, PI * 1.65, 16, HOT, 4.0, true)  # glowing on its leading side

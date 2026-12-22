extends Sprite2D
## Warmth: a pillar of fire rising from a ring at the robot's feet while it lasts (SHEET, looped), glowing over
## the robot. The robot heals while this node exists (Game). Blinks in its last half second, then frees itself.

const SHEET := preload("res://Graphics/spritesheets/effects/inferno_aura.png")  # 4 x 4 frames of 128 px
const FRAMES := 14
const FPS := 15.0
const FEET := Vector2(0, -18)  # the ring's middle sits on the robot's feet (the sheet has it 2 px below the frame's middle; the robot's feet are drawn above its origin)

const BLINK_SECONDS := 0.5

var seconds := 4.0
var _left := 0.0
var _time := 0.0

func _ready() -> void:
	_left = seconds
	texture = SHEET
	hframes = 4
	vframes = 4
	offset = FEET
	var look := CanvasItemMaterial.new()
	look.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	look.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = look

func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		queue_free()
		return
	_time += delta
	frame = int(_time * FPS) % FRAMES
	visible = _left > BLINK_SECONDS or int(_left * 12.0) % 2 == 0

extends Node2D
## Frost Aegis: an ice bubble around the robot while it lowers damage taken. Blinks in its last half
## second, then frees itself. The player is shielded as long as this node exists.

const GLASS := preload("res://Graphics/sprites/bubbles_256.png")  # the resource orbs' glass (its middle frame)
const SHADER := preload("res://Character/shaders/aegis_bubble.gdshader")
const RADIUS := 62.0
const CENTER := Vector2(0, -46)   # around the robot's body, not its feet
const BLINK_SECONDS := 0.5

var seconds := 2.0
var _left := 0.0
var _sphere := Sprite2D.new()
var _look := ShaderMaterial.new()

func _ready() -> void:
	_left = seconds
	z_index = 1
	var frame := AtlasTexture.new()
	frame.atlas = GLASS
	frame.region = Rect2(256, 0, 256, 256)
	_sphere.texture = frame
	_sphere.position = CENTER
	_look.shader = SHADER
	_sphere.material = _look
	add_child(_sphere)

func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		queue_free()
		return
	visible = _left > BLINK_SECONDS or int(_left * 12.0) % 2 == 0
	var breath := sin(Time.get_ticks_msec() / 150.0)
	_sphere.scale = Vector2.ONE * RADIUS * 2.0 / 240.0 * (1.0 + 0.03 * breath)  # the glass fills ~240 of 256 px
	_look.set_shader_parameter("glow", 0.8 + 0.2 * breath)

extends Node3D
## A buff's mark on the floor at the robot's feet while it lasts, in its element's colour: a faint gear turning slowly,
## and its light. Blinks in its last half second, then frees itself. The buff lasts as long as this node exists (Player).

const GEAR := preload("res://graphics/effects/aura_gear.png")  # white, seen from straight above
const SIZE := 2.4  # metres across
const GEAR_TURNS := 0.04  # turns per second
const GEAR_ALPHA := 0.6
const BLINK_SECONDS := 0.5

var color := Color.WHITE
var seconds := 1.0
var _gear := MeshInstance3D.new()

func _ready() -> void:
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.albedo_texture = GEAR
	look.albedo_color = Color(color * 1.5, GEAR_ALPHA)
	_gear.mesh = PlaneMesh.new()
	_gear.mesh.size = Vector2.ONE * SIZE
	_gear.mesh.material = look
	_gear.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gear.position.y = 0.04
	add_child(_gear)
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 2.0
	light.omni_range = 3.0
	light.position.y = 0.5
	add_child(light)

func _process(delta: float) -> void:
	seconds -= delta
	if seconds <= 0.0:
		queue_free()
		return
	_gear.rotate_y(GEAR_TURNS * TAU * delta)
	visible = seconds > BLINK_SECONDS or int(seconds * 12.0) % 2 == 0

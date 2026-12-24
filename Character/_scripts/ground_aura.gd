extends Node2D
## A buff's mark on the floor at the robot's feet while it lasts, in its element's colour: a faint gear (GEAR,
## seen from above) turning slowly flat on the floor, with smoke drifting over it (SMOKE: puffs started evenly
## apart, each fading in and out, so one comes as another goes). Drawn under the robot.
## Blinks in its last half second, then frees itself. The buff lasts as long as this node exists (Character).

const SIZE := 0.5  # everything below is in these units: half size
const MIDDLE := Vector2(0, -32)  # the robot's feet (drawn above its origin)
const FLOOR := Vector2(1.0, 0.5)  # a circle squashed onto the iso floor
const BLINK_SECONDS := 0.5

const GEAR := preload("res://Graphics/spritesheets/effects/aura_gear.png")  # white, seen from straight above
const GEAR_TURNS := 0.04  # turns per second
const GEAR_ALPHA := 0.5   # faint

const SMOKE := preload("res://Graphics/spritesheets/effects/smoke.png")  # 8 x 8 frames of 128 px (Unity's WispySmoke02, CC0)
const SMOKE_SHADER := preload("res://Character/shaders/smoke_puff.gdshader")  # plays and fades each puff, glows in `color`
const SMOKE_PUFFS := 4      # alive at a time, started evenly apart, so one fades in as another fades out
const SMOKE_SECONDS := 2.5  # each puff's life (its whole sheet)
const SMOKE_SIZE := 3.0     # each puff's size (its 128 px frame)

var color := Color.WHITE  # the element's
var seconds := 4.0
var _left := 0.0
var _gear := Sprite2D.new()

func _ready() -> void:
	_left = seconds
	scale = Vector2(SIZE, SIZE)
	get_parent().move_child(self, 0)  # under the robot's sprite
	_add_gear()
	_add_smoke()

# The gear, turned inside a holder squashed onto the floor
func _add_gear() -> void:
	var on_floor := Node2D.new()
	on_floor.position = MIDDLE
	on_floor.scale = FLOOR
	_gear.texture = GEAR
	_gear.modulate = Color(color, GEAR_ALPHA)
	on_floor.add_child(_gear)
	add_child(on_floor)

# Puffs of smoke flat on the floor at the middle, each turned at random
func _add_smoke() -> void:
	var smoke := GPUParticles2D.new()
	smoke.texture = SMOKE
	smoke.amount = SMOKE_PUFFS
	smoke.lifetime = SMOKE_SECONDS
	smoke.preprocess = SMOKE_SECONDS  # already going when it appears
	smoke.local_coords = true  # follows the robot
	smoke.position = MIDDLE
	smoke.scale = FLOOR
	var look := ShaderMaterial.new()
	look.shader = SMOKE_SHADER
	look.set_shader_parameter("color", color)
	smoke.material = look
	var motion := ParticleProcessMaterial.new()
	motion.particle_flag_disable_z = true
	motion.gravity = Vector3.ZERO
	motion.angle_min = -180.0
	motion.angle_max = 180.0
	motion.angular_velocity_min = -20.0
	motion.angular_velocity_max = 20.0
	motion.scale_min = SMOKE_SIZE
	motion.scale_max = SMOKE_SIZE
	motion.anim_speed_min = 1.0
	motion.anim_speed_max = 1.0
	smoke.process_material = motion
	add_child(smoke)

func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		queue_free()
		return
	_gear.rotation += GEAR_TURNS * TAU * delta
	visible = _left > BLINK_SECONDS or int(_left * 12.0) % 2 == 0

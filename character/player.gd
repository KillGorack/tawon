class_name Player
extends Walker
## Grunch, played. Keys, or follows the path set by a mouse click (world.gd); he runs and dashes on while he shoots,
## facing his aim. The game decides what he attacks and casts with; here is how it looks and moves.

signal dash_ended

const RUN_CLIP_SPEED := 3.16  # m/s the run clip's feet cover at normal speed (STRIDE and STANCE in Grunch's animate.py)
const IDLE_PACE := 0.25       # the clip is a quick half second; a breath is slower
const AIM_SECONDS := 0.6      # the gun stays up this long after a shot
const CAST_SECONDS := 0.45    # casting a buff: stands still this long
const MIN_DASH_SECONDS := 0.04  # however fast Dash gets (dash_seconds bonuses): close to a blink, never instant
const KNOCKBACK := 7.0
const HURT_SECONDS := 1.0     # can't be hurt again for this long
const GroundAura := preload("res://combat/ground_aura.gd")

var _aim_left := 0.0
var _cast_left := 0.0
var _dash_left := 0.0
var _dash_velocity := Vector3.ZERO
var _hurt_wait := 0.0

func _physics_process(delta: float) -> void:
	speed = Stats.value(&"speed") / World.PX
	_aim_left -= delta
	_cast_left -= delta
	_hurt_wait -= delta
	if _dash_left > 0.0:
		_dash_left -= delta
		walk(_dash_velocity / speed, delta, facing if _aim_left > 0.0 else _dash_velocity)
		if _dash_left <= 0.0:
			dash_ended.emit()
		return
	if _cast_left > 0.0:
		walk(Vector3.ZERO, delta)
		return
	var keys := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	var direction := path_direction()
	if keys != Vector2.ZERO:
		path.clear()
		direction = Vector3(keys.x, 0, keys.y).rotated(Vector3.UP, get_viewport().get_camera_3d().global_rotation.y).normalized()
	walk(direction, delta, facing if _aim_left > 0.0 else direction)
	var pace := direction.length() * speed / RUN_CLIP_SPEED
	if _aim_left > 0.0:
		animate(&"run_shoot" if pace > 0.0 else &"shoot", pace if pace > 0.0 else IDLE_PACE)
	else:
		animate(&"run" if pace > 0.0 else &"idle", pace if pace > 0.0 else IDLE_PACE)

## Turns the gun toward `direction` for AIM_SECONDS
func aim(direction: Vector3) -> void:
	if direction == Vector3.ZERO:
		return
	facing = direction
	_aim_left = AIM_SECONDS

## Where a shot leaves the gun, facing as it is now
func muzzle() -> Vector3:
	return position + Vector3.UP * 1.1 + facing * 0.9 + facing.rotated(Vector3.UP, PI / 2) * 0.3

## Lunges `distance` metres along `direction` over `seconds` (walls stop it)
func dash(direction: Vector3, distance: float, seconds: float) -> void:
	if direction == Vector3.ZERO:
		direction = facing
	seconds = maxf(seconds, MIN_DASH_SECONDS)
	_cast_left = 0.0
	_dash_velocity = direction * distance / seconds
	_dash_left = seconds
	animate(&"dash", anim.get_animation("dash").length / seconds, 0.05)

## Stops and plays the cast clip once; not during a dash, which goes on
func cast() -> void:
	if _dash_left > 0.0:
		return
	path.clear()
	_cast_left = CAST_SECONDS
	animate(&"cast_buff", anim.get_animation("cast_buff").length / CAST_SECONDS, 0.05)

## Knocked away from `from`; false if still recovering from the last hit
func hurt(from: Vector3) -> bool:
	if _hurt_wait > 0.0:
		return false
	_hurt_wait = HURT_SECONDS
	push = from.direction_to(position) * KNOCKBACK
	path.clear()
	flash(Color(1, 0.1, 0.05, 0.6), 0.5)
	return true

func level_up_flash() -> void:
	flash(Color(1.0, 0.8, 0.3, 0.8), 0.8)

## A buff's mark on the floor for `seconds`; the buff lasts while it exists (a new cast replaces the old)
func buff(id: StringName, color: Color, seconds: float) -> void:
	var old := get_node_or_null(NodePath(id))
	if old:
		old.free()
	var aura := GroundAura.new()
	aura.name = id
	aura.color = color
	aura.seconds = seconds
	add_child(aura)

func has_buff(id: StringName) -> bool:
	var aura := get_node_or_null(NodePath(id))
	return aura != null and not aura.is_queued_for_deletion()

## Stands still, whatever is pressed, until let go
func hold(on: bool) -> void:
	set_physics_process(not on)
	rest()
	animate(&"idle", IDLE_PACE)

## Nothing in progress: just put somewhere new
func rest() -> void:
	path.clear()
	push = Vector3.ZERO
	_dash_left = 0.0
	_aim_left = 0.0
	reset_physics_interpolation()

class_name Player
extends Walker
## Arrow keys, or follow the path set by a mouse click (see world.gd).

func _physics_process(delta):
	if _dashing(delta) or _casting(delta):
		return
	speed = Stats.value(&"speed")
	var direction := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	if direction != Vector2.ZERO:
		path.clear()
	else:
		direction = path_direction()
	if Time.get_ticks_msec() < _aim_until:
		sprite.animation = &"run_shoot"
	else:
		sprite.animation = &"run" if direction != Vector2.ZERO else &"idle"
	walk(direction, delta)

const AIM_SECONDS := 0.6  # the gun stays up this long after a shot

var _aim_until := 0

# Stops a click-to-walk, faces `direction` and shows the shooting sheet for AIM_SECONDS
func aim(direction: Vector2) -> void:
	path.clear()
	_aim_until = Time.get_ticks_msec() + int(AIM_SECONDS * 1000)
	face(direction)

var _dash_velocity := Vector2.ZERO
var _dash_left := 0.0
var _dash_seconds := 0.0

const MIN_DASH_SECONDS := 0.04  # however fast Dash gets (dash_seconds bonuses): close to a blink, never instant

# Lunges `distance` px along `direction` over `seconds`, playing the dash animation (walls stop it)
func dash(direction: Vector2, distance: float, seconds: float) -> void:
	seconds = maxf(seconds, MIN_DASH_SECONDS)
	path.clear()
	face(direction)
	_dash_velocity = direction * distance / seconds
	_dash_left = seconds
	_dash_seconds = seconds

# While dashing: moves it and shows the dash frame for how far along it is; false once done
func _dashing(delta: float) -> bool:
	if _dash_left <= 0.0:
		return false
	_dash_left -= delta
	velocity = _dash_velocity
	move_and_slide()
	sprite.animation = &"dash"
	var done := 1.0 - maxf(_dash_left, 0.0) / _dash_seconds
	sprite.frame = facing * frames_per_angle + mini(int(done * frames_per_angle), frames_per_angle - 1)
	return true

const CAST_SECONDS := 0.45  # casting a buff: stands still this long, playing the cast_buff animation once

var _cast_left := 0.0

# Stops (a click-to-walk too) and plays the cast animation, facing as it was
func cast() -> void:
	path.clear()
	_cast_left = CAST_SECONDS

# While casting: still, showing the cast frame for how far along it is; false once done
func _casting(delta: float) -> bool:
	if _cast_left <= 0.0:
		return false
	_cast_left -= delta
	velocity = Vector2.ZERO
	sprite.animation = &"cast_buff"
	var done := 1.0 - maxf(_cast_left, 0.0) / CAST_SECONDS
	sprite.frame = facing * frames_per_angle + mini(int(done * frames_per_angle), frames_per_angle - 1)
	return true

const KNOCKBACK := 450.0
const HURT_SECONDS := 1.0  # can't be hurt again for this long

var _hurt_until := 0

# Knocked away from `from`, flashes red; false if still recovering from the last hit
func hurt(from: Vector2) -> bool:
	if Time.get_ticks_msec() < _hurt_until:
		return false
	_hurt_until = Time.get_ticks_msec() + int(HURT_SECONDS * 1000)
	push = from.direction_to(position) * KNOCKBACK
	path.clear()
	var flash := create_tween().set_loops(4)
	flash.tween_property(sprite, "modulate", Color(1, 0.3, 0.3), HURT_SECONDS / 8)
	flash.tween_property(sprite, "modulate", Color.WHITE, HURT_SECONDS / 8)
	return true

# Gold flash when a level is gained
func level_up_flash() -> void:
	var flash := create_tween().set_loops(3)
	flash.tween_property(sprite, "modulate", Color(1.6, 1.4, 0.7), 0.12)
	flash.tween_property(sprite, "modulate", Color.WHITE, 0.12)

const GroundAura := preload("res://Character/_scripts/ground_aura.gd")

# Frost Aegis: lowers damage taken for `seconds`
func shield(seconds: float) -> void:
	_aura("Aegis", Color("3fa0ff"), seconds)  # Frost

# Riposte: lowers damage taken and arcs back at attackers for `seconds`
func riposte(seconds: float) -> void:
	_aura("Riposte", Color("ffd630"), seconds)  # Lightning

# Warmth: heals for `seconds`
func warmth(seconds: float) -> void:
	_aura("Warmth", Color("ff3b2f"), seconds)  # Fire

# A buff's mark on the floor in its element's colour; the buff lasts while it exists (a new cast replaces the old)
func _aura(buff: String, color: Color, seconds: float) -> void:
	var old := get_node_or_null(buff)
	if old:
		old.free()
	var aura := GroundAura.new()
	aura.name = buff
	aura.color = color
	aura.seconds = seconds
	add_child(aura)

func is_warm() -> bool:
	var aura := get_node_or_null("Warmth")
	return aura != null and not aura.is_queued_for_deletion()

func is_riposting() -> bool:
	var aura := get_node_or_null("Riposte")
	return aura != null and not aura.is_queued_for_deletion()

func is_shielded() -> bool:
	var bubble := get_node_or_null("Aegis")
	return bubble != null and not bubble.is_queued_for_deletion()

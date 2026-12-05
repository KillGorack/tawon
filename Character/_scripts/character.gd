class_name Player
extends Walker
## Arrow keys, or follow the path set by a mouse click (see world.gd).

func _physics_process(delta):
	speed = Stats.value(&"speed")
	var direction := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if direction != Vector2.ZERO:
		path.clear()
	else:
		direction = path_direction()
	sprite.animation = &"run_shoot" if Time.get_ticks_msec() < _aim_until else &"run"
	walk(direction, delta)

const AIM_SECONDS := 0.6  # the gun stays up this long after a shot

var _aim_until := 0

# Stops a click-to-walk, faces `direction` and shows the shooting sheet for AIM_SECONDS
func aim(direction: Vector2) -> void:
	path.clear()
	_aim_until = Time.get_ticks_msec() + int(AIM_SECONDS * 1000)
	face(direction)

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

const AegisBubble := preload("res://Character/_scripts/aegis_bubble.gd")

# Frost Aegis: blocks all damage for `seconds` (a new cast replaces the old bubble)
func shield(seconds: float) -> void:
	var old := get_node_or_null("Aegis")
	if old:
		old.free()
	var bubble := AegisBubble.new()
	bubble.name = "Aegis"
	bubble.seconds = seconds
	add_child(bubble)

func is_shielded() -> bool:
	var bubble := get_node_or_null("Aegis")
	return bubble != null and not bubble.is_queued_for_deletion()

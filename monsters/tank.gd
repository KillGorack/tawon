class_name Tank
extends Monster
## A hover tank. Wanders near where it is; once the player comes near it drives toward him until within FIRE_RANGE, then
## holds and fires a shell every FIRE_SECONDS. The hull turns to where it drives; the turret turns to the player, but only
## TURRET_REACH either way: with him further round, it drives at him until it faces him again.

const NOTICE_RANGE := 11.0
const GIVE_UP_RANGE := 14.0
const FIRE_RANGE := 7.8
const FIRE_SECONDS := 2.0
const WANDER_CELLS := 4
const REPATH_SECONDS := 0.5
const TURRET_TURN := 6.0
const TURRET_REACH := PI / 2  # either side of straight ahead
const FACED := PI / 6         # coming about, it stops once he is this near straight ahead
const AIMED := PI / 18        # it only fires with the turret this close to him
const TOO_CLOSE := 2.0        # nearer than this it turns on the spot
const HOVER := 0.05
const HOVER_SECONDS := 1.6

@onready var turret: Node3D = $Model/turret

var _engaged := false
var _coming_about := false
var _repath_left := 0.0
var _fire_left := FIRE_SECONDS

func _ready() -> void:
	super()
	facing = Vector3.BACK.rotated(Vector3.UP, randf() * TAU)
	var bob := create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	bob.tween_property(model, "position:y", HOVER, HOVER_SECONDS / 2)
	bob.tween_property(model, "position:y", 0.0, HOVER_SECONDS / 2)

func _physics_process(delta: float) -> void:
	recover(delta)
	var target := world.player.position
	var distance := position.distance_to(target)
	if distance < NOTICE_RANGE:
		_engaged = true
	elif distance > GIVE_UP_RANGE and _engaged:
		_engaged = false
		path.clear()

	var to_player := position.direction_to(target)
	var turn := angle_difference(model.rotation.y, atan2(to_player.x, to_player.z)) if _engaged else 0.0
	_coming_about = absf(turn) > (FACED if _coming_about else TURRET_REACH)

	_repath_left -= delta
	if _engaged:
		if distance <= FIRE_RANGE and (not _coming_about or distance < TOO_CLOSE):
			path.clear()
		elif _repath_left <= 0.0:
			_repath_left = REPATH_SECONDS
			path = world.path_between(position, target, clearance)
	elif path.is_empty() and _repath_left <= 0.0:
		_repath_left = randf_range(1.5, 4.0)  # pause, then wander somewhere nearby
		path = world.path_between(position, world.random_spot_near(position, WANDER_CELLS), clearance)
	var direction := Vector3.ZERO if stunned() else path_direction()
	walk(direction, delta, to_player if _coming_about and distance < TOO_CLOSE and not stunned() else direction)

	# not lerp_angle: that would swing it round the back
	turret.rotation.y = lerpf(turret.rotation.y, clampf(turn, -TURRET_REACH, TURRET_REACH), 1.0 - exp(-TURRET_TURN * delta))

	_fire_left -= delta
	if _engaged and distance <= FIRE_RANGE and _fire_left <= 0.0 and not stunned() and absf(turn - turret.rotation.y) < AIMED:
		_fire_left = FIRE_SECONDS
		world.fire_shell(self, turret.to_global(muzzle))

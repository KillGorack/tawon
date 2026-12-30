class_name Spider
extends Monster
## Wanders near where it is; chases the player when close (or hit) and loses interest when far.
## Bites while touching the player, once per BITE_SECONDS.
## A crystal bug does just the same.
## In a pack (a boss and its minions) they all chase when one does, and keep near the boss.

const CHASE_RANGE := 7.0
const GIVE_UP_RANGE := 11.0
const WANDER_CELLS := 4
const REPATH_SECONDS := 0.5
const BITE_REACH := 1.1
const BITE_SECONDS := 1.0

@export var walk_clip_speed := 2.3  # m/s at which the walk clip plays at normal speed

var _chasing := false
var _repath_left := 0.0
var _bite_wait := 0.0

func _ready() -> void:
	super()
	facing = Vector3.BACK.rotated(Vector3.UP, randf() * TAU)

func _physics_process(delta: float) -> void:
	recover(delta)
	_repath_left -= delta
	_bite_wait -= delta
	var target := world.player.position
	var distance := position.distance_to(target)
	if distance < CHASE_RANGE and not _chasing:
		_give_chase()
	elif distance > GIVE_UP_RANGE and _chasing and not _pack_within(GIVE_UP_RANGE):
		_chasing = false
		path.clear()

	if _chasing and _repath_left <= 0.0:
		_repath_left = REPATH_SECONDS
		path = world.path_between(position, target, clearance)
		path.append(target)  # he may be pushed up against something, where no path ends
	elif not _chasing and path.is_empty() and _repath_left <= 0.0:
		_repath_left = randf_range(1.0, 3.0)  # pause, then wander somewhere nearby
		var home: Vector3 = pack[0].position if not pack.is_empty() and is_instance_valid(pack[0]) else position
		path = world.path_between(position, world.random_spot_near(home, WANDER_CELLS), clearance)

	var direction := Vector3.ZERO if stunned() or distance < BITE_REACH * 0.8 else path_direction()
	walk(direction, delta)
	animate(&"walk", speed / walk_clip_speed if direction != Vector3.ZERO else 0.0)
	if distance < BITE_REACH and _bite_wait <= 0.0 and not stunned():
		_bite_wait = BITE_SECONDS
		bit.emit(position)

func hit(damage: float, slow_percent := 0.0, chill_seconds := 0.0, element := &"physical", added := {}) -> void:
	_give_chase()
	super(damage, slow_percent, chill_seconds, element, added)

func _give_chase() -> void:
	for spider in pack if not pack.is_empty() else [self]:
		if is_instance_valid(spider) and not spider._chasing:
			spider._chasing = true
			spider._repath_left = 0.0  # at once, not after its wandering pause

# Whether another of its pack is still this close to the player (so it keeps chasing with them)
func _pack_within(reach: float) -> bool:
	return pack.any(func(other): return is_instance_valid(other) and other != self \
		and other.position.distance_to(world.player.position) <= reach)

class_name Scorpion
extends Spider
## Chases and bites like a spider, and fires a shell (like the tank's) from its tail as it comes.

const FIRE_RANGE := 6.25
const FIRE_SECONDS := 3.0

var _fire_left := randf_range(0.0, FIRE_SECONDS / 2)  # so a pack doesn't fire all at once

func _physics_process(delta: float) -> void:
	super(delta)
	if not _chasing:
		return
	_fire_left -= delta
	var distance := position.distance_to(world.player.position)
	if _fire_left <= 0.0 and not stunned() and distance > BITE_REACH and distance <= FIRE_RANGE:  # up close it bites instead
		_fire_left = FIRE_SECONDS
		world.fire_shell(self, model.to_global(muzzle))

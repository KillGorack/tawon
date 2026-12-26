extends "res://Character/_scripts/spider.gd"
## A scorpion: chases and bites like a spider, and fires a shell (like the tank's) from its tail as it comes.

@export var fire_range := 400.0
@export var fire_seconds := 3.0

var fire: Callable  # (from: Vector2, at: Vector2) -> void
var _fire_left := 0.0

func _ready() -> void:
	super()
	_fire_left = randf_range(0.0, fire_seconds / 2)  # so a pack doesn't fire all at once

func _physics_process(delta: float) -> void:
	super(delta)
	if not _chasing:
		return
	_fire_left -= delta
	if _fire_left > 0.0 or stunned() or bite_area.overlaps_body(player):  # up close it bites instead
		return
	if position.distance_to(player.position) <= fire_range:
		_fire_left = fire_seconds
		fire.call(position, player.position)

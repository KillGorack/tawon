extends Monster
## Wanders near where it is; chases the player when close and loses interest when far.
## Bites while touching the player, once per bite_seconds.
## In a pack (a boss and its minions) they all chase when one does, and keep near the boss.

signal bit(from: Vector2)

@export var chase_range := 450.0
@export var give_up_range := 700.0
@export var wander_cells := 4
@export var repath_seconds := 0.5
@export var bite_seconds := 1.0

@onready var bite_area: Area2D = $BiteArea

var pack: Array[Node2D] = []  # its pack, boss first, itself included; empty = on its own

var _chasing := false
var _repath_left := 0.0
var _bite_left := 0.0

func _stop() -> void:
	bite_area.monitoring = false

func _physics_process(delta: float) -> void:
	update_chill(delta)
	var distance := position.distance_to(player.position)
	if distance < chase_range and not _chasing:
		_chasing = true
		for spider in pack:
			if is_instance_valid(spider):
				spider._chasing = true
	elif distance > give_up_range and _chasing and not _pack_within(give_up_range):
		_chasing = false
		path.clear()

	_repath_left -= delta
	if _chasing and _repath_left <= 0.0:
		_repath_left = repath_seconds
		path = find_path.call(position, player.position)
		path.append(player.position)
	elif not _chasing and path.is_empty() and _repath_left <= 0.0:
		_repath_left = randf_range(1.0, 3.0)  # pause, then wander somewhere nearby
		var home: Node2D = pack[0] if not pack.is_empty() and is_instance_valid(pack[0]) else self  # a pack keeps near its boss
		path = find_path.call(position, random_cell_near.call(home.position, wander_cells))
	walk(Vector2.ZERO if stunned() else path_direction(), delta)

	_bite_left -= delta
	if _bite_left <= 0.0 and not stunned() and bite_area.overlaps_body(player):
		_bite_left = bite_seconds
		bit.emit(position)

# Whether another of its pack is still this close to the player (so it keeps chasing with them)
func _pack_within(reach: float) -> bool:
	return pack.any(func(s): return s != self and is_instance_valid(s) and s.position.distance_to(player.position) <= reach)

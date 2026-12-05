extends Monster
## Wanders near where it is; chases the player when close and loses interest when far.
## Bites while touching the player, once per bite_seconds.
## Its kind (set before it enters the tree; see SpiderKind) can change its look, numbers and loot.

signal bit(from: Vector2)

@export var chase_range := 450.0
@export var give_up_range := 700.0
@export var wander_cells := 4
@export var repath_seconds := 0.5
@export var bite_seconds := 1.0

@onready var bite_area: Area2D = $BiteArea

var kind: SpiderKind  # empty = a plain spider
var _chasing := false
var _repath_left := 0.0
var _bite_left := 0.0

func _ready() -> void:
	if kind:
		health *= kind.health
		speed *= kind.speed
		sprite.scale *= kind.size
		sprite.position *= kind.size
		health_bar.position *= kind.size
		if kind.texture:
			sprite.texture = kind.texture
		base_tint = kind.tint
		xp_multiplier = kind.xp
	super()

func _drop_loot() -> void:
	for i in (kind.loot_rolls if kind else 1):
		$LootDrop.drop()
	if kind and kind.extra_loot:
		$LootDrop.drop(kind.extra_loot)

func _stop() -> void:
	bite_area.monitoring = false

func _physics_process(delta: float) -> void:
	update_chill(delta)
	var distance := position.distance_to(player.position)
	if distance < chase_range:
		_chasing = true
	elif distance > give_up_range and _chasing:
		_chasing = false
		path.clear()

	_repath_left -= delta
	if _chasing and _repath_left <= 0.0:
		_repath_left = repath_seconds
		path = find_path.call(position, player.position)
		path.append(player.position)
	elif not _chasing and path.is_empty() and _repath_left <= 0.0:
		_repath_left = randf_range(1.0, 3.0)  # pause, then wander somewhere nearby
		path = find_path.call(position, random_cell_near.call(position, wander_cells))
	walk(path_direction(), delta)

	_bite_left -= delta
	if _bite_left <= 0.0 and bite_area.overlaps_body(player):
		_bite_left = bite_seconds
		bit.emit(position)

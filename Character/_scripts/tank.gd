extends Monster
## A hover tank. Wanders near where it is; once the player comes within notice_range it drives
## toward them until within fire_range, then holds and fires a shell every fire_seconds.
## The body turns to where it drives; the turret turns to the player on its own.

@export var notice_range := 700.0
@export var give_up_range := 900.0
@export var fire_range := 500.0
@export var fire_seconds := 2.0
@export var wander_cells := 4
@export var repath_seconds := 0.5

const HOVER_PX := 3.0
const HOVER_SECONDS := 1.6
# The screen angle of each sheet row: the tank is drawn along the floor grid (30 degrees on screen)
# and its diagonals, so it lines up with the tiles as it drives from cell to cell (from render_tank.py)
const ROW_ANGLES: Array[float] = [0.0, 30.0, 90.0, 150.0, 180.0, 210.0, 270.0, 330.0]
# Where the turret's pivot is drawn from the body's centre, per body row
const TURRET_OFFSETS: Array[Vector2] = [
	Vector2(-32.1, -18.0), Vector2(-22.7, -4.8), Vector2(0.0, 0.6), Vector2(22.7, -4.8),
	Vector2(32.1, -18.0), Vector2(22.7, -31.1), Vector2(0.0, -36.5), Vector2(-22.7, -31.1),
]
# Each turret frame is centred on the turret, not its pivot: the sprite offset per turret row
const TURRET_PIVOTS: Array[Vector2] = [
	Vector2(34.0, 0.9), Vector2(19.0, -10.4), Vector2(0.0, -19.4), Vector2(-19.0, -10.4),
	Vector2(-34.0, 0.9), Vector2(-19.0, 12.6), Vector2(0.0, 21.0), Vector2(19.0, 12.6),
]

@onready var turret: Sprite2D = $Visual/Turret

var fire: Callable  # (from: Vector2, at: Vector2) -> void
var _engaged := false
var _repath_left := 0.0
var _fire_left := 0.0

func _ready() -> void:
	super()
	_fire_left = fire_seconds
	var bob := create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	bob.tween_property(look, "position:y", -HOVER_PX, HOVER_SECONDS / 2)
	bob.tween_property(look, "position:y", 0.0, HOVER_SECONDS / 2)

# The row whose angle is closest to `direction` (the rows are not evenly spread on screen)
func row_for(direction: Vector2) -> int:
	var angle := atan2(-direction.y, direction.x)
	var off := func(i: int) -> float: return absf(angle_difference(angle, deg_to_rad(ROW_ANGLES[i])))
	var best := 0
	for i in ROW_ANGLES.size():
		if off.call(i) < off.call(best):
			best = i
	return best

func _physics_process(delta: float) -> void:
	update_chill(delta)
	var distance := position.distance_to(player.position)
	if distance < notice_range:
		_engaged = true
	elif distance > give_up_range and _engaged:
		_engaged = false
		path.clear()

	_repath_left -= delta
	if _engaged:
		if distance <= fire_range:
			path.clear()
		elif _repath_left <= 0.0:
			_repath_left = repath_seconds
			path = find_path.call(position, player.position)
	elif path.is_empty() and _repath_left <= 0.0:
		_repath_left = randf_range(1.5, 4.0)  # pause, then wander somewhere nearby
		path = find_path.call(position, random_cell_near.call(position, wander_cells))
	walk(Vector2.ZERO if stunned() else path_direction(), delta)

	turret.frame = row_for(position.direction_to(player.position)) if _engaged else facing
	turret.position = sprite.position + TURRET_OFFSETS[facing]
	turret.offset = TURRET_PIVOTS[turret.frame]

	_fire_left -= delta
	if _engaged and distance <= fire_range and _fire_left <= 0.0 and not stunned():
		_fire_left = fire_seconds
		fire.call(position, player.position)

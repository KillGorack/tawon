extends Area2D
## A shot that flies in a straight line along the floor. Hits the first monster it touches;
## stops at walls, trees and chests; flies over water; fizzles out after RANGE.
## A hostile shot (a tank's shell) is slower, hits only the player and flies over monsters.

const SPEED := 900.0
const RANGE := 650.0
const HEIGHT := 40.0  # drawn this far above the floor, at chest height
const COLOR := Color("cfbda8")  # Soft Sand
const FROST_COLOR := Color(0.6, 0.85, 1.0)
const HOSTILE_SPEED := 450.0
const HOSTILE_COLOR := Color(1.0, 0.4, 0.15)

var direction := Vector2.RIGHT
var damage := 1.0
var slow_percent := 0.0  # Frostshot: chills what it hits
var chill_seconds := 0.0
var element := &"physical"  # its damage's element (Monster.IMMUNITIES)
var added := {}  # added elemental damage: {element: damage}
var is_wall: Callable  # (pos: Vector2) -> bool
var hostile := false
var hit_player: Callable  # hostile only: (from: Vector2) -> void
var _travelled := 0.0

func _physics_process(delta: float) -> void:
	var step := (HOSTILE_SPEED if hostile else SPEED) * delta
	position += direction * step
	_travelled += step
	if _travelled > RANGE or is_wall.call(position):
		queue_free()

func _on_body_entered(body: Node2D) -> void:
	if hostile:
		if body is Player:
			hit_player.call_deferred(position)
		elif body is Monster or body is TileMapLayer:
			return
		queue_free()
		return
	if body is Player or body is TileMapLayer:  # walls are checked by cell; water is flown over
		return
	if body.has_method("hit"):
		body.hit.call_deferred(damage, slow_percent, chill_seconds, element, added)  # after the physics step: dying spawns loot
	queue_free()

func _ready() -> void:
	if hostile:
		$PointLight2D.color = HOSTILE_COLOR
	elif slow_percent > 0.0:
		$PointLight2D.color = FROST_COLOR

func _draw() -> void:
	var color := HOSTILE_COLOR if hostile else FROST_COLOR if slow_percent > 0.0 else COLOR
	draw_circle(Vector2(0, -HEIGHT), 6.0, color)
	draw_line(Vector2(0, -HEIGHT), Vector2(0, -HEIGHT) - direction * 18.0, Color(color, 0.5), 4.0, true)

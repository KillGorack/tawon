extends Area2D
## A shot that flies in a straight line along the floor. Hits the first monster it touches;
## stops at walls, trees and chests; flies over water; fizzles out after RANGE.
## A hostile shot (a tank's or scorpion's shell) is slower, hits only the player and flies over monsters.
## A Napalm bolt (burst set) does no damage itself: it bursts where it hits a monster (burst.call(position)).
## A piercing bolt (Cold Snap) flies on through monsters, hitting each it passes once.

const SPEED := 900.0
const RANGE := 650.0
const HEIGHT := 40.0  # drawn this far above the floor, at chest height
const COLOR := Color("cfbda8")  # Soft Sand
const FROST_COLOR := Color("3fa0ff")
const FIRE_COLOR := Color(1.0, 0.55, 0.15)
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
var burst: Callable  # Napalm: (at: Vector2) -> void, instead of hitting the monster
var pierces := false
var _hit := {}  # piercing: the monsters already hit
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
	if burst.is_valid() and body.has_method("hit"):
		burst.call_deferred(position)
	elif body.has_method("hit"):
		if _hit.has(body):
			return
		_hit[body] = true
		body.hit.call_deferred(damage, slow_percent, chill_seconds, element, added)  # after the physics step: dying spawns loot
		if pierces:
			return
	queue_free()

func _ready() -> void:
	$PointLight2D.color = _color() if hostile or slow_percent > 0.0 or burst.is_valid() else $PointLight2D.color

func _color() -> Color:
	return HOSTILE_COLOR if hostile else FROST_COLOR if slow_percent > 0.0 else FIRE_COLOR if burst.is_valid() else COLOR

func _draw() -> void:
	var color := _color()
	if burst.is_valid():  # a blob of burning napalm with a long smoky tail
		draw_line(Vector2(0, -HEIGHT), Vector2(0, -HEIGHT) - direction * 50.0, Color(0.9, 0.25, 0.05, 0.35), 16.0, true)
		draw_line(Vector2(0, -HEIGHT), Vector2(0, -HEIGHT) - direction * 30.0, Color(1.0, 0.5, 0.1, 0.6), 9.0, true)
		draw_circle(Vector2(0, -HEIGHT), 13.0, Color(color, 0.5))
		draw_circle(Vector2(0, -HEIGHT), 9.0, color)
		draw_circle(Vector2(0, -HEIGHT), 4.5, Color(1.0, 0.9, 0.5))
		return
	draw_circle(Vector2(0, -HEIGHT), 6.0, color)
	draw_line(Vector2(0, -HEIGHT), Vector2(0, -HEIGHT) - direction * 18.0, Color(color, 0.5), 4.0, true)

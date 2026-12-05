extends Node2D
## Frostwave: a ring of frost that grows out from where it starts, flat on the floor.
## Every monster the ring passes is hit once (damage + chill) and pushed outward. Frees itself when done.

const COLOR := Color(0.6, 0.85, 1.0)
const SECONDS := 0.45
const FLATTEN := 0.57  # iso floor: a circle on the ground is this much shorter than wide
const KNOCKBACK := 350.0  # px/s outward, dying away (Walker.PUSH_DECAY): about 40 px

var radius := 260.0
var damage := 2.0
var slow_percent := 15.0
var chill_seconds := 2.0
var targets: Array  # monsters to check

var _grown := 0.0
var _hit := {}

func _ready() -> void:
	var tween := create_tween()
	tween.tween_property(self, "_grown", 1.0, SECONDS).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_callback(queue_free)

func _process(_delta: float) -> void:
	var reach := radius * _grown
	for spider in targets:
		if is_instance_valid(spider) and not _hit.has(spider):
			var offset: Vector2 = spider.position - position
			if Vector2(offset.x, offset.y / FLATTEN).length() <= reach:
				_hit[spider] = true
				spider.hit(damage, slow_percent, chill_seconds)
				spider.push = offset.normalized() * KNOCKBACK
	queue_redraw()

func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, FLATTEN))
	var reach := radius * _grown
	var fade := minf(1.0, 1.6 * (1.0 - _grown))
	draw_circle(Vector2.ZERO, reach, Color(COLOR, 0.3 * fade))
	draw_arc(Vector2.ZERO, reach, 0.0, TAU, 96, Color(COLOR, fade), 14.0, true)
	draw_arc(Vector2.ZERO, reach, 0.0, TAU, 96, Color(Color.WHITE, fade), 4.0, true)
	draw_arc(Vector2.ZERO, reach * 0.75, 0.0, TAU, 96, Color(COLOR, 0.6 * fade), 3.0, true)

extends Node2D
## Frostwave: a ring of frost that grows out from where it starts, flat on the floor.
## Every monster the ring passes is hit once (damage + chill) and pushed outward. Frees itself when done.
## Fire's bursts (Napalm) are the same ring with FIRE_SHADER, no chill and a smaller push.

const SHADER := preload("res://Character/shaders/frost_wave.gdshader")
const FIRE_SHADER := preload("res://Character/shaders/fire_wave.gdshader")
const ROOM := 1.25  # the drawn square reaches this far past `radius`, for the ice spikes
const SECONDS := 0.45
const FLATTEN := 0.57  # iso floor: a circle on the ground is this much shorter than wide
const KNOCKBACK := 350.0  # px/s outward, dying away (Walker.PUSH_DECAY): about 40 px

var radius := 260.0
var damage := 2.0
var element := &"frost"
var added := {}  # added elemental damage: {element: damage}
var slow_percent := 15.0
var chill_seconds := 2.0
var targets: Array  # monsters to check
var shader: Shader = SHADER
var knockback := KNOCKBACK
var seconds := SECONDS

var _grown := 0.0
var _hit := {}
var _look := ShaderMaterial.new()

func _ready() -> void:
	_look.shader = shader
	_look.set_shader_parameter("seed", randf() * 100.0)
	material = _look
	var tween := create_tween()
	tween.tween_property(self, "_grown", 1.0, seconds).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_callback(queue_free)

func _process(_delta: float) -> void:
	var reach := radius * _grown
	for monster in targets:
		if is_instance_valid(monster) and not _hit.has(monster):
			var offset: Vector2 = monster.position - position
			if Vector2(offset.x, offset.y / FLATTEN).length() <= reach:
				_hit[monster] = true
				monster.hit(damage, slow_percent, chill_seconds, element, added)
				monster.push = offset.normalized() * knockback
	queue_redraw()

func _draw() -> void:
	_look.set_shader_parameter("reach", _grown / ROOM)
	_look.set_shader_parameter("fade", minf(1.0, 1.6 * (1.0 - _grown)))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, FLATTEN))
	var half := radius * ROOM
	draw_rect(Rect2(-half, -half, half * 2.0, half * 2.0), Color.WHITE)

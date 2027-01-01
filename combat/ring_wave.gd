class_name RingWave
extends MeshInstance3D
## A ring that grows out from where it starts, flat on the floor: frost (Frozen Gale), fire (Napalm's burst, or a
## barrel's), or a charged weapon's element, lightning included. Every
## target it passes is hit once (damage, and a chill if it has one) and pushed outward. Frees itself when done.

const LOOKS := {&"frost": preload("res://combat/frost_wave.gdshader"), &"fire": preload("res://combat/fire_wave.gdshader"),
	&"lightning": preload("res://combat/lightning_wave.gdshader")}
const ROOM := 1.25  # the drawn square reaches this far past `radius`, for the ice spikes

var element := &"frost"
var radius := 4.0
var seconds := 0.45
var knockback := 5.5  # m/s outward, dying away (Walker.PUSH_DECAY)
var damage := 2.0
var added := {}
var slow_percent := 0.0
var chill_seconds := 0.0
var hits := &"targets"  # the group it hits
var strike: Callable  # (target) -> void: what it does to each instead of `damage` and the rest (a charged weapon)


var _grown := 0.0
var _hit := {}
var _look := ShaderMaterial.new()
var _light := OmniLight3D.new()

func _ready() -> void:
	_look.shader = LOOKS[element]
	_look.set_shader_parameter("seed", randf() * 100.0)
	mesh = PlaneMesh.new()
	mesh.size = Vector2.ONE * radius * ROOM * 2.0
	mesh.material = _look
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	position.y = 0.05
	_light.light_color = Bolt.COLORS[element]
	_light.omni_range = radius * 1.5
	_light.position.y = 1.0
	add_child(_light)
	var tween := create_tween()
	tween.tween_property(self, "_grown", 1.0, seconds).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_callback(queue_free)

func _process(_delta: float) -> void:
	_look.set_shader_parameter("reach", _grown / ROOM)
	_look.set_shader_parameter("fade", minf(1.0, 1.6 * (1.0 - _grown)))
	_light.light_energy = 4.0 * (1.0 - _grown)
	for target: Node3D in get_tree().get_nodes_in_group(hits):
		var offset := Vector3(target.position.x - position.x, 0, target.position.z - position.z)
		if not _hit.has(target) and offset.length() <= radius * _grown:
			_hit[target] = true
			if target is Monster:
				target.push = offset.normalized() * knockback
			if strike.is_valid():
				strike.call(target)
			else:
				target.hit(damage, slow_percent, chill_seconds, element, added)

class_name Meteor
extends Node3D
## Fireball: a molten rock that falls from above the top of the screen onto its `target` (following it while it falls)
## trailing one long flame, and calls `landed` there, then flashes. Frees itself once the flash is gone.

const FALL_SECONDS := 0.32
const FROM := Vector3(-4, 11, 1)  # where it falls from, from the spot
const TAIL := Vector2(0.64, 2.0)
const FLASH_SECONDS := 0.4

@onready var _rock: Node3D = $Rock
@onready var _light: OmniLight3D = $Light

var target: Node3D  # a monster, barrel or crate; may be freed meanwhile (it then lands where it was)
var landed: Callable  # (struck: Node3D) -> void; null if the target died while it fell

func _ready() -> void:
	_rock.position = FROM
	_rock.look_at_from_position(position + FROM, position, Vector3.RIGHT)
	FlameTail.add(_rock, FROM.normalized(), TAIL)
	var tween := create_tween()
	tween.tween_property(_rock, "position", Vector3.ZERO, FALL_SECONDS).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(func():
		landed.call(target if is_instance_valid(target) else null)
		target = null  # the flash stays where it landed
		_rock.hide()
		_light.position.y = 0.8
		_light.light_energy = 8.0)
	tween.tween_property(_light, "light_energy", 0.0, FLASH_SECONDS)
	tween.tween_callback(queue_free)

func _process(delta: float) -> void:
	$Rock/Ball.rotate_object_local(Vector3.RIGHT, 9.0 * delta)
	if is_instance_valid(target):
		position = target.position
	if _rock.visible:
		_light.position = _rock.position + Vector3.UP * 0.8

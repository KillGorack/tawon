extends Node3D
## An explosion (a barrel, crate or Fireball): plays its sheet once, then frees itself. Each is turned,
## flipped, sized and timed at random.

const SECONDS := Vector2(0.7, 1.1)  # from-to
const SIZE := Vector2(0.8, 1.25)    # from-to

var size := 1.0

@onready var _picture: Sprite3D = $Picture

func _ready() -> void:
	basis = get_viewport().get_camera_3d().basis  # square to it
	_picture.rotation.z = randf() * TAU
	_picture.flip_h = randf() < 0.5
	_picture.scale = Vector3.ONE * randf_range(SIZE.x, SIZE.y) * size
	var tween := create_tween()
	tween.tween_property(_picture, "frame", _picture.hframes * _picture.vframes - 1, randf_range(SECONDS.x, SECONDS.y))
	tween.tween_callback(queue_free)

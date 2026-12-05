extends Node2D
## Ring on the floor where a click sends the player; shrinks and fades, then frees itself.

const COLOR := Color("cfbda8")  # Soft Sand
const RADIUS := 24.0
const SECONDS := 0.5

func _ready() -> void:
	scale = Vector2.ONE * 1.4
	var tween := create_tween().set_parallel()
	tween.tween_property(self, "scale", Vector2.ONE * 0.7, SECONDS)
	tween.tween_property(self, "modulate:a", 0.0, SECONDS)
	tween.chain().tween_callback(queue_free)

func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.57))  # flat on the iso floor
	draw_arc(Vector2.ZERO, RADIUS, 0.0, TAU, 32, COLOR, 3.0, true)

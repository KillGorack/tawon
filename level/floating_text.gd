extends Label3D
## Short text (e.g. "+10 XP") that rises and fades over a spot in the world, then frees itself.

const RISE := 0.8  # metres
const SECONDS := 1.0

func _ready() -> void:
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	no_depth_test = true
	font_size = 44  # drawn at twice its size on screen, so it stays sharp
	outline_size = 12
	pixel_size = 0.006
	modulate = Color("e8c872")
	outline_modulate = Color("1b100a")
	var tween := create_tween().set_parallel()
	tween.tween_property(self, "position:y", position.y + RISE, SECONDS).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(self, "modulate:a", 0.0, SECONDS).set_ease(Tween.EASE_IN)
	tween.tween_property(self, "outline_modulate:a", 0.0, SECONDS).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(queue_free)

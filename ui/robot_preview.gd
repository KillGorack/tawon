extends SubViewportContainer
## The robot standing in his window on the characters card, wearing what the character in use has equipped (body.gd).

func _ready() -> void:
	var anim: AnimationPlayer = $View/Body.find_children("*", "AnimationPlayer")[0]
	anim.play("idle", 0.0, Player.IDLE_PACE)

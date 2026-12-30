class_name Explosive
extends Interactable
## A barrel or crate: a target like a monster (group `targets`, with hit()), so every attack works on it. Any hit blows it
## up and it drops loot. The world does the blast.

signal exploded(damage: float, added: Dictionary)  # the attack's

@export var radius := 0.45  # metres from its middle a shot still hits

func _init() -> void:
	add_to_group(&"targets")

func alive() -> bool:
	return is_in_group(&"targets")

func can_interact() -> bool:  # it is attacked, not walked up to
	return false

func hit(damage: float, _slow_percent := 0.0, _chill_seconds := 0.0, _element := &"physical", added := {}) -> void:
	if not alive():  # already blown up (two hits in one frame)
		return
	remove_from_group(&"targets")
	exploded.emit(damage, added)
	$LootDrop.drop()
	queue_free()

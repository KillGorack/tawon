class_name QuestMarker
extends Node3D
## The gear spinning over an NPC's head: gold, there is a new quest; grey and see-through, one is under way; green, one is
## done and the reward is waiting.

enum State { NONE, NEW, UNDERWAY, DONE }

const COLORS := {
	State.NEW: Color(1.0, 0.74, 0.08),
	State.UNDERWAY: Color(0.72, 0.74, 0.8, 0.55),
	State.DONE: Color(0.15, 0.9, 0.2),
}
const GLOW := {State.NEW: 0.7, State.UNDERWAY: 0.25, State.DONE: 0.7}  # of its own colour
const LIGHT := {State.NEW: 0.7, State.UNDERWAY: 0.3, State.DONE: 0.7}
const TURN := 1.8  # radians per second

var state := State.NONE:
	set(value):
		state = value
		visible = state != State.NONE
		if visible:
			_show()

var _look := StandardMaterial3D.new()

func _ready() -> void:
	_look.metallic = 0.5
	_look.roughness = 0.35
	_look.emission_enabled = true
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = _look
	state = state

func _process(delta: float) -> void:
	rotate_y(TURN * delta)

func _show() -> void:
	var color: Color = COLORS[state]
	_look.albedo_color = color
	_look.emission = color
	_look.emission_energy_multiplier = GLOW[state]
	_look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS if color.a < 1.0 else BaseMaterial3D.TRANSPARENCY_DISABLED
	$Light.light_color = color
	$Light.light_energy = LIGHT[state]

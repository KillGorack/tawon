class_name Hearth
extends Node3D
## The fire at home: standing close to it heals fast (game.gd). Its light flickers.

const COLOR := Color(1, 0.55, 0.2)
const REACH := 2.8  # metres: two tiles
const LIGHT_ENERGY := 2.0
const FLICKER := 0.35  # how much of the light comes and goes
const FLICKER_SPEED := 9.0

@onready var _light: OmniLight3D = $Light

var _noise := FastNoiseLite.new()
var _time := 0.0

func _ready() -> void:
	_noise.frequency = 0.2
	_light.light_color = COLOR

func _process(delta: float) -> void:
	_time += delta * FLICKER_SPEED
	_light.light_energy = LIGHT_ENERGY * (1.0 + _noise.get_noise_1d(_time) * FLICKER)

## Close enough to be healed
func warms(at: Vector3) -> bool:
	return position.distance_to(at) < REACH

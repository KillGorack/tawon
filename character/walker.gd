class_name Walker
extends CharacterBody3D
## Shared by everything that walks: follows a path of points, turns smoothly, can be knocked back, flashes when hit.
## Its $Model is a .glb facing +Z, with an AnimationPlayer if its limbs move.

@export var speed := 3.6       # m/s
@export var turn_rate := 14.0  # higher turns faster

const WASH := preload("res://character/wash.gdshader")
const ARRIVE_DISTANCE := 0.15
const PUSH_DECAY := 24.0  # how fast a knockback dies out, m/s per second
const BLEND := 0.12       # seconds to blend from one clip into the next

@onready var model: Node3D = $Model
@onready var anim: AnimationPlayer = model.get_node_or_null("AnimationPlayer")  # none on a tank
@onready var clearance: float = $Shape.shape.radius  # metres it keeps from what it walks around
@onready var meshes := model.find_children("*", "MeshInstance3D")

var facing := Vector3.BACK
var path := PackedVector3Array()
var push := Vector3.ZERO  # knockback, added on top of walking
var wash := Color.TRANSPARENT  # a thin colour over the whole model; a flash fades back to it
var _overlay := ShaderMaterial.new()
var _fading: Tween

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING  # the ground is flat: no floor needed
	_overlay.shader = WASH
	_overlay.set_shader_parameter("color", wash)
	_overlay.set_shader_parameter("edges", 1.0)
	for mesh: MeshInstance3D in meshes:
		mesh.layers |= 2  # also lit by the world's actor lights
		mesh.material_overlay = _overlay

## Goes on with a clip, or blends into it, at `pace` times its own speed. Can be called every frame: AnimationPlayer.play()
## can't, each call stacks up another blend to work out.
func animate(clip: StringName, pace: float, blend := BLEND) -> void:
	if anim.current_animation != clip:
		anim.play(clip, blend)
	anim.speed_scale = pace

## Toward the next path point, dropping points already reached
func path_direction() -> Vector3:
	while not path.is_empty() and position.distance_to(path[0]) < ARRIVE_DISTANCE:
		path.remove_at(0)
	return Vector3.ZERO if path.is_empty() else position.direction_to(path[0])

## `look`: the way it faces meanwhile, if not where it is going
func walk(direction: Vector3, delta: float, look := direction) -> void:
	velocity = direction * speed + push
	push = push.move_toward(Vector3.ZERO, PUSH_DECAY * delta)
	move_and_slide()
	position.y = 0.0
	if look != Vector3.ZERO:
		facing = look.normalized()
	model.rotation.y = lerp_angle(model.rotation.y, atan2(facing.x, facing.z), 1.0 - exp(-turn_rate * delta))

## A colour over the whole model that fades away
func flash(color: Color, seconds: float) -> void:
	_overlay.set_shader_parameter("color", color)
	_overlay.set_shader_parameter("edges", 0.0)
	_fade(seconds)

func set_wash(color: Color) -> void:
	if color != wash:
		wash = color
		_fade(0.2)

func _fade(seconds: float) -> void:
	if _fading:
		_fading.kill()
	_fading = create_tween().set_parallel()
	_fading.tween_property(_overlay, "shader_parameter/color", wash, seconds)
	_fading.tween_property(_overlay, "shader_parameter/edges", 1.0, seconds)

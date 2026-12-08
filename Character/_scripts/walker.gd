class_name Walker
extends CharacterBody2D
## Shared by everything that walks: follows a path of points and picks the
## frame from an 8-direction sheet (one row per direction, east first, counter-clockwise).

@export var speed := 200.0
@export var sprite: Node2D  # Sprite2D or AnimatedSprite2D; only its `frame` is used
@export var total_angles := 8
@export var frames_per_angle := 13
@export var anim_speed := 0.09  # walk frames per pixel moved
# Standing still: these frames of the walk swapped at idle_fps, facing the last direction;
# while the sprite shows idle_animation (a real idle loop), every frame of its row in turn instead
@export var idle_frames: Array[int] = [3, 9]
@export var idle_fps := 1.5
@export var idle_animation := &""

const ARRIVE_DISTANCE := 6.0
const PUSH_DECAY := 1500.0  # how fast a knockback dies out, px/s per second

var walk_distance := 0.0
var facing := 0  # direction row in the sprite sheet
var path := PackedVector2Array()
var push := Vector2.ZERO  # knockback, added on top of walking

func follow(points: PackedVector2Array) -> void:
	path = points

# Direction toward the next path point, dropping points already reached
func path_direction() -> Vector2:
	if not path.is_empty() and position.distance_to(path[0]) < ARRIVE_DISTANCE:
		path.remove_at(0)
	return Vector2.ZERO if path.is_empty() else position.direction_to(path[0])

func walk(direction: Vector2, delta: float) -> void:
	velocity = direction * speed + push
	push = push.move_toward(Vector2.ZERO, PUSH_DECAY * delta)
	walk_distance += velocity.length() * delta
	move_and_slide()
	_update_animation(direction)

# Turn to the sheet row closest to `direction`
func face(direction: Vector2) -> void:
	facing = row_for(direction)

# The sheet row closest to `direction`
func row_for(direction: Vector2) -> int:
	var angle = fmod(atan2(-direction.y, direction.x) + TAU, TAU)
	var slice = TAU / total_angles
	return int(floor(fmod(angle + slice * 0.5, TAU) / slice)) % total_angles

# Faces the way it is walking (not the way it is pushed)
func _update_animation(direction: Vector2) -> void:
	var frame_in_row: int
	if direction != Vector2.ZERO:
		face(direction)
		frame_in_row = int(fmod(walk_distance * anim_speed, frames_per_angle))
	else:
		var tick := int(Time.get_ticks_msec() / 1000.0 * idle_fps)
		var looping: bool = idle_animation != &"" and sprite.get(&"animation") == idle_animation
		frame_in_row = tick % frames_per_angle if looping else idle_frames[tick % idle_frames.size()]
	sprite.frame = facing * frames_per_angle + frame_in_row

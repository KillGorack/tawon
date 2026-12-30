class_name Bolt
extends Node3D
## A shot that flies in a straight line and lights what it passes. Hits the first target (a monster, barrel or crate) it touches; stops at walls and
## trees; flies over water; fizzles out after RANGE.
## A Napalm bolt (burst set) does no damage itself: it bursts where it hits a monster (burst.call(position)).
## A hostile one (a tank's or scorpion's shell) is slower, hits only the player and flies over monsters.
## A piercing bolt (Cold Snap) flies on through monsters, hitting each it passes once.

const SPEED := 14.0
const RANGE := 10.0
const HOSTILE_SPEED := 7.0
const HOSTILE_COLOR := Color(1.0, 0.4, 0.15)
const SIZE := 0.1    # added to a target's radius
const REACH := 0.55  # how near a hostile one must pass the player's middle
const HEIGHT := 0.4  # metres up it flies: at the monsters' bodies, so it hits what it is seen to touch
const DROP := 4.0    # metres in which it comes down to that from the gun, at most
const BLOB := Vector3(1.3, 0.32, 1.3)  # a burning one's, of the shot's own size
const TAIL := Vector2(0.36, 1.1)
const SHARD_LENGTH := 0.75  # Cold Snap's
const COLORS := {&"physical": Color(1, 0.75, 0.45), &"frost": Color("3fa0ff"), &"fire": Color(1.0, 0.4, 0.1), &"lightning": Color("ffd630")}

static var _spike: ArrayMesh

var direction := Vector3.BACK
var damage := 1.0
var slow_percent := 0.0  # chills what it hits
var chill_seconds := 0.0
var element := &"physical"
var added := {}  # added elemental damage: {element: damage}
var burst: Callable  # Napalm: (at: Vector3) -> void, instead of hitting the monster
var pierces := false
var hit_player: Callable  # set: hostile. (from: Vector3) -> void
var world: World
var _hit := {}
var _trail: Puff  # none on a burning one
var _travelled := 0.0
var _slope := 0.0  # metres down per metre, until it is at HEIGHT
var _last := Vector3.ZERO  # where it was, on the floor

## Set the rest and add it to the tree first. `shooter`: so nothing between him and the muzzle is missed.
## `distance`: to what it is aimed at
func fire(shooter: Vector3, muzzle: Vector3, distance: float) -> void:
	_last = shooter
	position = muzzle
	_slope = maxf(0.0, muzzle.y - HEIGHT) / clampf(distance, 1.0, DROP)
	look_at(position + direction + Vector3.DOWN * _slope)
	reset_physics_interpolation()
	var color: Color = HOSTILE_COLOR if hit_player.is_valid() else COLORS[element]
	$Light.light_color = color
	var look: StandardMaterial3D = $Mesh.mesh.material.duplicate()
	look.albedo_color = color.lerp(Color.WHITE, 0.0 if hit_player.is_valid() else 0.4)
	look.emission = color
	$Mesh.material_override = look
	if burst.is_valid() or hit_player.is_valid():  # a small burning blob
		$Mesh.scale = BLOB
		FlameTail.add(self, global_basis.z, TAIL)
	elif element == &"frost":  # a shard of ice
		$Mesh.mesh = _crystal()
		$Mesh.material_override = null
		$Mesh.scale = Vector3(0.8, SHARD_LENGTH, 0.8)
		$Mesh.position.z = SHARD_LENGTH * 0.5
		_trail = Puff.trail(self, Puff.MIST, element, 0.05, 0.25)
	else:
		_trail = Puff.trail(self, Puff.STREAK, element, 0.05, 0.25)
	_sweep()

func _look() -> StringName:
	return &"fire" if hit_player.is_valid() else element

# Sparks (or splinters of ice) where it struck something
func _spark() -> void:
	Puff.burst(get_parent(), position, Puff.SHARDS if element == &"frost" else Puff.SPARKS, _look())

func _end() -> void:
	if _trail:
		_trail.end_trail()
	queue_free()

func _physics_process(delta: float) -> void:
	var step := (HOSTILE_SPEED if hit_player.is_valid() else SPEED) * delta
	position += direction * step
	if _slope > 0.0:
		position.y -= _slope * step
		if position.y <= HEIGHT:
			position.y = HEIGHT
			_slope = 0.0
			look_at(position + direction)
	_travelled += step
	_sweep()
	if _travelled > RANGE and not is_queued_for_deletion():
		_end()

# Hits or stops on whatever lies between the last spot and this one
func _sweep() -> void:
	var here := Vector3(position.x, 0, position.z)
	if hit_player.is_valid():
		var player := world.player.position
		if Geometry3D.get_closest_point_to_segment(player, _last, here).distance_to(player) < REACH:
			hit_player.call(here)
			_spark()
			_end()
			return
	for target: Node3D in get_tree().get_nodes_in_group(&"targets") if not hit_player.is_valid() else []:
		if _hit.has(target):
			continue
		var near := Geometry3D.get_closest_point_to_segment(target.position, _last, here)
		if near.distance_to(target.position) >= target.radius + SIZE:
			continue
		_hit[target] = true
		_spark()
		if burst.is_valid():
			burst.call(target.position)
		else:
			target.hit(damage, slow_percent, chill_seconds, element, added)
		if not pierces:
			_end()
			return
	if world.stops_shots(here):
		_spark()
		_end()
	_last = here

# Cold Snap's shard: six-sided, 1 m tall from its base. Made once.
static func _crystal() -> ArrayMesh:
	if _spike == null:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_smooth_group(-1)  # flat facets
		for i in 6:
			var a := Vector3(0.13, 0, 0).rotated(Vector3.UP, i * TAU / 6)
			var b := Vector3(0.13, 0, 0).rotated(Vector3.UP, (i + 1) * TAU / 6)
			var up := Vector3.UP * 0.62
			for corner: Vector3 in [a, a + up, b, b, a + up, b + up, a + up, Vector3.UP, b + up]:
				tool.add_vertex(corner)
		tool.generate_normals()
		var ice := StandardMaterial3D.new()
		ice.albedo_color = Color(0.45, 0.75, 1.0, 0.88)
		ice.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ice.roughness = 0.12
		ice.cull_mode = BaseMaterial3D.CULL_DISABLED
		ice.emission_enabled = true
		ice.emission = Color(0.08, 0.3, 0.6)
		ice.rim_enabled = true
		tool.set_material(ice)
		_spike = tool.commit()
	return _spike

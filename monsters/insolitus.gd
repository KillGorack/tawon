class_name Insolitus
extends Monster
## The boss of the arena below every so many depths (game.gd). Stalks the player slowly, wherever he is, and stops over him.
## Every STRIKE_WAIT he rears back, his head lighting up, and lets go of one of two:
## - a bolt from his head to a marked spot: where the player was as he began. Only when nothing stands between them, so the
##   pillars are cover
## - every STORM_EVERY-th time, or with the player behind cover: a storm. He fires at the sky, and it comes down as a row of
##   bolts on and ahead of the player, cover or not, while he walks on
## Below half his health he rages: his head never goes dark, he waits less, his storms are longer and his own bolt is aimed
## where the player is heading.

const REPATH_SECONDS := 0.5
const NEAR := 3.0  # metres from the player he stops at
const WALK_CLIP_SPEED := 0.85  # m/s at which the walk clip plays at normal speed: his feet don't slide
const BLEND_SLOW := 0.35  # seconds from one clip into the next: he is big
const STRIKE_WAIT := 1.6     # seconds between one strike and the next
const RAGE_WAIT := 0.7       # the same, raging
const STRIKE_RANGE := 10.0
const STRIKE_RADIUS := 1.4   # metres around the mark it hurts
const CHARGE_SECONDS := 1.0  # into the strike clip: just after his head has whipped forward (rig_insolitus.py's HIT)
const STRIKE_SECONDS := 1.65  # just under the whole clip
const STORM_EVERY := 3
const STORM_BOLTS := 7
const RAGE_BOLTS := 12
const STORM_GAP := 0.3       # seconds between its bolts
const STORM_WARNING := 0.75  # seconds each spot is marked before its bolt lands
const STORM_SPREAD := 2.0    # metres off its aim every third one lands, at most
const HEAD_GLOW := 6.0
const RAGE_GLOW := 0.12      # share of HEAD_GLOW his head keeps while he rages
const SOUND := preload("res://audio/sfx/lightning_strike.ogg")

var _repath_left := 0.0
var _strike_wait := STRIKE_WAIT
var _striking := -1.0  # seconds into a strike; below 0: not striking
var _strikes := 0
var _storming := false  # this strike is a storm
var _aim := Vector3.ZERO  # where he looks while he strikes
var _bolts := []  # on their way: {mark: StrikeMark, at: the spot, left: seconds, sky: from the sky, not his head}
var _storm_left := 0  # bolts of the storm still to come
var _storm_wait := 0.0
var _going := Vector3.ZERO  # the player's velocity, last frame
var _turning := 0.0  # how fast its direction turns, radians a second
var _head := BoneAttachment3D.new()
var _light := OmniLight3D.new()
var _glow: Array[BaseMaterial3D] = []  # his head's materials

func _ready() -> void:
	super()
	bite = [&"lightning"]
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D")[0]
	_head.bone_name = "head"
	skeleton.add_child(_head)
	_light.light_color = Bolt.COLORS[&"lightning"]
	_light.light_energy = 0.0
	_light.omni_range = 6.0
	_head.add_child(_light)
	for mesh: MeshInstance3D in meshes:
		for i in mesh.mesh.get_surface_count():
			var own := mesh.get_active_material(i) as BaseMaterial3D
			if own and own.resource_name.begins_with("Head"):
				own = own.duplicate()
				if not own.emission_enabled:
					own.emission_enabled = true
					own.emission = _light.light_color
					own.emission_energy_multiplier = 0.0
				own.set_meta(&"rest", own.emission_energy_multiplier)
				mesh.set_surface_override_material(i, own)
				_glow.append(own)

func _physics_process(delta: float) -> void:
	recover(delta)
	var going := world.player.velocity
	if going.length() > 0.5 and _going.length() > 0.5:
		_turning = lerpf(_turning, _going.signed_angle_to(going, Vector3.UP) / delta, minf(1.0, 5.0 * delta))
	else:
		_turning = 0.0
	_going = going
	_storm(delta)
	_land_bolts(delta)
	if _striking >= 0.0:
		_strike(delta)
		return
	if stunned():  # hits never stop him, only an EMP
		walk(Vector3.ZERO, delta)
		animate(&"idle", 1.0, BLEND_SLOW)
		return
	var target := world.player.position
	var distance := position.distance_to(target)
	_strike_wait -= delta
	if _strike_wait <= 0.0 and _storm_left == 0 and distance < STRIKE_RANGE:
		_strikes += 1
		_striking = 0.0
		_aim = _ahead(CHARGE_SECONDS) if _raging() else target
		_storming = _strikes % STORM_EVERY == 0 or not world.can_shoot(position, target)
		if not _storming:
			_warn(_aim, CHARGE_SECONDS, false)
		_strike(delta)
		return
	_repath_left -= delta
	if distance < NEAR:
		path.clear()
	elif _repath_left <= 0.0:
		_repath_left = REPATH_SECONDS
		path = world.path_between(position, target, clearance)
	var direction := path_direction()
	walk(direction, delta, direction if direction != Vector3.ZERO else position.direction_to(target))
	if direction != Vector3.ZERO:
		animate(&"walk", speed / WALK_CLIP_SPEED, BLEND_SLOW)
	else:
		animate(&"idle", 1.0, BLEND_SLOW)

func _strike(delta: float) -> void:
	var before := _striking
	_striking += delta
	if before < CHARGE_SECONDS:
		walk(Vector3.ZERO, delta, position.direction_to(_aim))
		_shine(minf(_striking / CHARGE_SECONDS, 1.0) ** 2)
		if _striking >= CHARGE_SECONDS and _storming:
			world.arc(_head.global_position, _head.global_position + Vector3.UP * World.SKY)
			Music.play_sfx(SOUND)
			_storm_left = RAGE_BOLTS if _raging() else STORM_BOLTS
			_storm_wait = 0.0
	else:
		walk(Vector3.ZERO, delta)
		_shine(maxf(0.0, 1.0 - (_striking - CHARGE_SECONDS) / 0.4))
	animate(&"strike", 1.0, 0.1)
	if _striking >= STRIKE_SECONDS:
		_striking = -1.0
		_strike_wait = RAGE_WAIT if _raging() else STRIKE_WAIT

# Where the player will be in `seconds` if he goes on as he does, round the bend he is on
func _ahead(seconds: float) -> Vector3:
	var turned := clampf(_turning * seconds, -PI / 2, PI / 2)
	return world.player.position + world.player.velocity.rotated(Vector3.UP, turned / 2.0) * seconds

func _raging() -> bool:
	return alive() and health < max_health / 2.0

# Marks the storm's next spot: by turns where the player is, where he is heading, and somewhere near that
func _storm(delta: float) -> void:
	_storm_wait -= delta
	if _storm_left == 0 or _storm_wait > 0.0:
		return
	var at := world.player.position
	if _storm_left % 3 != 1:
		at = _ahead(STORM_WARNING)
	if _storm_left % 3 == 2:
		at += Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * randf_range(0.5, STORM_SPREAD)
	_storm_left -= 1
	_storm_wait = STORM_GAP
	_warn(at, STORM_WARNING, true)

func _warn(at: Vector3, seconds: float, sky: bool) -> void:
	_bolts.append({mark = world.mark_strike(at, STRIKE_RADIUS, seconds), at = Vector3(at.x, 0, at.z), left = seconds, sky = sky})

func _land_bolts(delta: float) -> void:
	for bolt: Dictionary in _bolts.duplicate():
		bolt.left -= delta
		if bolt.left > 0.0:
			continue
		_bolts.erase(bolt)
		world.arc(bolt.at + Vector3.UP * World.SKY if bolt.sky else _head.global_position, bolt.at)
		FloorMark.leave(get_parent(), bolt.at, STRIKE_RADIUS, &"lightning")
		Music.play_sfx(SOUND)
		if bolt.at.distance_to(world.player.position) < STRIKE_RADIUS:
			bit.emit(bolt.at)

# 0 to 1: how brightly his head burns
func _shine(amount: float) -> void:
	amount = maxf(amount, RAGE_GLOW if _raging() else 0.0)
	_light.light_energy = HEAD_GLOW * amount
	for look in _glow:
		look.emission_energy_multiplier = look.get_meta(&"rest") + HEAD_GLOW * amount

func _die() -> void:
	for bolt: Dictionary in _bolts:
		if is_instance_valid(bolt.mark):
			bolt.mark.queue_free()
	_shine(0.0)
	super()

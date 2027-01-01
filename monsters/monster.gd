class_name Monster
extends Walker
## Shared by every enemy: health, hits (which can chill: slow it for a while), a moment's stun after each, dying (drop
## loot, fade out). Its grade and skin (set before it enters the tree; world.gd rolls them) change its numbers, size,
## colours, loot and name. It needs a $HealthBar and a $LootDrop.

signal died
signal damaged(amount: float)  # health it lost to a hit, for the player's life steal (its grade can lower it)
signal bit(from: Vector3)

@export var display_name := ""
@export var xp_multiplier := 1  # times Stats.XP_MONSTER when it dies
@export var hit_stun := 0.2     # seconds it can't move or attack after a hit (its grade shortens it)
@export var brightest := 0.5    # how light its own colours get (0 to 1): a skin's lightest goes there, so too high makes skins dark
@export var middle := 0.35      # metres up: where it is aimed at
@export var seen := AABB(Vector3(-1.5, 0, -1.5), Vector3(3, 2, 3))  # animated only while this much around it is on the screen
@export var radius := 0.6       # metres from its middle a shot still hits: its body and most of its legs
@export var extra_loot: LootTable  # what only its kind drops, rolled once more when it dies; empty = none

# Elements a monster can be (almost) immune to, each with its line under the name and its colour.
# An immune monster takes IMMUNE_DAMAGE of that element's damage (a frost-immune one isn't chilled)
# and drops IMMUNE_LOOT_ROLLS more loot per immunity
const IMMUNITIES := {
	&"physical": ["Physical immune", Color(0.65, 0.65, 0.65)],
	&"frost": ["Frost immune", Color("3fa0ff")],
	&"fire": ["Fire immune", Color("ff3b2f")],
	&"lightning": ["Lightning immune", Color("ffd630")],
}
const IMMUNE_DAMAGE := 0.2
const IMMUNE_LOOT_ROLLS := 2
const CHILLED := Color(0.3, 0.65, 1.0, 0.4)
const SHOCKED := Color(1.0, 0.85, 0.2, 0.4)
const BURNING := Color(1.0, 0.35, 0.05, 0.45)
const LEAST_SHOCK := 0.33  # the share of an EMP's stun even the toughest grade takes
const BURN_TICK := 0.5  # seconds
const TINT_STRENGTH := 0.18  # of a grade's tint over the whole model
const AURA_RANGE := 4.0      # metres, times the grade's aura_size
const FADE_SECONDS := 0.5

@onready var health_bar: HealthBar = $HealthBar

@export var muzzle := Vector3.ZERO  # where its shells leave it, facing +Z (only those that shoot)

var world: World
var grade: MonsterGrade
var skin: MonsterSkin  # empty = its own colours
var immune: Array[StringName] = []  # keys of IMMUNITIES
var bite: Array[StringName] = []  # elements its bite is split between, evenly: its immunities, a minion its boss's; empty = physical
var pack := []  # its pack (some may be freed by now), boss first, itself included; empty = on its own
var speed_scale := 1.0  # times its own speed (depth, a Depth Map's Frenzied)
var blasted := false  # dying of a charged weapon: adds nothing to the next charge
var health := 3.0
var max_health := 3.0
var _own_speed := 0.0
var _own_wash := Color.TRANSPARENT
var _chill_left := 0.0
var _slow := 0.0  # 0..1 while chilled
var _stun_left := 0.0
var _shock_left := 0.0  # stunned by an EMP: hits don't shorten it
var _burn_left := 0.0
var _burn_damage := 0.0  # a tick
var _burn_wait := 0.0

func _ready() -> void:
	health *= grade.health
	max_health = health
	xp_multiplier *= grade.xp
	middle *= grade.size
	radius *= grade.size
	if grade.tint != Color.WHITE:
		var strongest := maxf(grade.tint.r, maxf(grade.tint.g, grade.tint.b))
		_own_wash = Color(grade.tint.r / strongest, grade.tint.g / strongest, grade.tint.b / strongest, TINT_STRENGTH)
		wash = _own_wash
	super()
	_own_speed = speed * speed_scale
	model.scale *= grade.size
	if anim:
		var enabler := VisibleOnScreenEnabler3D.new()
		enabler.aabb = seen
		enabler.enable_node_path = ^"../Model/AnimationPlayer"
		add_child(enabler)
	health_bar.height *= grade.size
	health_bar.title = display_name
	health_bar.title_color = grade.name_color
	health_bar.title_glows = grade.name_glows
	health_bar.rank = grade.xp
	for element in immune:
		health_bar.tags.append(IMMUNITIES[element])
	if skin:
		for mesh: MeshInstance3D in meshes:
			for i in mesh.mesh.get_surface_count():
				var own := mesh.get_active_material(i) as BaseMaterial3D
				if own and not own.emission_enabled:  # wings and lights keep their own look
					mesh.set_surface_override_material(i, skin.make_material(own, brightest))
	if grade.aura_size > 0.0:
		var aura := OmniLight3D.new()
		aura.light_color = grade.aura_color
		aura.light_energy = 2.5
		aura.omni_range = AURA_RANGE * grade.aura_size
		aura.position.y = middle * 2.0
		add_child(aura)

func alive() -> bool:
	return health > 0.0

## Its level: the depth, more for a big grade (the level of the parts it drops)
func level() -> int:
	return Stats.world_depth() + grade.item_level_bonus

## Damage of an element plus any added elemental damage ({element: damage}), each cut by an immunity to it (and maybe a
## chill: slow_percent of its speed for chill_seconds); dies at 0 health
func hit(damage: float, slow_percent := 0.0, chill_seconds := 0.0, element := &"physical", added := {}) -> void:
	if not alive():
		return
	if element in immune:
		damage *= IMMUNE_DAMAGE
		if element == &"frost":
			slow_percent = 0.0
	for extra: StringName in added:
		damage += added[extra] * (IMMUNE_DAMAGE if extra in immune else 1.0)
	damaged.emit(minf(damage, health) * grade.life_steal)
	health -= damage
	health_bar.fraction = health / max_health
	_stun_left = hit_stun * grade.hit_stun
	if slow_percent > 0.0 and (_chill_left <= 0.0 or slow_percent / 100.0 >= _slow):  # a weaker chill leaves a stronger one be
		_slow = clampf(slow_percent, 0.0, Stats.MAX_CHILL_SLOW) / 100.0
		_chill_left = chill_seconds
	flash(Color(1, 1, 1, 0.7), 0.2)
	if not alive():
		_die()

## Each element's part of a charged weapon ({element: damage}) and its effect, less for a smaller part (ChargeSettings).
## The elements it is immune to do IMMUNE_DAMAGE and no effect
func blast(damages: Dictionary) -> void:
	var total: float = damages.values().reduce(func(a, b): return a + b)
	for element: StringName in damages:
		var charge: ChargeSettings = Stats.charges.get(element)
		if charge and not element in immune:
			var share: float = damages[element] / total
			_shock_left = maxf(_shock_left, charge.stun_seconds * share * maxf(grade.hit_stun, LEAST_SHOCK))
			if charge.burn_share > 0.0:
				_burn_left = charge.burn_seconds
				_burn_wait = BURN_TICK
				_burn_damage = damages[element] * charge.burn_share * BURN_TICK / charge.burn_seconds
			if charge.slow_percent > 0.0:
				_slow = minf(charge.slow_percent, Stats.MAX_CHILL_SLOW) / 100.0
				_chill_left = charge.slow_seconds * share
	hit(0.0, 0.0, 0.0, &"physical", damages)

func _burn(delta: float) -> void:
	if _burn_left <= 0.0:
		return
	_burn_left -= delta
	_burn_wait -= delta
	if _burn_wait <= 0.0:
		_burn_wait += BURN_TICK
		hit(_burn_damage, 0.0, 0.0, &"fire")

## Counts down a chill, a stun and a burn. Call every physics frame.
func recover(delta: float) -> void:
	_burn(delta)
	_stun_left -= delta
	_shock_left -= delta
	_chill_left -= delta
	speed = _own_speed * (1.0 - _slow if _chill_left > 0.0 else 1.0)
	if _shock_left > 0.0:
		set_wash(SHOCKED)
	elif _burn_left > 0.0:
		set_wash(BURNING)
	else:
		set_wash(CHILLED if _chill_left > 0.0 else _own_wash)

func stunned() -> bool:
	return _stun_left > 0.0 or _shock_left > 0.0

func _die() -> void:
	died.emit()
	for i in grade.loot_rolls + IMMUNE_LOOT_ROLLS * immune.size():
		if i == 0:  # the one chance of a body part comes with the first roll
			$LootDrop.drop(null, 0.0, grade.part_chance, grade.item_level_bonus, grade.procured_chance)
		else:
			$LootDrop.drop()
	if extra_loot:
		$LootDrop.drop(extra_loot)
	if skin and skin.extra_loot:
		$LootDrop.drop(skin.extra_loot)
	remove_from_group(&"monsters")
	remove_from_group(&"targets")
	set_physics_process(false)
	collision_layer = 0
	health_bar.hide()
	if anim:
		anim.pause()
	var tween := create_tween().set_parallel()
	tween.tween_property(model, "scale:y", model.scale.y * 0.3, FADE_SECONDS).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	for mesh: MeshInstance3D in meshes:
		tween.tween_property(mesh, "transparency", 1.0, FADE_SECONDS)
	tween.chain().tween_callback(queue_free)

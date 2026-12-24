class_name Monster
extends Walker
## Shared by every enemy: health, hits (which can chill: slow it for a while), a hit flash, and
## hit stun (a moment frozen after each hit), dying (drop loot, fade out). `look` is what flashes and tints; empty = the walking sprite.
## Its grade and skin (set before it enters the tree; the roller in world.gd picks them) change its
## numbers, size, colours, loot and name colour.

signal died
signal damaged(amount: float)  # health it lost to a hit (the player's life steal)

@export var display_name := ""  # shown over its health bar
@export var look: CanvasItem
@export var xp_multiplier := 1  # times Stats.XP_MONSTER when it dies
@export var hit_stun := 0.2  # seconds it can't move or attack after a hit (its grade shortens it)
@export var sheet_brightest := 0.17  # its sheet's brightest pixel (near enough), so a skin covers its whole range

@onready var health_bar = $HealthBar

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
const CHILL_TINT := Color(1.2, 1.8, 3.0)  # pushed over 1 so dark monsters read icy blue
const GLOW := preload("res://Graphics/glow.tres")
const SHOW_NUMBERS := false  # TEMPORARY (balancing): life, bite damage and speed over the name

var grade: MonsterGrade  # empty = as it comes
var skin: MonsterSkin    # empty = its own colours
var immune: Array[StringName] = []  # keys of IMMUNITIES (set before it enters the tree)
var bite: Array[StringName] = []  # elements its bite (or shell) is split between, evenly: its immunities, a minion its boss's; empty = physical

var health := 3.0
var max_health := 3.0
var base_tint := Color.WHITE
var player: Player
var find_path: Callable  # (from: Vector2, to: Vector2) -> PackedVector2Array
var random_cell_near: Callable  # (pos: Vector2, cells: int) -> Vector2
var speed_scale := 1.0  # times its own speed (a Depth Map's Frenzied); set before it enters the tree
var _base_speed := 0.0
var _chill_until := 0
var _slow := 0.0  # 0..1 while chilled
var _stun_until := 0

# Subclasses set health and speed first, then call super()
func _ready() -> void:
	if not look:
		look = sprite
	if grade:
		_apply_grade()
	if skin:
		look.material = skin.make_material(sheet_brightest)  # a look made of several sprites passes it on (use_parent_material)
	_base_speed = speed * speed_scale
	max_health = health
	health_bar.title = display_name
	for element in immune:
		health_bar.tags.append(IMMUNITIES[element])
	_show_numbers()

# TEMPORARY (balancing): its numbers over its name (SHOW_NUMBERS); the bite before the player's resistance
func _show_numbers() -> void:
	if not SHOW_NUMBERS:
		return
	var damage: float = DifficultyRamp.current().damage(Stats.world_depth()) * MapMod.product(Stats.map_mods, &"monster_damage")
	health_bar.debug_line = "Life %d/%d  Bite %d  Speed %d (x%.2f)" % [ceili(health), ceili(max_health), roundi(damage), roundi(_base_speed), speed_scale]
	health_bar.queue_redraw()

# Damage of an element plus any added elemental damage ({element: damage}), each cut by an immunity to
# it (and maybe a chill: slow_percent of its speed for chill_seconds); dies at 0 health
func hit(damage: float, slow_percent := 0.0, chill_seconds := 0.0, element := &"physical", added := {}) -> void:
	if not is_physics_processing():
		return
	if element in immune:
		damage *= IMMUNE_DAMAGE
		if element == &"frost":
			slow_percent = 0.0
	for extra in added:
		damage += added[extra] * (IMMUNE_DAMAGE if extra in immune else 1.0)
	damaged.emit(minf(damage, health))
	health -= damage
	health_bar.set_fraction(health / max_health)
	_show_numbers()
	_stun_until = Time.get_ticks_msec() + int(hit_stun * (grade.hit_stun if grade else 1.0) * 1000)
	if slow_percent > 0.0:
		_slow = clampf(slow_percent, 0.0, Stats.MAX_CHILL_SLOW) / 100.0
		_chill_until = Time.get_ticks_msec() + int(chill_seconds * 1000)
	if health <= 0.0:
		die()
		return
	look.modulate = Color(2, 2, 2)  # hit flash; update_chill() settles it back

# Out of health: drop loot, stop, fade out, gone
func die() -> void:
	if not is_physics_processing():  # already dying (two bolts in one frame)
		return
	died.emit()
	_drop_loot()
	set_physics_process(false)
	collision_layer = 0
	_stop()
	health_bar.hide()
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.4)
	tween.tween_callback(queue_free)

# Its level: the depth, more for a big grade (the level of the parts it drops)
func level() -> int:
	return Stats.world_depth() + (grade.item_level_bonus if grade else 0)

func _apply_grade() -> void:
	health *= grade.health
	xp_multiplier *= grade.xp
	look.scale *= grade.size
	look.position *= grade.size
	health_bar.position *= grade.size
	base_tint *= grade.tint
	health_bar.title_color = grade.name_color
	health_bar.title_glows = grade.name_glows
	if grade.aura_size > 0.0:
		var aura := PointLight2D.new()
		aura.texture = GLOW
		aura.color = grade.aura_color
		aura.texture_scale = grade.aura_size * grade.size
		aura.position = sprite.position
		add_child(aura)

# Still reeling from a hit: no moving (a knockback still pushes it) and no attacking
func stunned() -> bool:
	return Time.get_ticks_msec() < _stun_until

func _drop_loot() -> void:
	for i in (grade.loot_rolls if grade else 1) + IMMUNE_LOOT_ROLLS * immune.size():
		if i == 0 and grade:  # the one chance of a body part comes with the first roll
			$LootDrop.drop(null, 0.0, grade.part_chance, grade.item_level_bonus, grade.procured_chance)
		else:
			$LootDrop.drop()
	if skin and skin.extra_loot:
		$LootDrop.drop(skin.extra_loot)

# Turn off anything that still reaches the player while it fades out
func _stop() -> void:
	pass

# Slowed while chilled; the tint eases back from a hit flash. Call every physics frame.
func update_chill(delta: float) -> void:
	var chilled := Time.get_ticks_msec() < _chill_until
	speed = _base_speed * (1.0 - _slow if chilled else 1.0)
	look.modulate = look.modulate.lerp(CHILL_TINT if chilled else base_tint, 10.0 * delta)

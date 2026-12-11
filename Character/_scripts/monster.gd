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

@onready var health_bar = $HealthBar

const CHILL_TINT := Color(1.2, 1.8, 3.0)  # pushed over 1 so dark monsters read icy blue
const GLOW := preload("res://Grapics/glow.tres")

var grade: MonsterGrade  # empty = as it comes
var skin: MonsterSkin    # empty = its own colours

var health := 3.0
var max_health := 3.0
var base_tint := Color.WHITE
var player: Player
var find_path: Callable  # (from: Vector2, to: Vector2) -> PackedVector2Array
var random_cell_near: Callable  # (pos: Vector2, cells: int) -> Vector2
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
		sprite.material = skin.make_material()
	_base_speed = speed
	max_health = health
	health_bar.title = display_name

# Damage (and maybe a chill: slow_percent of its speed for chill_seconds); dies at 0 health
func hit(damage: float, slow_percent := 0.0, chill_seconds := 0.0) -> void:
	if not is_physics_processing():
		return
	damaged.emit(minf(damage, health))
	health -= damage
	health_bar.set_fraction(health / max_health)
	_stun_until = Time.get_ticks_msec() + int(hit_stun * (grade.hit_stun if grade else 1.0) * 1000)
	if slow_percent > 0.0:
		_slow = clampf(slow_percent / 100.0, 0.0, 0.9)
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

func _apply_grade() -> void:
	health *= grade.health
	xp_multiplier *= grade.xp
	sprite.scale *= grade.size
	sprite.position *= grade.size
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
	for i in (grade.loot_rolls if grade else 1):
		if i == 0 and grade:  # the one chance of a body part comes with the first roll
			$LootDrop.drop(null, 0.0, grade.part_chance, grade.item_level_bonus)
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

extends StaticBody2D
## A treasure chest. interact() (the player clicked it and walked up) plays the lid animation, then
## drops its loot. Only once. A `locked` chest needs a key (used up when it opens) and then drops
## KEY_BONUS more loot; until then a key spins above it.

signal refused  # clicked while locked, with no key
signal unlocked  # a key was used on it

const KEY_ITEM := &"key"
const KEY_BONUS := 0.5  # each item dropped gets this chance of a second copy
const PART_CHANCE := 0.01  # of a body part (at the depth's item level)
const KEY_SPIN_FPS := 10.0
const KEY_SIGN_Y := -112.0  # the spinning key, over the lid
const GLOW := preload("res://Graphics/glow.tres")

@export var open_seconds := 0.6
@export var open_sound: AudioStream

@onready var sprite: Sprite2D = $Sprite2D
@onready var loot_drop: LootDrop = $LootDrop

var locked := false  # set before it enters the tree
var _is_open := false
var _key_sign: Sprite2D

func _ready() -> void:
	if locked:
		var key := Inventory.get_item(KEY_ITEM)
		_key_sign = Sprite2D.new()
		_key_sign.texture = key.texture
		_key_sign.hframes = key.columns
		_key_sign.vframes = key.rows
		_key_sign.frame = key.row * key.columns
		_key_sign.scale = Vector2(0.45, 0.45)
		_key_sign.position = Vector2(0, KEY_SIGN_Y)
		_key_sign.z_index = 1  # never hidden behind what stands in front
		add_child(_key_sign)
		var glow := PointLight2D.new()  # lights the lid and the floor around it
		glow.texture = GLOW
		glow.color = key.light_color
		glow.energy = 1.5
		glow.texture_scale = 0.6 / _key_sign.scale.x  # a child of the key: undo its scale
		_key_sign.add_child(glow)

func _process(_delta: float) -> void:
	if _key_sign:
		var key := Inventory.get_item(KEY_ITEM)
		_key_sign.frame = key.row * key.columns + int(Time.get_ticks_msec() / 1000.0 * KEY_SPIN_FPS) % key.columns

# Which way its lid opens, on screen: the sheet's top row opens down-left, its bottom row up-right;
# flipped, the other side (down-right, up-left)
func face(opens_up: bool, flipped: bool) -> void:
	sprite.frame = sprite.hframes if opens_up else 0
	sprite.flip_h = flipped

func can_interact() -> bool:
	return not _is_open

# Whether clicking it can open it (a locked one needs a key)
func can_open() -> bool:
	return not locked or Inventory.belt_count(Inventory.get_item(KEY_ITEM)) > 0

func interact() -> void:
	if _is_open:
		return
	var bonus := 0.0
	if locked:
		if not Inventory.spend_from_belt(Inventory.get_item(KEY_ITEM)):
			refused.emit()
			var shake := create_tween()  # rattle the lid
			for x in [-4.0, 4.0, -3.0, 0.0]:
				shake.tween_property(sprite, "offset:x", x, 0.05)
			return
		locked = false
		bonus = KEY_BONUS
		_key_sign.queue_free()
		_key_sign = null
		unlocked.emit()
	_is_open = true
	Music.play_sfx(open_sound)
	var tween := create_tween()
	tween.tween_property(sprite, "frame", sprite.frame_coords.y * sprite.hframes + sprite.hframes - 1, open_seconds)
	tween.tween_callback(loot_drop.drop.bind(null, bonus, PART_CHANCE))

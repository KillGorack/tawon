class_name Chest
extends Stash
## A treasure chest in the worlds. interact() opens the lid, for good, and drops its loot. A `locked` one needs a key
## (used up when it opens) and then drops KEY_BONUS more; until then a key spins above it. A `sealed` one (Insolitus's) opens
## for nobody until unseal().

signal refused   # clicked while sealed, or locked with no key
signal unlocked  # a key was used on it

const KEY_ITEM := &"key"
const KEY_BONUS := 0.5     # each item dropped gets this chance of a second copy
const KEY_SIZE := 0.7        # metres tall
const KEY_TURN := 2.2        # radians per second
const RATTLE := deg_to_rad(6.0)

@export var part_chance := 0.01  # of a body part
@export var level_bonus := 0  # levels above the depth's its item level is

@onready var _key: Node3D = $Key

var locked := false  # set before it enters the tree
var sealed := false

func _ready() -> void:
	_key.visible = locked
	if locked:
		var key := Inventory.get_item(KEY_ITEM)
		_key.add_child(key.new_model(KEY_SIZE))
		$Key/Light.light_color = key.light_color

func _process(delta: float) -> void:
	_key.rotate_y(KEY_TURN * delta)

func can_open() -> bool:
	return not sealed and (not locked or Inventory.belt_count(Inventory.get_item(KEY_ITEM)) > 0)

func interact() -> void:
	var bonus := 0.0
	if sealed:
		_refuse()
		return
	if locked:
		if not Inventory.spend_from_belt(Inventory.get_item(KEY_ITEM)):
			_refuse()
			return
		locked = false
		bonus = KEY_BONUS
		_key.hide()
		unlocked.emit()
	super()
	create_tween().tween_callback($LootDrop.drop.bind(null, bonus, part_chance, level_bonus)).set_delay(LID_SECONDS)

func unseal() -> void:
	sealed = false
	Puff.burst(get_parent(), position + Vector3.UP * middle, Puff.SPARKS, &"lightning", 0.7)

func _refuse() -> void:
	refused.emit()
	var rattle := create_tween()
	for angle in [RATTLE, 0.0, RATTLE, 0.0]:
		rattle.tween_property(lid, "rotation:z", angle, 0.05)

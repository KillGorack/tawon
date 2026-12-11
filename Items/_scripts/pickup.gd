extends Area2D
## An item lying on the floor, spinning. Set `item` before adding it to the tree.
## pop_to() hops it in an arc to a spot on the floor; it can be picked up once it lands.
## Once landed, it slides to the player when they come close. Stays put if the bag is full of it.

signal collected(item: ItemData, item_level: int)

const SPIN_FPS := 20.0
const SIZE := 36.0  # on-screen height in px, whatever the sheet's cell size
const MAGNET_SPEED := 450.0
@export var hop_height := 60.0
@export var hop_seconds := 0.5

@onready var sprite: Sprite2D = $Sprite2D
@onready var light: PointLight2D = $PointLight2D

var item: ItemData
var item_level := 1  # a body part's, rolled when it is picked up (Inventory.add)
var player: Node2D  # the robot of the world this lies in (set by the world)
var _spin_dir := 1
var _spin_offset := 0

func _ready() -> void:
	sprite.texture = item.texture
	sprite.hframes = item.columns
	sprite.vframes = item.rows
	sprite.scale = Vector2.ONE * SIZE / item.cell_size().y
	light.color = item.light_color
	light.enabled = item.light_color.a > 0.0
	_spin_dir = [-1, 1].pick_random()
	_spin_offset = randi() % item.columns

func _process(_delta: float) -> void:
	var spin := int(Time.get_ticks_msec() / 1000.0 * SPIN_FPS) * _spin_dir + _spin_offset
	sprite.frame = item.row * sprite.hframes + posmod(spin, sprite.hframes)

func _physics_process(delta: float) -> void:
	if monitoring and player and position.distance_to(player.position) < Stats.value(&"magnet_range") and Inventory.can_carry(item):
		position = position.move_toward(player.position, MAGNET_SPEED * delta)

func pop_to(target: Vector2) -> void:
	monitoring = false
	var rest_y := sprite.position.y
	var tween := create_tween()
	tween.tween_property(self, "position", target, hop_seconds)
	tween.parallel().tween_property(sprite, "position:y", rest_y - hop_height, hop_seconds / 2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.parallel().tween_property(sprite, "position:y", rest_y, hop_seconds / 2).set_delay(hop_seconds / 2).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(func(): monitoring = true)

func _on_body_entered(body: Node2D) -> void:
	if body is Player and Inventory.can_carry(item):
		collected.emit(item, item_level)
		queue_free()

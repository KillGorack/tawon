class_name Pickup
extends Interactable
## An item lying on the floor. Set `item` before adding it to the tree. A body part is the part itself, turning in its
## colour; anything else is its 3D model, if it has one, or its spinning picture. An `amount` of coins lies still, as one pile.
## hop_to() throws it in an arc to a spot on the floor; it can be picked up once it lands. Coins hop onto a pile of their
## kind near that spot, if there is one, and it grows.
## Once landed, it slides to the player when he comes close. Stays put if the bag is full of it, or if the loot filter
## skips it (Inventory.picks_up): then it is clicked to be picked up.

signal collected(item: ItemData, item_level: int, rolls: Dictionary, amount: int)

const SPIN_FPS := 20.0
const TURN_SPEED := 1.6   # radians per second, a body part's or a 3D model's
const SIZE := 0.56        # metres tall, a picture
const MODEL_SIZE := 0.45  # a 3D model's: as tall as the thing in a picture
const COIN_SIZE := 0.28   # a single coin's (an item with a pile_texture): about as big as those in a pile
const PILE_SIZE := 0.8
const PILE_LIFT := Vector3.ONE * 0.25  # straight toward the camera: it looks to lie on the floor, but isn't cut off by it
const PILE_CENTRE := 8.0  # px the pile's middle on the floor is below the picture's middle
const PILE_AMOUNTS: Array[int] = [2, 5, 11]  # the fewest in a small, a medium and a large pile (ItemData.pile_texture)
const PILE_REACH := 1.4   # a coin joins a pile this near: a cell
const HOP_HEIGHT := 1.0
const HOP_SECONDS := 0.5
const MAGNET_SPEED := 7.0
const TAKE_RANGE := 0.5
const LET_GO := 0.6       # further than the magnet reaches he must walk before a dropped item can come back
const PARTS := preload("res://items/parts.glb")  # posed and sized in Blender: _dev/export_parts.py
const BEAM_SHADER := preload("res://items/shaders/loot_beam.gdshader")
const BEAM := Vector2(0.3, 6.5)  # a Bespoke part's beam of light, metres
const BEAM_BACK := Vector3(-0.35, 0, -0.35)  # behind the item, away from the camera, so it never covers it
const POOL := 1.9         # across, the glow on the floor where the beam lands
const PROCURED_BEAM := 2.2  # a Procured part's: this much wider and its pool bigger, brighter, up past the top of the screen
const PROCURED_BEAM_HEIGHT := 20.0

@onready var _holder: Node3D = $Holder
@onready var _picture: Sprite3D = $Holder/Picture

var item: ItemData
var amount := 1  # more than one: only an item with a pile_texture
var item_level := 1  # a body part's
var rolls := {}  # a body part's grade and stats, a map's depth: rolled as it drops, kept when picked up
var player: Player
var for_quest := false  # a thing a quest asks for: it goes to the quest (Quests.find), and is gone once no more are needed
var held_off := false  # dropped by the player: not picked up again until he has walked out of range once
var _landed := false
var _spot := Vector3.ZERO  # where it lies, or will once it lands
var _spin_dir: int = [-1, 1].pick_random()
var _spin_offset := randi()

func _ready() -> void:
	_spot = position
	if item.keeps_rolls() and rolls.is_empty():  # a Procured part comes with its own
		rolls = Inventory.new_rolls(item, item_level)
	var light_color := item.light_color
	if item is PartData and Body.PARTS.has(StringName(item.part)):
		_show_part()
		light_color = Color(Body.color_of(rolls), 1.0) if Body.color_of(rolls).a > 0.0 else Color(1, 0.85, 0.65)
	elif item.model:
		_picture.hide()
		_holder.add_child(item.new_model(MODEL_SIZE))
	else:
		_show_picture()
	if item.pile_texture:
		add_to_group(&"coins")
	$Light.visible = light_color.a > 0.0
	$Light.light_color = light_color
	if for_quest:
		Quests.changed.connect(func(): if not Quests.wants(item): queue_free())
	if item.beams or for_quest or Inventory.glow(rolls).a > 0.0:  # a rare find; a Bespoke or Procured part
		add_beam()

func _show_part() -> void:
	_picture.hide()
	var all := PARTS.instantiate()
	var look: MeshInstance3D = all.get_node(item.part)
	look.owner = null
	all.remove_child(look)
	all.free()
	Body.paint([look], Body.color_of(rolls))
	_holder.add_child(look)

func _show_picture() -> void:
	if amount > 1:
		_picture.texture = item.pile_texture
		_picture.hframes = PILE_AMOUNTS.size()
		_picture.vframes = 1
		_picture.frame = PILE_AMOUNTS.filter(func(least): return amount >= least).size() - 1
		_size_picture(PILE_SIZE)
		_holder.position = PILE_LIFT
		_picture.offset.y = PILE_CENTRE
		_picture.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # the picture stands up: its shadow would fall beside it
	elif item.ground_texture:  # a different look lying on the floor
		_picture.texture = item.ground_texture
		_size_picture(SIZE)
	else:
		_picture.texture = item.texture
		_picture.hframes = item.columns
		_picture.vframes = item.rows
		_size_picture(COIN_SIZE if item.pile_texture else SIZE)
		if item.pile_texture:  # perhaps the last coin of a pile
			_holder.position = Vector3.UP * COIN_SIZE / 2
			_picture.offset.y = 0.0
			_picture.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

func _size_picture(metres: float) -> void:
	_picture.pixel_size = metres * _picture.vframes / _picture.texture.get_height()

# A beam of light up from it, fading in: a part's in its colour (Procured: its grade colour), another item's in its
# light_color (gold without one)
func add_beam() -> void:
	var color := Inventory.tint(rolls) if item is PartData else item.light_color
	var big := Inventory.procured(rolls) != null
	if big:
		color = Inventory.grade_color(rolls)
	var beam := QuadMesh.new()
	beam.size = Vector2(BEAM.x * PROCURED_BEAM, PROCURED_BEAM_HEIGHT) if big else BEAM
	beam.center_offset.y = beam.size.y / 2
	var pool := PlaneMesh.new()
	pool.size = Vector2.ONE * POOL * (PROCURED_BEAM if big else 1.0)
	for mesh: PrimitiveMesh in [beam, pool]:
		var look := ShaderMaterial.new()
		look.shader = BEAM_SHADER
		look.set_shader_parameter("beam_color", Color(color, 1.0) if color.a > 0.0 else Color(1.0, 0.78, 0.25))
		look.set_shader_parameter("pool", mesh == pool)
		look.set_shader_parameter("shown", 0.0)
		if big:
			look.set_shader_parameter("fade", 0.08)
			look.set_shader_parameter("strength", 0.6)
			look.set_shader_parameter("foot", 0.975)
		mesh.material = look
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mesh == beam:
			node.rotation.y = PI / 4  # square to the camera
			node.position = BEAM_BACK
		else:
			node.position.y = 0.04
		add_child(node)
		create_tween().tween_property(look, "shader_parameter/shown", 1.0, 0.8)

func _process(delta: float) -> void:
	if not _picture.visible:
		_holder.rotate_y(TURN_SPEED * delta)
	elif amount == 1 and not item.ground_texture:
		var spin := int(Time.get_ticks_msec() / 1000.0 * SPIN_FPS) * _spin_dir + _spin_offset
		_picture.frame = item.row * item.columns + posmod(spin, item.columns)

func _physics_process(delta: float) -> void:
	var reach := Stats.value(&"magnet_range") / World.PX
	var distance := position.distance_to(player.position)
	if held_off:
		held_off = distance < reach + LET_GO
	elif _landed and (for_quest or (Inventory.picks_up(item) and Inventory.can_carry(item))):
		if distance < TAKE_RANGE:
			_collect()
		elif distance < reach:
			position = position.move_toward(player.position, MAGNET_SPEED * delta)
			_spot = position

func hop_to(spot: Vector3) -> void:
	_landed = false
	var near := _pile_near(spot, false)
	_spot = near._spot if near else spot
	var rest := _holder.position.y
	var tween := create_tween()
	tween.tween_property(self, "position", _spot, HOP_SECONDS)
	tween.parallel().tween_property(_holder, "position:y", rest + HOP_HEIGHT, HOP_SECONDS / 2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.parallel().tween_property(_holder, "position:y", rest, HOP_SECONDS / 2).set_delay(HOP_SECONDS / 2).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(land)

func land() -> void:
	var pile := _pile_near(position, true)
	if pile:
		pile.amount += amount
		pile._show_picture()
		queue_free()
	else:
		_landed = true

# The nearest coins of its kind within reach of `at` (`landed`: not ones still in the air); null if none
func _pile_near(at: Vector3, landed: bool) -> Pickup:
	var best: Pickup = null
	var nearest := PILE_REACH
	if item.pile_texture == null or held_off:
		return null
	for other: Pickup in get_tree().get_nodes_in_group(&"coins"):
		if other == self or other.item != item or other.held_off or other.is_queued_for_deletion() or (landed and not other._landed):
			continue
		if other._spot.distance_to(at) < nearest:
			best = other
			nearest = other._spot.distance_to(at)
	return best

func _collect() -> void:
	if for_quest:
		if not is_queued_for_deletion():
			queue_free()
			Music.play_sfx(item.sound)
			Quests.find(item)
		return
	var taken := Inventory.how_many_fit(item, amount)
	collected.emit(item, item_level, rolls, taken)
	if taken < amount:  # no room for all of the pile: the rest stays
		amount -= taken
		_show_picture()
	else:
		queue_free()

func can_interact() -> bool:
	return _landed and not for_quest and not Inventory.picks_up(item)

func can_open() -> bool:
	return Inventory.can_carry(item)

func interact() -> void:
	if can_open():
		_collect()

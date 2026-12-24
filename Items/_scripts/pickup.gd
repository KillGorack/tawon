extends Area2D
## An item lying on the floor, spinning. Set `item` before adding it to the tree.
## pop_to() hops it in an arc to a spot on the floor; it can be picked up once it lands.
## Once landed, it slides to the player when they come close. Stays put if the bag is full of it, or if the
## loot filter skips it (Inventory.picks_up): then it is clicked to be picked up.

signal collected(item: ItemData, item_level: int, rolls: Dictionary)

const SPIN_FPS := 20.0
const SIZE := 36.0  # on-screen height in px, whatever the sheet's cell size
const BEAM_SHADER := preload("res://Items/shaders/loot_beam.gdshader")
const GLINT_SHADER := preload("res://Items/shaders/loot_glint.gdshader")
const BEAM_WIDTH := 14.0  # a Bespoke part's beam of light, in px
const BEAM_HEIGHT := 420.0
const POOL_SIZE := Vector2(110.0, 55.0)  # where the beam lands: a glow on the floor, iso (2:1)
const PROCURED_BEAM := 2.2  # a Procured part's beam: this much wider and its pool bigger, brighter, up past the top of the screen
const PROCURED_BEAM_HEIGHT := 3000.0
const MAGNET_SPEED := 450.0
@export var hop_height := 60.0
@export var hop_seconds := 0.5

@onready var sprite: Sprite2D = $Sprite2D
@onready var light: PointLight2D = $PointLight2D

var item: ItemData
var item_level := 1  # a body part's
var rolls := {}  # a body part's grade and stats, rolled as it drops (kept when picked up)
var player: Node2D  # the robot of the world this lies in (set by the world)
var held_off := false  # dropped by the robot: not picked up again until it has walked out of range once
var _spin_dir := 1
var _spin_offset := 0

func _ready() -> void:
	sprite.texture = item.texture
	sprite.hframes = item.columns
	sprite.vframes = item.rows
	sprite.scale = Vector2.ONE * SIZE / item.cell_size().y
	if item.ground_texture:  # a different look lying on the floor
		sprite.texture = item.ground_texture
		sprite.hframes = 1
		sprite.vframes = 1
		sprite.scale = Vector2.ONE * SIZE / item.ground_texture.get_height()
	if item.glints:
		_add_glint()
	if item.beams:
		_add_beam()
	light.color = item.light_color
	light.enabled = item.light_color.a > 0.0
	if item.keeps_rolls():
		if rolls.is_empty():  # a Procured part comes with its own (spawn_item)
			rolls = Inventory.new_rolls(item, item_level)
		if Inventory.glow(rolls).a > 0.0:  # Bespoke or Procured: tinted with its halo, as its icon, and a beam of light
			sprite.material = PartData.tint_material(Inventory.tint(rolls), Inventory.glow(rolls))
			_add_beam()
	_spin_dir = [-1, 1].pick_random()
	_spin_offset = randi() % item.columns

# The glint across it (ItemData.glints), at its own moment
func _add_glint() -> void:
	sprite.material = ShaderMaterial.new()
	sprite.material.shader = GLINT_SHADER
	var atlas := sprite.texture as AtlasTexture
	if atlas:  # one frame of a sheet: the sweep spans just that frame
		var sheet := atlas.atlas.get_size()
		sprite.material.set_shader_parameter("region", Vector4(atlas.region.position.x / sheet.x,
			atlas.region.position.y / sheet.y, atlas.region.size.x / sheet.x, atlas.region.size.y / sheet.y))
	sprite.material.set_shader_parameter("phase", randf() * 100.0)  # any start: the shader wraps it

# A beam of light up from it, fading in: a part's in its prefix's colour (Procured: its grade colour), another item's in its light_color
# (gold without one)
func _add_beam() -> void:
	var color := Inventory.tint(rolls) if item is PartData else item.light_color
	var big := Inventory.procured(rolls) != null
	if big:  # a Procured part's in its grade colour, however it is tinted
		color = Inventory.grade_color(rolls)
	var pool_size := POOL_SIZE * (PROCURED_BEAM if big else 1.0)
	var beam_size := Vector2(BEAM_WIDTH * (PROCURED_BEAM if big else 1.0), PROCURED_BEAM_HEIGHT if big else BEAM_HEIGHT)
	for is_pool in [false, true]:  # the beam, then the pool of light it lands in
		var beam := ColorRect.new()
		beam.size = pool_size if is_pool else beam_size
		beam.position = -pool_size / 2 if is_pool else Vector2(-beam_size.x / 2, -beam_size.y)
		beam.mouse_filter = Control.MOUSE_FILTER_IGNORE
		beam.material = ShaderMaterial.new()
		beam.material.shader = BEAM_SHADER
		beam.material.set_shader_parameter("beam_color", Color(color, 1.0) if color.a > 0.0 else Inventory.glow(rolls))
		beam.material.set_shader_parameter("pool", is_pool)
		if big:
			beam.material.set_shader_parameter("fade", 0.08)
			beam.material.set_shader_parameter("strength", 1.6)
		add_child(beam)
		move_child(beam, 0)  # behind the part
		beam.modulate.a = 0.0
		create_tween().tween_property(beam, "modulate:a", 1.0, 0.8)

func _process(_delta: float) -> void:
	var spin := int(Time.get_ticks_msec() / 1000.0 * SPIN_FPS) * _spin_dir + _spin_offset
	sprite.frame = item.row * sprite.hframes + posmod(spin, sprite.hframes)

func _physics_process(delta: float) -> void:
	if held_off:
		held_off = player != null and position.distance_to(player.position) < Stats.value(&"magnet_range") + 40.0
		return
	if Inventory.picks_up(item) and monitoring and player and position.distance_to(player.position) < Stats.value(&"magnet_range") and Inventory.can_carry(item):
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
	if body is Player and not held_off and Inventory.picks_up(item) and Inventory.can_carry(item):
		_collect()

func _collect() -> void:
	collected.emit(item, item_level, rolls)
	queue_free()

# An item the loot filter skips is clicked like a chest (the world walks the robot to it, then calls interact())
func can_interact() -> bool:
	return not Inventory.picks_up(item) and monitoring  # once it has landed

func can_open() -> bool:  # the cursor: a hand, or "no" when there is no room for it
	return Inventory.can_carry(item)

func interact() -> void:
	if can_open():
		_collect()

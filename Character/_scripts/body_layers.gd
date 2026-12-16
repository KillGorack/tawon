extends Node2D
## The robot drawn as stacked part layers, one Sprite2D per body part, all on the same frame.
## Each part's sheets are rendered from grunch.blend with the other parts as holdouts
## (_dev/Characters/Grunch/render_sheet.py), so stacked they make the whole robot.
## A part equipped in the inventory's body slots replaces its layer; an empty slot shows the robot's own.
## Set `animation` (run / run_shoot / idle / dash) and `frame` as on an AnimatedSprite2D.
## With `preview` set before it enters the tree, it shows the big idle instead (Characters card): one row,
## facing the camera, at 3x the size (preview_idle_<part>.png, render_sheet.py -- preview all).

const SHEETS_DIR := "res://Graphics/spritesheets/grunch/"
const PARTS := [&"core", &"left_leg", &"right_leg", &"claw_arm", &"weapon_arm", &"head"]  # bottom to top
const ANIMATIONS := [&"run", &"run_shoot", &"idle", &"dash"]
const STEEL := preload("res://Character/shaders/steel.gdshader")  # the bare robot (no part in a slot)
const COLUMNS := 13
const ROWS := 8

var animation := &"run":
	set(value):
		if value != animation:
			animation = value
			_show_sheets()
var frame := 0:
	set(value):
		frame = value
		for layer: Sprite2D in get_children():
			layer.frame = value

var preview := false
var _steel := ShaderMaterial.new()
var _sheets := {}  # [animation, part] -> Texture2D: the robot's own parts

func _ready() -> void:
	_steel.shader = STEEL
	for part in PARTS:
		for anim in ANIMATIONS:
			_sheets[[anim, part]] = load(SHEETS_DIR + "%s_%s_base.png" % [anim, part])
		var layer := Sprite2D.new()
		layer.name = part
		layer.hframes = COLUMNS
		layer.vframes = 1 if preview else ROWS
		add_child(layer)
	if not preview:  # the Characters card is rebuilt when it opens; it needn't follow the game's pickups
		Inventory.changed.connect(_show_sheets)
	_show_sheets()

func _show_sheets() -> void:
	if not is_node_ready():
		return
	for layer: Sprite2D in get_children():
		var part := StringName(layer.name)
		var slot := Inventory.BODY_PARTS.find(part)
		var fitted := Inventory.item_in(Inventory.BODY, slot) as PartData
		var sheet: Texture2D = null
		var rolls := Inventory.rolls_at(Inventory.BODY, slot)
		layer.material = PartData.tint_material(Inventory.tint(rolls), false, Inventory.is_shattered(rolls)) if fitted \
			else _steel  # a slot with no part: the robot's own, in brushed steel
		if fitted:
			sheet = {&"run": fitted.run_sheet, &"run_shoot": fitted.run_shoot_sheet, &"idle": fitted.idle_sheet,
				&"dash": fitted.dash_sheet}[animation]
		var texture: Texture2D = sheet if sheet else _sheets[[animation, part]]
		if preview:  # the same sheet's big version
			texture = load(texture.resource_path.get_base_dir().path_join("preview_" + texture.resource_path.get_file()))
		layer.texture = texture
		layer.frame = frame

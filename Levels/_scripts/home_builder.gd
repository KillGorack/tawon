extends Node2D
## The home builder (the Build icon at home): a free camera over the home and a thin panel down the left.
## Floor lays the chosen floor; Block stacks the chosen piece (a material, then a shape), up to five high;
## Props stands an oak, a pine (turned as chosen) or a lamp post; Move picks up the chest, the portal or the spawn marker and
## puts it down; Erase takes the top piece off. Right-click erases with any tool. Every change goes straight
## to HomeLayout (saved at once) and the world redraws that cell. Mood sets the home's light, brightness
## and mist. The game adds it to the home world (with `world` set) and frees it on `done`.

signal done

enum Tool { FLOOR, BLOCK, PROPS, MOVE, ERASE }
const TOOL_ICONS := ["floor", "block", "props", "move", "erase"]
const TOOL_TIPS := [
	"Floor: click or drag to lay it",
	"Block: click to stack, up to five high",
	"Props: click empty floor to stand one",
	"Move: click the chest, the portal or the spawn marker, then empty floor",
	"Erase: click or drag to take the top piece off\n(right-click erases with any tool)",
]
const ICONS_DIR := "res://Graphics/icons/ui/builder/"
const FLOOR_SHAPE := 1  # floors are cubes, as in the generated worlds (atlas column)
const FLAT_SHAPE := 0   # the flat tile: a floor's top alone, for its button
const FLOOR_SAME := 2.0  # mean difference (0-255, at 24 px) under which two floors' tops are the same: repeats score 0-1, real differences 3+
const MATERIALS := 24   # atlas rows
const SHAPES := 27      # atlas columns
const TREE_SHEET := preload("res://Graphics/spritesheets/world/tree_sheet.png")
const TREE_TURNS := 16  # frames per tree in the sheet: one tree turning (oaks first, then pines), 256 px each
const PINE := 16        # first pine frame
const PAN_SPEED := 900.0  # px a second at zoom 1
const ZOOM_STEP := 1.1
const ZOOM_RANGE := Vector2(0.3, 1.5)
const OK_COLOR := Color(1, 1, 1, 0.85)
const NO_COLOR := Color(1, 0.3, 0.25, 0.9)
const AREA_COLOR := Color(1, 1, 1, 0.25)
const SPAWN_COLOR := Color(1, 0.78, 0.3, 1)  # the spawn marker
const NORKELP_THEME := preload("res://UI/theme/norkelp.tres")
const PROP_HEIGHT := 2.0  # a tree or lamp post, in blocks, for picking it with the mouse
const PICK_STEP := 8.0  # px: how finely the mouse is traced down through the stacks
# The panel, on the inventory's spacing: its padding, the gap between sections, between buttons
const PANEL_PAD := 25
const SECTION_GAP := 16
const GAP := 8
const COLUMNS := 4
const CELL := Vector2(52, 52)   # a piece's slot
const ICON_BUTTON := Vector2(40, 40)
const ICON_COLOR := Color(0.8118, 0.7412, 0.6588)  # the theme's text colour, for the mood rows' icons

var world: Node2D  # the home world
var _tool := Tool.FLOOR
var _floor_row := 14  # atlas row of the floor laid: grass
var _material := 14   # atlas row of the blocks
var _shape := 1       # atlas column of the blocks: cube
var _prop := &"tree"
var _tree_kind := 0   # first frame of the tree: 0 oak, PINE pine
var _rotation := 0    # how far it is turned: 0 to TREE_TURNS - 1
var _moving := &""    # the chest, the portal or the spawn Move has picked up
var _floor_cell := Vector2i(-1, -1)  # the floor under the mouse
var _stack_cell := Vector2i(-1, -1)  # the cell of the stack (or prop) drawn under the mouse, else the floor's
var _mouse_at := Vector2.ZERO  # where the mouse was last frame (world)
var _cell := Vector2i(-1, -1)  # the one the tool acts on: the stack's for Block and Erase, else the floor's
var _valid := false  # the tool can act on _cell
var _painting := MOUSE_BUTTON_NONE  # the button held down to paint
var _stroke := {}  # cells already done in this drag
var _panning := false
var _camera := Camera2D.new()
var _ghost := TileMapLayer.new()  # the piece about to be placed, see-through
var _ghost_prop: Node2D
var _source: TileSetAtlasSource
var _atlas: Image
var _sections := {}  # Tool -> its part of the panel
var _mood: VBoxContainer
var _material_slot: Button
var _shapes: GridContainer
var _rotations: HBoxContainer
var _rotation_slot: Button
var _light_picker: ColorPickerButton
var _mist_picker: ColorPickerButton
var _brightness: HSlider

func _ready() -> void:
	z_index = 10  # the outline and the ghost over everything
	_source = world.ground.tile_set.get_source(0)
	_camera.position = world.player.position
	_camera.zoom = world.player.get_node("Camera2D").zoom
	add_child(_camera)
	_camera.make_current()
	_ghost.tile_set = world.ground.tile_set
	_ghost.collision_enabled = false
	_ghost.modulate = Color(1, 1, 1, 0.55)
	add_child(_ghost)
	_atlas = _source.texture.get_image()
	_build_panel()
	_set_tool(Tool.FLOOR)

func _process(delta: float) -> void:
	var move := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	_camera.position = _clamp_to_area(_camera.position + move * PAN_SPEED * delta / _camera.zoom.x)
	var mouse := world.get_global_mouse_position()
	var floor_cell: Vector2i = world.ground.local_to_map(mouse)
	var stack_cell := _pick_stack(mouse)
	if floor_cell != _floor_cell or stack_cell != _stack_cell:
		_floor_cell = floor_cell
		_stack_cell = stack_cell
		# only a moved mouse drags the tool on: taking a piece off changes which stack is under a still
		# mouse, and that one must not go too
		if _painting != MOUSE_BUTTON_NONE and mouse != _mouse_at:
			_apply(_painting == MOUSE_BUTTON_RIGHT)
		_update_ghost()
	_mouse_at = mouse
	queue_redraw()

# One block's height on screen: the step between world.gd's stacked layers
func _level_px() -> float:
	return world.walls.position.y - world.upper.position.y

# How tall `cell`'s stack is, in blocks (a prop counts as PROP_HEIGHT)
func _height(cell: Vector2i) -> float:
	if HomeLayout.props.has(cell):
		return PROP_HEIGHT
	var blocks := 0
	for layer in HomeLayout.BLOCKS:
		if HomeLayout.layers[layer].has(cell):
			blocks += 1
	return blocks

# The cell whose stack is drawn under `mouse`: a stack in front covers the floor behind it, so the
# mouse is traced from the highest a stack can reach down to the floor, and the first stack tall
# enough to be there is the one seen
func _pick_stack(mouse: Vector2) -> Vector2i:
	var level := _level_px()
	var lift := HomeLayout.BLOCKS.size() * level
	while lift > 0.0:
		var cell: Vector2i = world.ground.local_to_map(mouse + Vector2(0, lift))
		if _height(cell) * level >= lift:
			return cell
		lift -= PICK_STEP
	return world.ground.local_to_map(mouse)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"close"):
		get_viewport().set_input_as_handled()
		done.emit()
	elif event is InputEventMouseButton:
		get_viewport().set_input_as_handled()
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					var step := ZOOM_STEP if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / ZOOM_STEP
					_camera.zoom = Vector2.ONE * clampf(_camera.zoom.x * step, ZOOM_RANGE.x, ZOOM_RANGE.y)
			MOUSE_BUTTON_MIDDLE:
				_panning = event.pressed
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT:
				if event.pressed:
					_painting = event.button_index
					_stroke = {}
					_apply(event.button_index == MOUSE_BUTTON_RIGHT)
				elif event.button_index == _painting:
					_painting = MOUSE_BUTTON_NONE
	elif event is InputEventMouseMotion and _panning:
		get_viewport().set_input_as_handled()
		_camera.position = _clamp_to_area(_camera.position - event.relative / _camera.zoom.x)

# The tool (or, with the right button, Erase) on the cell under the mouse, once per cell per drag
func _apply(erasing: bool) -> void:
	var cell := _stack_cell if erasing or _tool in [Tool.BLOCK, Tool.ERASE] else _floor_cell
	if _stroke.has(cell):
		return
	_stroke[cell] = true
	var changed := false
	if erasing or _tool == Tool.ERASE:
		changed = HomeLayout.erase(cell)
	else:
		match _tool:
			Tool.FLOOR:
				changed = HomeLayout.set_floor(cell, Vector2i(FLOOR_SHAPE, _floor_row))
			Tool.BLOCK:
				changed = HomeLayout.stack_block(cell, Vector2i(_shape, _material))
			Tool.PROPS:
				changed = HomeLayout.place_prop(cell, _prop, _tree_kind + _rotation)
			Tool.MOVE:
				_move_at(cell)
				return
	if changed:
		world.refresh_home_cell(cell)
	_update_ghost()

func _move_at(cell: Vector2i) -> void:
	if _moving == &"":
		if cell == HomeLayout.chest:
			_moving = &"chest"
		elif cell == HomeLayout.portal:
			_moving = &"portal"
		elif cell == HomeLayout.spawn:
			_moving = &"spawn"
	elif HomeLayout.move(_moving, cell):
		if _moving != &"spawn":  # the marker is only drawn here; nothing in the world to rebuild
			world.build_home()
		_moving = &""
	_update_ghost()
	queue_redraw()

# What the tool would do on the cell under the mouse: the piece, see-through, and the outline's colour
func _update_ghost() -> void:
	_ghost.clear()
	if not _ghost_prop:  # still building the panel
		return
	_ghost_prop.visible = false
	_cell = _stack_cell if _tool in [Tool.BLOCK, Tool.ERASE] else _floor_cell
	var cell := _cell
	match _tool:
		Tool.FLOOR:
			_valid = HomeLayout.in_area(cell)
			_show_tile(&"ground", Vector2i(FLOOR_SHAPE, _floor_row))
		Tool.BLOCK:
			var layer := HomeLayout.free_block_layer(cell)
			_valid = layer != &""
			_show_tile(layer, Vector2i(_shape, _material))
		Tool.PROPS:
			_valid = HomeLayout.empty_floor(cell)
			_ghost_prop.visible = _valid
			_ghost_prop.position = world.ground.map_to_local(cell)
		Tool.MOVE:
			_valid = cell in [HomeLayout.chest, HomeLayout.portal, HomeLayout.spawn] if _moving == &"" else HomeLayout.empty_floor(cell)
		Tool.ERASE:
			_valid = HomeLayout.layers[&"ground"].has(cell)

func _show_tile(layer: StringName, coords: Vector2i) -> void:
	if not _valid:
		return
	_ghost.position = world.home_layer(layer).position
	_ghost.set_cell(_cell, 0, coords)

func _draw() -> void:
	var half := Vector2(world.ground.tile_set.tile_size) / 2
	var size: Vector2i = HomeLayout.SIZE
	var corners: Array[Vector2] = []  # the buildable area's outline (cell corners)
	for cell in [Vector2i.ZERO, Vector2i(size.x, 0), size, Vector2i(0, size.y), Vector2i.ZERO]:
		corners.append(world.ground.map_to_local(cell) - Vector2(0, half.y))
	draw_polyline(PackedVector2Array(corners), AREA_COLOR, 2.0)
	var s: Vector2 = world.ground.map_to_local(HomeLayout.spawn)  # the spawn marker: a gold diamond
	var spawn_points := PackedVector2Array([s + Vector2(0, -half.y), s + Vector2(half.x, 0), s + Vector2(0, half.y), s + Vector2(-half.x, 0)])
	for i in spawn_points.size():
		spawn_points[i] = s + (spawn_points[i] - s) * 0.55
	draw_colored_polygon(spawn_points, SPAWN_COLOR * Color(1, 1, 1, 0.45))
	spawn_points.append(spawn_points[0])
	draw_polyline(spawn_points, SPAWN_COLOR, 2.0)
	if HomeLayout.in_area(_cell):  # on the top of the stack Block builds on or Erase takes from
		var lift := _height(_cell) * _level_px() if _tool in [Tool.BLOCK, Tool.ERASE] else 0.0
		var c: Vector2 = world.ground.map_to_local(_cell) - Vector2(0, lift)
		draw_polyline(PackedVector2Array([c + Vector2(0, -half.y), c + Vector2(half.x, 0), c + Vector2(0, half.y),
			c + Vector2(-half.x, 0), c + Vector2(0, -half.y)]), OK_COLOR if _valid else NO_COLOR, 2.0)

func _clamp_to_area(pos: Vector2) -> Vector2:
	var size: Vector2i = HomeLayout.SIZE
	var left: Vector2 = world.ground.map_to_local(Vector2i(0, size.y))
	var right: Vector2 = world.ground.map_to_local(Vector2i(size.x, 0))
	var top: Vector2 = world.ground.map_to_local(Vector2i.ZERO)
	var bottom: Vector2 = world.ground.map_to_local(size)
	return pos.clamp(Vector2(left.x, top.y), Vector2(right.x, bottom.y))

# --- The panel ---

func _set_tool(which: Tool) -> void:
	_tool = which
	_moving = &""
	for tool in _sections:
		_sections[tool].visible = tool == which
	_update_ghost()

func _set_material(row: int) -> void:
	_material = wrapi(row, 0, MATERIALS)
	_material_slot.icon = _piece_icon(Vector2i(FLOOR_SHAPE, _material))
	for column in SHAPES:
		_shapes.get_child(column).icon = _piece_icon(Vector2i(column, _material))
	_update_ghost()

func _set_prop(kind: StringName, tree_kind := 0) -> void:
	_prop = kind
	_tree_kind = tree_kind
	_rotations.visible = kind == &"tree"
	if _ghost_prop:
		_ghost_prop.free()
	_ghost_prop = world.tree_scene.instantiate() if kind == &"tree" else world.LAMP_POST.instantiate()
	_ghost_prop.collision_layer = 0
	_ghost_prop.modulate = Color(1, 1, 1, 0.55)
	add_child(_ghost_prop)
	_turn(0)

func _turn(by: int) -> void:
	_rotation = wrapi(_rotation + by, 0, TREE_TURNS)
	_rotation_slot.icon = _tree_icon(_tree_kind + _rotation)
	if _prop == &"tree":
		_ghost_prop.get_node("Sprite2D").frame = _tree_kind + _rotation
	_update_ghost()

# A piece of the tile atlas, cropped to what is drawn of it
func _piece_icon(coords: Vector2i) -> AtlasTexture:
	var region := _source.get_tile_texture_region(coords)
	var drawn := _atlas.get_region(region).get_used_rect()
	var icon := AtlasTexture.new()
	icon.atlas = _source.texture
	icon.region = Rect2(region.position + drawn.position, drawn.size)
	return icon

func _tree_icon(frame: int) -> AtlasTexture:
	var icon := AtlasTexture.new()
	icon.atlas = TREE_SHEET
	@warning_ignore("integer_division")
	icon.region = Rect2((frame % 16) * 256, (frame / 16) * 256, 256, 256)
	return icon

func _lamp_icon() -> AtlasTexture:
	var icon := AtlasTexture.new()
	icon.atlas = preload("res://Graphics/spritesheets/world/lamp_post.png")
	icon.region = Rect2(56, 0, 144, 144)  # the post, base to lantern
	return icon

# The rows whose floors look different from the top (several share a top and differ only in their sides)
func _distinct_floors() -> Array[int]:
	var rows: Array[int] = []
	var tops: Array[PackedByteArray] = []
	for row in MATERIALS:
		var top := _atlas.get_region(_source.get_tile_texture_region(Vector2i(FLAT_SHAPE, row)))
		top.convert(Image.FORMAT_RGBA8)
		top.resize(24, 24)
		var data := top.get_data()
		if tops.all(func(other): return _difference(data, other) >= FLOOR_SAME):
			rows.append(row)
			tops.append(data)
	return rows

func _difference(a: PackedByteArray, b: PackedByteArray) -> float:
	var total := 0
	for i in a.size():
		total += absi(a[i] - b[i])
	return float(total) / a.size()

# A slot like the inventory's, holding a picture; in `group` it stays lit while chosen
func _slot(icon: Texture2D, tip: String, pressed: Callable, group: ButtonGroup = null, size := CELL) -> Button:
	var button := Button.new()
	button.theme_type_variation = &"InvSlot"
	button.custom_minimum_size = size
	button.icon = icon
	button.expand_icon = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.focus_mode = Control.FOCUS_NONE
	button.tooltip_text = tip
	if group:
		button.toggle_mode = true
		button.button_group = group
	button.pressed.connect(pressed)
	return button

func _icon_button(icon: String, tip: String, pressed: Callable, size := ICON_BUTTON) -> Button:
	var button := Button.new()
	button.theme_type_variation = &"IconButton"
	button.custom_minimum_size = size
	button.icon = load(ICONS_DIR + icon + ".svg")
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.focus_mode = Control.FOCUS_NONE
	button.tooltip_text = tip
	button.pressed.connect(pressed)
	return button

func _row(separation := GAP) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", separation)
	return row

func _grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", GAP)
	grid.add_theme_constant_override("v_separation", GAP)
	return grid

# ◀ [slot] ▶ : the slot shows the choice; the arrows (or a click on the slot) step through
func _spinner(step: Callable) -> Array:
	var row := _row()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var slot := _slot(null, "", step.bind(1))
	row.add_child(_icon_button("previous", "", step.bind(-1), Vector2(ICON_BUTTON.x, CELL.y)))
	row.add_child(slot)
	row.add_child(_icon_button("next", "", step.bind(1), Vector2(ICON_BUTTON.x, CELL.y)))
	return [row, slot]

func _build_panel() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.theme = NORKELP_THEME
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(root)
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"InventoryPanel"
	panel.position = Vector2(16, 16)
	root.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, PANEL_PAD)
	panel.add_child(margin)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", SECTION_GAP)
	margin.add_child(rows)

	var tools := _row()
	rows.add_child(tools)
	var tool_group := ButtonGroup.new()
	for i in TOOL_ICONS.size():
		var button := _icon_button(TOOL_ICONS[i], TOOL_TIPS[i], _set_tool.bind(i))
		button.toggle_mode = true
		button.button_group = tool_group
		button.button_pressed = i == Tool.FLOOR
		tools.add_child(button)

	var floors := _grid()
	var floor_group := ButtonGroup.new()
	var floor_rows := _distinct_floors()
	if not _floor_row in floor_rows:
		_floor_row = floor_rows[0]
	for row in floor_rows:
		var button := _slot(_piece_icon(Vector2i(FLAT_SHAPE, row)), "", func(): _floor_row = row; _update_ghost(), floor_group)
		button.button_pressed = row == _floor_row
		floors.add_child(button)
	_sections[Tool.FLOOR] = floors

	var blocks := VBoxContainer.new()
	blocks.add_theme_constant_override("separation", SECTION_GAP)
	var spinner := _spinner(func(by): _set_material(_material + by))
	_material_slot = spinner[1]
	_material_slot.tooltip_text = "Material"
	blocks.add_child(spinner[0])
	_shapes = _grid()
	var shape_group := ButtonGroup.new()
	for column in SHAPES:
		var button := _slot(null, "", func(): _shape = column; _update_ghost(), shape_group)
		button.button_pressed = column == _shape
		_shapes.add_child(button)
	blocks.add_child(_shapes)
	_set_material(_material)
	_sections[Tool.BLOCK] = blocks

	var props := VBoxContainer.new()
	props.add_theme_constant_override("separation", SECTION_GAP)
	var kinds := _row()
	kinds.alignment = BoxContainer.ALIGNMENT_CENTER
	var prop_group := ButtonGroup.new()
	var oak := _slot(_tree_icon(0), "Oak", _set_prop.bind(&"tree", 0), prop_group)
	oak.button_pressed = true
	kinds.add_child(oak)
	kinds.add_child(_slot(_tree_icon(PINE), "Pine", _set_prop.bind(&"tree", PINE), prop_group))
	kinds.add_child(_slot(_lamp_icon(), "Lamp post", _set_prop.bind(&"lamp"), prop_group))
	props.add_child(kinds)
	var turner := _spinner(_turn)
	_rotations = turner[0]
	_rotation_slot = turner[1]
	_rotation_slot.tooltip_text = "Turn"
	props.add_child(_rotations)
	_sections[Tool.PROPS] = props
	_set_prop(&"tree", 0)

	for section in _sections.values():
		rows.add_child(section)
	_mood = _build_mood()
	rows.add_child(_mood)

	var actions := _row()
	actions.alignment = BoxContainer.ALIGNMENT_END
	var mood_button := _icon_button("mood", "Mood: light, brightness and mist", func(): _mood.visible = not _mood.visible)
	mood_button.toggle_mode = true
	actions.add_child(mood_button)
	actions.add_child(_icon_button("reset", "Reset to the starter room", _ask_reset.bind(root)))
	actions.add_child(_icon_button("done", "Done (Esc)", done.emit))
	rows.add_child(actions)

func _build_mood() -> VBoxContainer:
	var mood := VBoxContainer.new()
	mood.visible = false
	mood.add_theme_constant_override("separation", GAP)
	var presets := _row()
	mood.add_child(presets)
	for theme: WorldTheme in world.themes:
		var swatch := _slot(null, theme.display_name, _use_preset.bind(theme), null, ICON_BUTTON)
		var colour := ColorRect.new()
		colour.color = theme.mist_color
		colour.mouse_filter = Control.MOUSE_FILTER_IGNORE
		colour.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 7)
		swatch.add_child(colour)
		presets.add_child(swatch)
	var saved: Dictionary = HomeLayout.mood
	_light_picker = _color_row(mood, "light", "Light", saved.get("light", world.theme.tint), &"light")
	var row := _mood_row(mood, "brightness", "Brightness")
	_brightness = HSlider.new()
	_brightness.min_value = 0.15
	_brightness.max_value = 1.0
	_brightness.step = 0.01
	_brightness.value = saved.get("brightness", 1.0)
	_brightness.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_brightness.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_brightness.value_changed.connect(func(v): _set_mood(&"brightness", v))
	row.add_child(_brightness)
	_mist_picker = _color_row(mood, "mist", "Mist", saved.get("mist", world.theme.mist_color), &"mist")
	return mood

# [icon] then its control
func _mood_row(mood: VBoxContainer, icon: String, tip: String) -> HBoxContainer:
	var row := _row()
	var picture := TextureRect.new()
	picture.texture = load(ICONS_DIR + icon + ".svg")
	picture.modulate = ICON_COLOR
	picture.tooltip_text = tip
	picture.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	picture.custom_minimum_size = ICON_BUTTON
	row.add_child(picture)
	mood.add_child(row)
	return row

func _color_row(mood: VBoxContainer, icon: String, tip: String, color: Color, key: StringName) -> ColorPickerButton:
	var picker := ColorPickerButton.new()
	picker.color = color
	picker.edit_alpha = false
	picker.tooltip_text = tip
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.focus_mode = Control.FOCUS_NONE
	picker.color_changed.connect(func(c): _set_mood(key, c))
	_mood_row(mood, icon, tip).add_child(picker)
	return picker

func _set_mood(key: StringName, value) -> void:
	HomeLayout.set_mood(key, value)
	world.apply_home_mood()

# A world's light and mist
func _use_preset(theme: WorldTheme) -> void:
	_light_picker.color = theme.tint
	_mist_picker.color = theme.mist_color
	_set_mood(&"light", theme.tint)
	_set_mood(&"mist", theme.mist_color)

func _ask_reset(root: Control) -> void:
	var confirm := ConfirmationDialog.new()
	confirm.title = "Reset the home"
	confirm.dialog_text = "Put the starter room back? Everything built here, and the mood, is lost."
	confirm.confirmed.connect(func():
		HomeLayout.reset()
		world.build_home()
		_light_picker.color = world.theme.tint
		_mist_picker.color = world.theme.mist_color
		_brightness.set_value_no_signal(1.0)
		_update_ghost())
	confirm.visibility_changed.connect(func(): if not confirm.visible: confirm.queue_free())
	root.add_child(confirm)
	confirm.popup_centered()

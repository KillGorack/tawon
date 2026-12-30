class_name HomeBuilder
extends Node3D
## The home builder (the Build icon at home): a free camera over the home and a thin panel down the left.
## Floor lays the chosen floor; Block stacks the chosen piece (a material, then a shape), up to five high;
## Props stands an oak, a pine (turned as chosen) or a lamp post; Move picks up the chest, the portal, the hearth, Ned or the spawn marker and
## puts it down; Erase takes the top piece off. Right-click erases with any tool. Every change goes straight
## to HomeLayout (saved at once) and the world redraws that cell. Mood sets the home's light, brightness
## and mist. The game adds it to the home world (with `world` and `themes` set) and frees it on `done`.

signal done

enum Tool { FLOOR, BLOCK, PROPS, MOVE, ERASE }
const TOOL_ICONS := ["floor", "block", "props", "move", "erase"]
const TOOL_TIPS := [
	"Floor: click or drag to lay it",
	"Block: click to stack, up to five high",
	"Props: click empty floor to stand one",
	"Move: click the chest, the portal, the hearth, Ned or the spawn marker, then empty floor",
	"Erase: click or drag to take the top piece off\n(right-click erases with any tool)",
]
const ICONS_DIR := "res://graphics/icons/ui/builder/"
const PIECES := preload("res://graphics/ui/builder_pieces.png")  # every piece's picture, PIECE_PX square
const PIECE_PX := 64
const OAK_ROW := 24  # in PIECES, under the tiles: the oak's turns, then the pine's
const LAMP_ICON := Vector2i(16, 24)
const FLOOR_SHAPE := 1  # floors are cubes, as in the generated worlds (Tiles column)
const FLAT_SHAPE := 0   # the flat tile: a floor's top alone, for its button
const PINE := World.TREE_TURNS  # first pine frame
const PAN_SPEED := 1.1  # screen heights a second
const ZOOM_STEP := 1.1
const ZOOM_RANGE := Vector2(8, 32)  # the camera's size, metres
const SEE_THROUGH := 0.45  # the piece about to be placed
const GHOST_LIFT := 0.02   # m: over the floor it would replace
const OK_COLOR := Color(1, 1, 1, 0.85)
const NO_COLOR := Color(1, 0.3, 0.25, 0.9)
const AREA_COLOR := Color(1, 1, 1, 0.25)
const SPAWN_COLOR := Color(1, 0.78, 0.3, 1)  # the spawn marker
const NORKELP_THEME := preload("res://ui/theme/norkelp.tres")
const PROP_HEIGHT := 1.5  # a tree or lamp post, in blocks, for picking it with the mouse
const PICK_STEP := 0.1    # m: how finely the mouse is traced down through the stacks
# The panel, on the inventory's spacing: its padding, the gap between sections, between buttons
const PANEL_PAD := 25
const SECTION_GAP := 16
const GAP := 8
const COLUMNS := 4
const CELL := Vector2(52, 52)   # a piece's slot
const ICON_BUTTON := Vector2(40, 40)
const ICON_COLOR := Color(0.8118, 0.7412, 0.6588)  # the theme's text colour, for the mood rows' icons

var world: World  # the home world
var themes: Array[WorldTheme] = []  # the kinds of world, for the mood's presets
var _tool := Tool.FLOOR
var _floor_row := 14  # atlas row of the floor laid: grass
var _material := 14   # atlas row of the blocks
var _shape := 1       # atlas column of the blocks: cube
var _prop := &"tree"
var _tree_kind := 0   # first frame of the tree: 0 oak, PINE pine
var _rotation := 0    # how far it is turned: 0 to TREE_TURNS - 1
var _moving := &""    # the chest, the portal, the hearth, Ned or the spawn Move has picked up
var _floor_cell := Vector2i(-1, -1)  # the floor under the mouse
var _stack_cell := Vector2i(-1, -1)  # the cell of the stack (or prop) seen under the mouse, else the floor's
var _mouse_at := Vector3.ZERO  # where on the floor the mouse was last frame
var _cell := Vector2i(-1, -1)  # the one the tool acts on: the stack's for Block and Erase, else the floor's
var _valid := false  # the tool can act on _cell
var _painting := MOUSE_BUTTON_NONE  # the button held down to paint
var _stroke := {}  # cells already done in this drag
var _panning := false
var _size_before: float  # the camera's
var _marks := Control.new()  # the outlines, drawn on the screen over the world
var _ghost := MeshInstance3D.new()  # the piece about to be placed, see-through
var _ghost_prop: Node3D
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
	_size_before = world.camera.size
	_ghost.transparency = SEE_THROUGH
	add_child(_ghost)
	_build_panel()
	_set_tool(Tool.FLOOR)

func _exit_tree() -> void:
	world.camera.size = _size_before

func _process(delta: float) -> void:
	var keys := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	_pan(Vector3(keys.x, 0, keys.y).rotated(Vector3.UP, world.camera.rotation.y) * PAN_SPEED * world.camera.size * delta)
	var mouse := world.mouse_on_floor()
	var floor_cell := world.cell_at(mouse)
	var stack_cell := _pick_stack()
	if floor_cell != _floor_cell or stack_cell != _stack_cell:
		_floor_cell = floor_cell
		_stack_cell = stack_cell
		# only a moved mouse drags the tool on: taking a piece off changes which stack is under a still
		# mouse, and that one must not go too
		if _painting != MOUSE_BUTTON_NONE and not mouse.is_equal_approx(_mouse_at):
			_apply(_painting == MOUSE_BUTTON_RIGHT)
		_update_ghost()
	_mouse_at = mouse
	_marks.queue_redraw()

# Moves the view along the floor, its middle never leaving the area
func _pan(by: Vector3) -> void:
	var camera := world.camera
	var middle: Vector3 = Plane.PLANE_XZ.intersects_ray(camera.position, -camera.basis.z)
	var far := Vector3(HomeLayout.SIZE.x, 0, HomeLayout.SIZE.y) * Tiles.CELL
	camera.position += (middle + by).clamp(Vector3.ZERO, far) - middle

# How tall `cell`'s stack is, in blocks (a prop counts as PROP_HEIGHT)
func _height(cell: Vector2i) -> float:
	if HomeLayout.props.has(cell):
		return PROP_HEIGHT
	return HomeLayout.BLOCKS.filter(func(layer): return HomeLayout.layers[layer].has(cell)).size()

# The cell whose stack is seen under the mouse: a stack in front covers the floor behind it, so the
# mouse is traced from the highest a stack can reach down to the floor, and the first stack tall
# enough to be there is the one seen
func _pick_stack() -> Vector2i:
	var height := HomeLayout.BLOCKS.size() * Tiles.CELL
	while height > 0.0:
		var cell := world.cell_at(world.mouse_on_floor(height))
		if _height(cell) * Tiles.CELL >= height:
			return cell
		height -= PICK_STEP
	return world.cell_at(world.mouse_on_floor())

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"close"):
		get_viewport().set_input_as_handled()
		done.emit()
	elif event is InputEventMouseButton:
		get_viewport().set_input_as_handled()
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					var step := ZOOM_STEP if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else 1.0 / ZOOM_STEP
					world.camera.size = clampf(world.camera.size * step, ZOOM_RANGE.x, ZOOM_RANGE.y)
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
		_pan(world.on_floor(event.position - event.relative) - world.on_floor(event.position))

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
		elif cell == HomeLayout.hearth:
			_moving = &"hearth"
		elif cell == HomeLayout.npc:
			_moving = &"npc"
		elif cell == HomeLayout.spawn:
			_moving = &"spawn"
	elif HomeLayout.move(_moving, cell):
		if _moving != &"spawn":  # the marker is only drawn here; nothing in the world to rebuild
			world.rebuild_home()
		_moving = &""
	_update_ghost()

# What the tool would do on the cell under the mouse: the piece, see-through, and the outline's colour
func _update_ghost() -> void:
	_ghost.mesh = null
	if not _ghost_prop:  # still building the panel
		return
	_ghost_prop.visible = false
	_cell = _stack_cell if _tool in [Tool.BLOCK, Tool.ERASE] else _floor_cell
	var cell := _cell
	match _tool:
		Tool.FLOOR:
			_valid = HomeLayout.in_area(cell)
			_show_piece(-1, Vector2i(FLOOR_SHAPE, _floor_row))
		Tool.BLOCK:
			var layer := HomeLayout.free_block_layer(cell)
			_valid = layer != &""
			_show_piece(HomeLayout.BLOCKS.find(layer), Vector2i(_shape, _material))
		Tool.PROPS:
			_valid = HomeLayout.empty_floor(cell)
			_ghost_prop.visible = _valid
			_ghost_prop.position = world.spot(cell)
		Tool.MOVE:
			_valid = cell in [HomeLayout.chest, HomeLayout.portal, HomeLayout.hearth, HomeLayout.npc, HomeLayout.spawn] if _moving == &"" else HomeLayout.empty_floor(cell)
		Tool.ERASE:
			_valid = HomeLayout.layers[&"ground"].has(cell)

# `level`: blocks above the floor, whose own is -1
func _show_piece(level: int, tile: Vector2i) -> void:
	if _valid:
		_ghost.mesh = Tiles.mesh(tile)
		_ghost.position = world.spot(_cell) + Vector3.UP * ((level + 0.5) * Tiles.CELL + GHOST_LIFT)

func _draw_marks() -> void:
	var area := Vector3(HomeLayout.SIZE.x, 0, HomeLayout.SIZE.y) * Tiles.CELL
	_marks.draw_polyline(_square(area / 2, area), AREA_COLOR, 2.0)
	var spawn := _square(world.spot(HomeLayout.spawn), Vector3.ONE * Tiles.CELL * 0.55)
	_marks.draw_colored_polygon(spawn.slice(1), Color(SPAWN_COLOR, 0.45))
	_marks.draw_polyline(spawn, SPAWN_COLOR, 2.0)
	if HomeLayout.in_area(_cell):  # on the top of the stack Block builds on or Erase takes from
		var lift := _height(_cell) * Tiles.CELL if _tool in [Tool.BLOCK, Tool.ERASE] else 0.0
		_marks.draw_polyline(_square(world.spot(_cell) + Vector3.UP * lift, Vector3.ONE * Tiles.CELL), OK_COLOR if _valid else NO_COLOR, 2.0)

# A level square around `middle` as the screen shows it, back to its first corner
func _square(middle: Vector3, size: Vector3) -> PackedVector2Array:
	var points := PackedVector2Array()
	for corner in [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1), Vector3(-1, 0, -1)]:
		points.append(world.camera.unproject_position(middle + corner * size * Vector3(0.5, 0, 0.5)))
	return points

# --- The panel ---

func _set_tool(which: Tool) -> void:
	_tool = which
	_moving = &""
	for tool in _sections:
		_sections[tool].visible = tool == which
	_update_ghost()

func _set_material(row: int) -> void:
	_material = wrapi(row, 0, Tiles.ROWS.data.rows.size())
	_material_slot.icon = _piece_icon(Vector2i(FLOOR_SHAPE, _material))
	for column in Tiles.ROWS.data.shapes.size():
		_shapes.get_child(column).icon = _piece_icon(Vector2i(column, _material))
	_update_ghost()

func _set_prop(kind: StringName, tree_kind := 0) -> void:
	_prop = kind
	_tree_kind = tree_kind
	_rotations.visible = kind == &"tree"
	if _ghost_prop:
		_ghost_prop.free()
	_ghost_prop = world.new_tree(tree_kind) if kind == &"tree" else World.LAMP_POST.instantiate()
	for mesh: MeshInstance3D in _ghost_prop.find_children("*", "MeshInstance3D"):
		mesh.transparency = SEE_THROUGH
	add_child(_ghost_prop)
	_turn(0)

func _turn(by: int) -> void:
	_rotation = wrapi(_rotation + by, 0, World.TREE_TURNS)
	_rotation_slot.icon = _tree_icon(_tree_kind + _rotation)
	if _prop == &"tree":
		_ghost_prop.rotation.y = _rotation * TAU / World.TREE_TURNS
	_update_ghost()

# A piece's picture: its cell in the sheet, which has the tiles as in the 2D game's atlas, then the props
func _piece_icon(at: Vector2i) -> AtlasTexture:
	var icon := AtlasTexture.new()
	icon.atlas = PIECES
	icon.region = Rect2(at * PIECE_PX, Vector2.ONE * PIECE_PX)
	return icon

func _tree_icon(frame: int) -> AtlasTexture:
	@warning_ignore("integer_division")
	return _piece_icon(Vector2i(frame % World.TREE_TURNS, OAK_ROW + frame / World.TREE_TURNS))

# The rows whose floors differ (several share one and differ only in their sides)
func _distinct_floors() -> Array[int]:
	var rows: Array[int] = []
	var seen := {}
	for row in Tiles.ROWS.data.rows.size():
		var top: String = Tiles.ROWS.data.rows[row].Floor
		if not seen.has(top):
			seen[top] = true
			rows.append(row)
	return rows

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
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.draw.connect(_draw_marks)
	layer.add_child(_marks)  # under the panel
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
	for column in Tiles.ROWS.data.shapes.size():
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
	kinds.add_child(_slot(_piece_icon(LAMP_ICON), "Lamp post", _set_prop.bind(&"lamp"), prop_group))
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
	actions.add_child(_icon_button("reset", "Reset to the starter home", _ask_reset.bind(root)))
	actions.add_child(_icon_button("done", "Done (Esc)", done.emit))
	rows.add_child(actions)

func _build_mood() -> VBoxContainer:
	var mood := VBoxContainer.new()
	mood.visible = false
	mood.add_theme_constant_override("separation", GAP)
	var presets := _row()
	mood.add_child(presets)
	for theme: WorldTheme in themes:
		var swatch := _slot(null, theme.display_name, _use_preset.bind(theme), null, ICON_BUTTON)
		var colour := ColorRect.new()
		colour.color = theme.mist_color
		colour.mouse_filter = Control.MOUSE_FILTER_IGNORE
		colour.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 7)
		swatch.add_child(colour)
		presets.add_child(swatch)
	_light_picker = _color_row(mood, "light", "Light", &"light")
	var row := _mood_row(mood, "brightness", "Brightness")
	_brightness = HSlider.new()
	_brightness.min_value = 0.15
	_brightness.max_value = 1.0
	_brightness.step = 0.01
	_brightness.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_brightness.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_brightness.value_changed.connect(func(v): _set_mood(&"brightness", v))
	row.add_child(_brightness)
	_mist_picker = _color_row(mood, "mist", "Mist", &"mist")
	_show_mood()
	return mood

# The controls as the home's mood has them
func _show_mood() -> void:
	var saved: Dictionary = HomeLayout.mood
	_light_picker.color = saved.get("light", HomeLayout.LOOK.tint)
	_brightness.set_value_no_signal(saved.get("brightness", 1.0))
	_mist_picker.color = saved.get("mist", HomeLayout.LOOK.mist_color)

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

func _color_row(mood: VBoxContainer, icon: String, tip: String, key: StringName) -> ColorPickerButton:
	var picker := ColorPickerButton.new()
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
	confirm.dialog_text = "Put the starter home back? Everything built here, and the mood, is lost."
	confirm.confirmed.connect(func():
		HomeLayout.reset()
		world.rebuild_home()
		_show_mood()
		_update_ghost())
	confirm.visibility_changed.connect(func(): if not confirm.visible: confirm.queue_free())
	root.add_child(confirm)
	confirm.popup_centered()

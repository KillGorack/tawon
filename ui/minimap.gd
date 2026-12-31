extends Control
## Map of the cells the player has seen, drawn as a diamond to match the isometric view.
## One image pixel per cell; cells within REVEAL_CELLS of the player get filled in as they walk.

const REVEAL_CELLS := 8
const FLOOR_COLOR := Color("8e755c")   # Antique Brass
const WALL_COLOR := Color("523924")    # Dark Copper
const WATER_COLOR := Color(0.2, 0.42, 0.65)
const PLAYER_COLOR := Color("cfbda8")  # Soft Sand
const PORTAL_COLOR := Color(1.0, 1.0, 1.0)
const BACK_COLOR := Color(0.1059, 0.0627, 0.0392, 0.85)  # the diamond's backing; outside it the screen shows through

var world: World
var _image: Image
var _texture: ImageTexture
var _seen := {}
var _kept := {}  # world -> [image, seen], so a world's map survives a trip home
var _last_cell := Vector2i(-1, -1)

# fresh = false brings back what was already seen of new_world (e.g. coming back from home)
func show_world(new_world: World, fresh := true) -> void:
	if world:
		_kept[world] = [_image, _seen]
	world = new_world
	if not fresh and _kept.has(world):
		_image = _kept[world][0]
		_seen = _kept[world][1]
	else:
		_image = Image.create(world.layout.size.x, world.layout.size.y, false, Image.FORMAT_RGBA8)
		_seen = {}
	_texture = ImageTexture.create_from_image(_image)
	_last_cell = Vector2i(-1, -1)

func _process(_delta: float) -> void:
	if not world or not is_visible_in_tree():
		return
	var cell: Vector2i = world.cell_at(world.player.position)
	if cell != _last_cell:
		_last_cell = cell
		_reveal(cell)
	queue_redraw()

func _reveal(center: Vector2i) -> void:
	for dx in range(-REVEAL_CELLS, REVEAL_CELLS + 1):
		for dy in range(-REVEAL_CELLS, REVEAL_CELLS + 1):
			var cell := center + Vector2i(dx, dy)
			if _seen.has(cell) or Vector2(dx, dy).length() > REVEAL_CELLS:
				continue
			if cell.x < 0 or cell.y < 0 or cell.x >= world.layout.size.x or cell.y >= world.layout.size.y:
				continue
			_seen[cell] = true
			_image.set_pixelv(cell, _cell_color(cell))
	_texture.update(_image)

func _cell_color(cell: Vector2i) -> Color:
	if not world.layout.ground.has(cell):  # no floor (the home's unbuilt area)
		return Color.TRANSPARENT
	if world.layout.walls.has(cell):
		return WALL_COLOR
	if world.layout.ground[cell] == Tiles.WATER:
		return WATER_COLOR
	return FLOOR_COLOR

# Cell coordinates -> position in this control (cell (0,0) at the top corner of the diamond)
func _cell_transform() -> Transform2D:
	var across: float = size.x / 2.0 / world.layout.size.x
	var down: float = size.y / 2.0 / world.layout.size.y
	return Transform2D(Vector2(across, down), Vector2(-across, down), Vector2(size.x / 2.0, 0))

func _draw() -> void:
	if not world:
		return
	var t := _cell_transform()
	var s := Vector2(world.layout.size)
	var diamond := PackedVector2Array([t * Vector2.ZERO, t * Vector2(s.x, 0), t * s, t * Vector2(0, s.y)])
	draw_colored_polygon(diamond, BACK_COLOR)
	draw_set_transform_matrix(t)
	draw_texture(_texture, Vector2.ZERO)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	diamond.append(diamond[0])
	draw_polyline(diamond, WALL_COLOR, 1.0, true)
	if world.has_waypoint and _seen.has(world.layout.portal):
		draw_circle(t * (Vector2(world.layout.portal) + Vector2(0.5, 0.5)), 4.0, PORTAL_COLOR)
	if world.npc and world.npc.marker.visible:
		var cell: Vector2i = world.cell_at(world.npc.position)
		if _seen.has(cell):
			draw_circle(t * (Vector2(cell) + Vector2(0.5, 0.5)), 4.0, Color(QuestMarker.COLORS[world.npc.marker.state], 1.0))
	draw_circle(t * (Vector2(_last_cell) + Vector2(0.5, 0.5)), 4.0, PLAYER_COLOR)

class_name Tiles
## The 3D blocks, by the coordinates they have in the 2D game's atlas: (column = shape, row = materials).
## library() makes a GridMap's MeshLibrary of the ones it is asked for, add() puts another in; id() is a tile's number in it.

const CELL := 1.4  # metres (CELL in _dev/export_tiles.py)
const BLOCKS := preload("res://tiles/blocks.glb")
const ROWS := preload("res://tiles/rows.json")
const MATERIALS := "res://tiles/materials/%s.tres"
const WATER := Vector2i(1, 11)
const NONE := Vector2i(-1, -1)

static var _shapes: Array[ArrayMesh] = []  # by column, still in Blender's materials

static func id(tile: Vector2i) -> int:
	return tile.y * ROWS.data.shapes.size() + tile.x

## `solid`: the tiles that stop anyone walking, by a block-sized box raised `solid_up` metres
static func library(tiles: Array[Vector2i], solid: Array[Vector2i], solid_up := 0.0) -> MeshLibrary:
	var box := BoxShape3D.new()
	box.size = Vector3.ONE * CELL
	var made := MeshLibrary.new()
	for tile in tiles:
		if tile == NONE or id(tile) in made.get_item_list():
			continue
		add(made, tile)
		if tile in solid:
			made.set_item_shapes(id(tile), [box, Transform3D(Basis(), Vector3.UP * solid_up)])
	return made

static func add(to: MeshLibrary, tile: Vector2i) -> void:
	to.create_item(id(tile))
	to.set_item_name(id(tile), "%s %s" % [ROWS.data.rows[tile.y].name, ROWS.data.shapes[tile.x]])
	to.set_item_mesh(id(tile), mesh(tile))

static func mesh(tile: Vector2i) -> ArrayMesh:
	if _shapes.is_empty():
		var blocks := BLOCKS.instantiate()
		for shape: String in ROWS.data.shapes:
			_shapes.append((blocks.get_node(shape) as MeshInstance3D).mesh)
		blocks.free()
	var made: ArrayMesh = _shapes[tile.x].duplicate()
	for i in made.get_surface_count():
		made.surface_set_material(i, load(MATERIALS % ROWS.data.rows[tile.y][made.surface_get_material(i).resource_name]))
	return made

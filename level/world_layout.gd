class_name WorldLayout
extends RefCounted
## The plan of a world: which cells are floor, water, wall, tree or cone, what else stands on them, where the player starts and where the waypoint is.
## Only cells, nothing drawn (world.gd builds it). random() makes one from a seed, arena() a boss's; the rules and the order of the random
## rolls are the 2D game's, so a seed gives the same map there. home() makes the player's own (HomeLayout).

enum Layout {
	OPEN,  # caves of open floor from height noise; the player starts near the middle
	PATH,  # one narrow winding corridor with right-angle turns, a room at each turn
	WIDE_PATH,  # the same winding route but 11-19 cells wide, so the whole way is battleground
}

const LAYOUT_NAMES := ["Open World", "Narrow Path", "Wide Path"]  # by Layout: on a Depth Map's card
const LAYOUT_KEYS := ["open", "path", "wide"]  # by Layout: its card art's file names (map_card.gd)

# The winding layouts. half_width: cells either side of the centre line, from-to (1 = 3 wide);
# room: half-size of the open square at the start, each turn and the end (no bigger than the path = none);
# leg: cells between turns, from-to; lip: the wall along the open space is a block higher
const PATH_SHAPES := {
	Layout.PATH: {half_width = Vector2i(1, 1), room = 3, leg = Vector2i(14, 26), lip = false},
	Layout.WIDE_PATH: {half_width = Vector2i(5, 9), room = 0, leg = Vector2i(22, 34), lip = true},
}
const PATH_TURNS := Vector2i(4, 5)     # turns, from-to
const PATH_DIRECTIONS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]

# Height noise bands
const WATER_BELOW := -0.35
const WALL_ABOVE := 0.3
const CRYSTAL_ABOVE := 0.5

# Insolitus's arena
const ARENA_HEX := Vector2i(1, 0)
const ARENA_STEEL := Vector2i(1, 18)
const ARENA_FLOOR := Vector2i(1, 17)
const ARENA_RIM := Vector2i(1, 6)
const ARENA_WALL := Vector2i(1, 17)
const ARENA_PILLAR := Vector2i(2, 18)
const ARENA_PILLAR_TOP := Vector2i(2, 10)

var size: Vector2i
var theme: WorldTheme
var layout: Layout
var ground := {}  # cell -> tile: the floor
var levels: Array[Dictionary] = [{}, {}, {}, {}, {}]  # cell -> tile: the blocks on the floor, bottom one first
var walls := levels[0]  # standing on the floor (walls and cones)
var upper := levels[1]  # a second block up
var trees := {}   # cell -> frame of the 2D tree sheet (WorldTheme.tree_frames)
var lamps: Array[Vector2i] = []
var chests := {}   # cell -> {locked, toward: the cell it opens to, from it, sealed: Insolitus's, until he is dead}
var barrels := {}  # cell -> which of its turns (BARREL_TURNS)
var crates := {}   # cell -> which of its turns (CRATE_TURNS)
var start := Vector2i.ZERO
var portal := Vector2i.ZERO
var reach := {}   # cell -> steps from the start: everywhere the player can walk
var rng := RandomNumberGenerator.new()  # goes on from the map: the same seed rolls the same monsters too

var _open_cells: Array[Vector2i] = []
var _grid := AStarGrid2D.new()

const CHEST_CHANCE := 0.002  # of the open cells
const LOCKED_CHANCE := 0.3   # of the chests
const BARREL_TURNS := 8      # frames each has in its 2D sheet, a turn each
const CRATE_TURNS := 4
const CLEARING_CELLS := 2  # open floor this far around the waypoint, so nothing standing hides it

func _init(map_size: Vector2i, world_theme: WorldTheme) -> void:
	size = map_size
	theme = world_theme

## `forced`: a Layout to use (a Depth Map's), or -1 for the seed's own
static func random(world_seed: int, map_size: Vector2i, world_theme: WorldTheme, forced := -1) -> WorldLayout:
	var plan := WorldLayout.new(map_size, world_theme)
	plan._roll(world_seed, forced)
	return plan

static func home() -> WorldLayout:
	var plan := WorldLayout.new(HomeLayout.SIZE, HomeLayout.LOOK)
	plan.ground = HomeLayout.layers[&"ground"]
	for i in HomeLayout.BLOCKS.size():
		plan.levels[i] = HomeLayout.layers[HomeLayout.BLOCKS[i]]
	plan.walls = plan.levels[0]
	plan.upper = plan.levels[1]
	for cell: Vector2i in HomeLayout.props:
		if HomeLayout.props[cell].kind == &"tree":
			plan.trees[cell] = HomeLayout.props[cell].frame
	for cell: Vector2i in plan.ground:
		if HomeLayout.walkable(cell, Tiles.WATER):
			plan._open_cells.append(cell)
	plan._setup_grid()
	plan.portal = HomeLayout.portal
	plan.start = plan.nearest_open(HomeLayout.spawn)
	plan.reach = plan._walk_distances(plan.start)
	return plan

## Insolitus's: a round floor `across` cells wide, like a dish in a laboratory. Hex pavers in a steel ring in the middle,
## six pillars to hide behind, water round the rim, and walls that step up behind it (none toward the camera, to see over).
## The start is at the bottom of the screen, the waypoint and behind it his chest at the top
static func arena(across: int, world_theme: WorldTheme) -> WorldLayout:
	var plan := WorldLayout.new(Vector2i.ONE * (across + 10), world_theme)
	plan.layout = Layout.WIDE_PATH  # its light: dim enough for the lamps to show
	var middle := plan.size / 2
	var edge := across / 2.0
	for x in plan.size.x:
		for y in plan.size.y:
			var cell := Vector2i(x, y)
			var out := cell.distance_to(middle)
			if out < edge:
				plan.ground[cell] = ARENA_HEX if out < 2.5 else (ARENA_STEEL if out < 3.5 else (ARENA_FLOOR if out < edge - 1.5 else ARENA_RIM))
				plan._open_cells.append(cell)
			elif out < edge + 1.5:
				plan.ground[cell] = Tiles.WATER
			else:
				plan.ground[cell] = ARENA_FLOOR
				var steps := 0 if x + y > middle.x + middle.y else mini(1 + int(out - edge - 1.5), 4)
				for level in steps:
					plan.levels[level][cell] = ARENA_WALL
	plan._setup_grid()
	for i in 6:
		var angle := deg_to_rad(15 + 60 * i)  # none on the way from the start to the waypoint
		var pillar := middle + Vector2i((Vector2.from_angle(angle) * edge * 0.62).round())
		for level in 3:
			plan.levels[level][pillar] = ARENA_PILLAR if level < 2 else ARENA_PILLAR_TOP
		for cell in plan._neighbours(pillar):
			plan.ground[cell] = ARENA_STEEL
		plan.block_cell(pillar)
		plan.lamps.append(middle + Vector2i((Vector2.from_angle(angle) * (edge - 1.0)).round()))
		if i % 2 == 0:
			plan.barrels[middle + Vector2i((Vector2.from_angle(angle + 0.4) * (edge - 1.5)).round())] = i
	plan.chests[middle - Vector2i.ONE * 6] = {locked = false, toward = Vector2i.ONE, sealed = true}
	var behind: Array[Vector2i] = [middle - Vector2i(7, 7), middle - Vector2i(7, 6), middle - Vector2i(6, 7)]  # his chest: its loot lands in front
	for cell in plan.lamps + plan.barrels.keys() + plan.chests.keys() + behind:
		plan.block_cell(cell)
	plan.start = middle + Vector2i.ONE * 5
	plan.portal = middle - Vector2i.ONE * 4
	plan.reach = plan._walk_distances(plan.start)
	return plan

## The cells without floor that touch it
func edge() -> Array[Vector2i]:
	var cells := {}
	for cell: Vector2i in ground:
		for beside in _neighbours(cell):
			if not ground.has(beside):
				cells[beside] = true
	var list: Array[Vector2i] = []
	list.assign(cells.keys())
	return list

func _roll(world_seed: int, forced: int) -> void:
	rng.seed = world_seed
	var noise := FastNoiseLite.new()
	noise.seed = world_seed
	noise.frequency = 0.06

	start = size / 2
	var path: Array[Vector2i] = []
	var half_width := 0
	var room := 0
	layout = (rng.randi() % Layout.size()) as Layout  # rolled either way, so the rest of the seed is the same
	if forced >= 0:
		layout = forced as Layout
	if layout != Layout.OPEN:
		var shape: Dictionary = PATH_SHAPES[layout]
		half_width = rng.randi_range(shape.half_width.x, shape.half_width.y)
		room = maxi(shape.room, half_width)
		path = _winding_path(shape.leg, room)
	if path.is_empty():
		_lay_out_open(noise)
	else:
		_lay_out_path(noise, path, half_width, room, PATH_SHAPES[layout].lip)
		start = path[0]
	_add_shore()
	_setup_grid()
	_place_scenery(path)
	var spots := _wall_spots(path)
	for cell in _take_spots(spots, CHEST_CHANCE):
		var locked := rng.randf() < LOCKED_CHANCE
		_grid.set_point_solid(cell, true)
		chests[cell] = {locked = locked, toward = _open_side(cell), sealed = false}
	_place_against_walls(barrels, spots, theme.barrel_chance, BARREL_TURNS)
	_place_against_walls(crates, spots, theme.crate_chance, CRATE_TURNS)
	start = _cell_nearest(start, _largest_area().keys())
	reach = _walk_distances(start)
	var clear := reach.keys().filter(_is_clearing)
	portal = (clear if not clear.is_empty() else reach.keys()).reduce(func(a, b): return a if reach[a] >= reach[b] else b)

func _is_clearing(center: Vector2i) -> bool:
	for dx in range(-CLEARING_CELLS, CLEARING_CELLS + 1):
		for dy in range(-CLEARING_CELLS, CLEARING_CELLS + 1):
			if not reach.has(center + Vector2i(dx, dy)):
				return false
	return true

func nearest_open(cell: Vector2i) -> Vector2i:
	return _cell_nearest(cell, reach.keys() if not reach.is_empty() else _open_cells)

## Cells to walk through from one to another, without the first, going around blockers. Stops at the closest
## reachable cell if the target can't be reached.
func path_between(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	if not _grid.is_in_boundsv(from):
		return []
	var first := 1
	if _grid.is_point_solid(from):  # pushed onto a tree's cell: start from the open cell beside it
		var beside := _neighbours(from).filter(is_open)
		if beside.is_empty():
			return []
		from = beside[0]
		first = 0
	return _grid.get_id_path(from, to.clamp(Vector2i.ZERO, size - Vector2i.ONE), true).slice(first)

func is_open(cell: Vector2i) -> bool:
	return _grid.is_in_boundsv(cell) and not _grid.is_point_solid(cell)

## Whether every cell a straight line passes through is open, its ends included. In cells: (1.5, 0.5) is the middle of (1, 0)
func is_line_open(from: Vector2, to: Vector2) -> bool:
	var cell := Vector2i(from.floor())
	var last := Vector2i(to.floor())
	if not is_open(cell) or not is_open(last):
		return false
	var way := to - from
	var step := Vector2i(way.sign())
	var each := Vector2(1.0 / absf(way.x) if way.x else INF, 1.0 / absf(way.y) if way.y else INF)  # of the line, to cross a cell
	var next := Vector2(  # how far along it leaves this cell, each way
		(cell.x + 1 - from.x if way.x > 0.0 else from.x - cell.x) * each.x if way.x else INF,
		(cell.y + 1 - from.y if way.y > 0.0 else from.y - cell.y) * each.y if way.y else INF)
	for i in absi(last.x - cell.x) + absi(last.y - cell.y):
		if next.x < next.y:
			cell.x += step.x
			next.x += each.x
		else:
			cell.y += step.y
			next.y += each.y
		if not is_open(cell):
			return false
	return true

## What stood on `cell` is gone: it can be walked on
func clear_cell(cell: Vector2i) -> void:
	_grid.set_point_solid(cell, false)

## Something that stays now stands on `cell`
func block_cell(cell: Vector2i) -> void:
	_grid.set_point_solid(cell, true)
	reach.erase(cell)

## Cells the player can reach with open floor all around: something standing there closes no way through
func roomy_cells() -> Array:
	return reach.keys().filter(func(cell): return _neighbours(cell).all(func(c): return reach.has(c)))

func _neighbours(cell: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			if dx != 0 or dy != 0:
				cells.append(cell + Vector2i(dx, dy))
	return cells

# OPEN: height noise makes water (low), floor, and walls or crystal (high); the map edge is all wall
func _lay_out_open(noise: FastNoiseLite) -> void:
	for x in size.x:
		for y in size.y:
			var cell := Vector2i(x, y)
			var h := noise.get_noise_2dv(cell)
			var edge := x == 0 or y == 0 or x == size.x - 1 or y == size.y - 1
			if h < WATER_BELOW and not edge:
				ground[cell] = Tiles.WATER
				continue
			ground[cell] = theme.floor_tile
			if edge or h > WALL_ABOVE:
				walls[cell] = theme.high_wall_tile if h > CRYSTAL_ABOVE else theme.wall_tile
			else:
				_open_cells.append(cell)

# PATH, WIDE_PATH: everything is wall (crystal where the noise is high) except `half_width` cells
# either side of `path`, and `room` cells around its start, each turn and its end
func _lay_out_path(noise: FastNoiseLite, path: Array[Vector2i], half_width: int, room: int, lip: bool) -> void:
	var open := {}
	for i in path.size():
		var turn := i == 0 or i == path.size() - 1 or (path[i] - path[i - 1]) != (path[i + 1] - path[i])
		var r := room if turn else half_width
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				open[path[i] + Vector2i(dx, dy)] = true
	for x in size.x:
		for y in size.y:
			var cell := Vector2i(x, y)
			ground[cell] = theme.floor_tile
			if open.has(cell):
				_open_cells.append(cell)
				continue
			walls[cell] = theme.high_wall_tile if noise.get_noise_2dv(cell) > CRYSTAL_ABOVE else theme.wall_tile
			if lip and _neighbours(cell).any(func(c): return open.has(c)):
				upper[cell] = walls[cell]

# The centre line of a winding path: straight legs of `leg` cells joined by right-angle turns, far
# enough inside the map and from earlier legs for open space `reach_cells` either side of it.
# Empty if no such path was found (then use OPEN instead).
func _winding_path(leg_cells: Vector2i, reach_cells: int) -> Array[Vector2i]:
	var margin := reach_cells + 2  # wall between the open space and the map edge
	var gap := 2 * reach_cells + 3  # wall between neighbouring legs, so no shortcut opens between them
	var inner := Rect2i(Vector2i(margin, margin), size - Vector2i(2 * margin, 2 * margin))
	for attempt in 50:
		var at := inner.position + Vector2i(rng.randi() % inner.size.x, rng.randi() % inner.size.y)
		var path: Array[Vector2i] = [at]
		var dir := Vector2i.ZERO
		var legs := rng.randi_range(PATH_TURNS.x, PATH_TURNS.y) + 1
		for leg in legs:
			var options: Array[Vector2i] = []
			for d in PATH_DIRECTIONS:
				if d != dir and d != -dir:  # the first leg may go any way, later ones turn
					options.insert(rng.randi() % (options.size() + 1), d)
			var next := _next_leg(at, options, path, inner, leg_cells, gap)
			if next.is_empty():
				break
			path.append_array(next)
			at = next[-1]
			dir = next[1] - next[0]
			if leg == legs - 1:
				return path
	return []

# A straight leg from `at` in the first of `directions` that fits, or empty if none does
func _next_leg(at: Vector2i, directions: Array[Vector2i], path: Array[Vector2i],
		inner: Rect2i, leg_cells: Vector2i, gap: int) -> Array[Vector2i]:
	for d in directions:
		var length := rng.randi_range(leg_cells.x, leg_cells.y)
		var leg: Array[Vector2i] = []
		for step in range(1, length + 1):
			leg.append(at + d * step)
		if inner.has_point(leg[-1]) and _keeps_apart(leg, path, gap):
			return leg
	return []

# True if no cell of `leg` comes within `gap` of `path`, except near where it joins the path's end
func _keeps_apart(leg: Array[Vector2i], path: Array[Vector2i], gap: int) -> bool:
	for cell in leg:
		for i in path.size() - gap:
			var d := (cell - path[i]).abs()
			if maxi(d.x, d.y) < gap:
				return false
	return true

# Floor touching water becomes a rim, so pools have a deliberate edge
func _add_shore() -> void:
	for cell: Vector2i in ground:
		if ground[cell] == theme.floor_tile and _neighbours(cell).any(func(c): return ground.get(c) == Tiles.WATER):
			ground[cell] = theme.shore_tile

func _setup_grid() -> void:
	_grid.region = Rect2i(Vector2i.ZERO, size)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	_grid.fill_solid_region(_grid.region, true)
	for cell in _open_cells:
		_grid.set_point_solid(cell, false)

# Trees, cones and lamp posts, never on the centre line of a path, so the way through stays open
func _place_scenery(path: Array[Vector2i]) -> void:
	for cell in _open_cells:
		var roll := rng.randf()
		if cell in path:
			continue
		if roll < theme.tree_chance:
			trees[cell] = rng.randi_range(theme.tree_frames.x, theme.tree_frames.y)
		elif roll < theme.tree_chance + theme.cone_chance:
			walls[cell] = theme.cone_tile
		elif roll < theme.tree_chance + theme.cone_chance + theme.lamp_chance:
			lamps.append(cell)
		else:
			continue
		_grid.set_point_solid(cell, true)

# Where chests, barrels and crates may stand: a wall (or the map edge, not a cone) behind them on screen and open floor in
# front, so a tall wall never hides one. Only in the largest connected area (trees and cones are already placed), so none
# ends up sealed in a pocket between walls; never on the centre line of a path.
func _wall_spots(path: Array[Vector2i]) -> Array[Vector2i]:
	var area := _largest_area()
	return _open_cells.filter(func(c): return area.has(c) and not c in path and _is_wall_spot(c))

# Takes random cells out of `spots`, as many as `chance` of the open cells would give, and the cells around each, so
# nothing stands in front of a chest or closes a way through
func _take_spots(spots: Array[Vector2i], chance: float) -> Array[Vector2i]:
	var taken: Array[Vector2i] = []
	for i in roundi(chance * _open_cells.size()):
		if spots.is_empty():
			break
		var cell: Vector2i = spots.pop_at(rng.randi() % spots.size())
		taken.append(cell)
		for near in _neighbours(cell):
			spots.erase(near)
	return taken

func _place_against_walls(into: Dictionary, spots: Array[Vector2i], chance: float, turns: int) -> void:
	for cell in _take_spots(spots, chance):
		_grid.set_point_solid(cell, true)
		into[cell] = rng.randi() % turns

# A wall right behind `cell` (up the screen), nothing standing in front of it (down the screen), and not in a gap: an
# open cell behind it can still be reached around its side
func _is_wall_spot(cell: Vector2i) -> bool:
	if not is_open(cell):
		return false
	for near in _neighbours(cell):
		var down := near.x + near.y - cell.x - cell.y  # the screen
		if down > 0 and not is_open(near):
			return false
	for d: Vector2i in [Vector2i.LEFT, Vector2i.UP]:
		if is_open(cell + d) and not is_open(cell + d + (Vector2i.DOWN if d == Vector2i.LEFT else Vector2i.RIGHT)):
			return false
	return _is_wall(cell + Vector2i.LEFT) or _is_wall(cell + Vector2i.UP)

# A wall or the map edge (cones and trees are not walls)
func _is_wall(cell: Vector2i) -> bool:
	return not _grid.is_in_boundsv(cell) or walls.get(cell, theme.cone_tile) != theme.cone_tile

# Which way a chest on `cell` opens: onto the free cell opposite a wall (one of them at random, if it stands in a corner)
func _open_side(cell: Vector2i) -> Vector2i:
	var free: Array[Vector2i] = []
	for d: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		if _is_wall(cell - d) and is_open(cell + d):
			free.append(d)
	return free[rng.randi() % free.size()]  # _is_wall_spot() makes sure there is one

func _cell_nearest(target: Vector2i, cells: Array) -> Vector2i:
	return cells.reduce(func(a, b): return b if b.distance_squared_to(target) < a.distance_squared_to(target) else a)

# Steps from `from` to every walkable cell it connects to (cell -> steps)
func _walk_distances(from: Vector2i) -> Dictionary:
	var steps := {from: 0}
	var queue: Array[Vector2i] = [from]
	var at := 0
	while at < queue.size():
		var cell := queue[at]
		at += 1
		for d in PATH_DIRECTIONS:
			if not steps.has(cell + d) and is_open(cell + d):
				steps[cell + d] = steps[cell] + 1
				queue.append(cell + d)
	return steps

# The biggest set of walkable cells that all connect to each other
func _largest_area() -> Dictionary:
	var seen := {}
	var best := {}
	for cell in _open_cells:
		if seen.has(cell) or not is_open(cell):
			continue
		var area := _walk_distances(cell)
		seen.merge(area)
		if area.size() > best.size():
			best = area
	return best

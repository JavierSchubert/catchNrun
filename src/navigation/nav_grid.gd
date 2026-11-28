class_name NavGrid
extends RefCounted
## Grid pathfinding around structures (WP-19). It runs on the host only, like movement.
##
## An AStarGrid2D covers the same cells as ConstructionManager.grid (48 px cells, origin
## Unit.MAP_BOUNDS.position). These cells are solid: the footprint of every node in group
## "buildings" and the Item Shop footprint. ConstructionManager registers its grid in _ready
## and unregisters it on exit. Without a registered grid (tests, sandboxes without a
## ConstructionManager) NavigationPaths falls back to a straight line.
##
## Building._ready / _exit_tree call mark_dirty(). The grid is rebuilt lazily on the next path
## request, and once on the next frame, after which the host re-paths every unit in group
## "units" that has an active move order.

## Clearance for line-of-sight smoothing. It is a little below the Unit body radius (16 px), so a
## unit that slides along a wall still has line of sight along that wall.
const CLEARANCE := 15.0
## Sampling step for the line-of-sight check, as a fraction of the cell size.
const LOS_STEP_FRACTION := 0.25
const NO_CELL := Vector2i(-2147483647, -2147483647)

static var _active: NavGrid = null

var grid: BuildGrid
var astar := AStarGrid2D.new()
var dirty := true
## Number of rebuilds so far (used by tests).
var rebuild_count := 0

var _flush_queued := false
## Unreachable (partial) A* results keyed by Vector4i(start cell, goal cell), cleared on rebuild.
## A Hunter chasing a Runner walled into a closed box re-orders a move every frame once it has
## reached the closest reachable cell; without this cache each re-order would be a full partial
## A* search over the outside area (~1 ms per call on the 106x74 grid).
var _partial_cache := {}
const PARTIAL_CACHE_MAX := 64
## True when the most recent find_path() could not reach its goal cell (used by tests / callers).
var last_path_partial := false


func _init(p_grid: BuildGrid) -> void:
	grid = p_grid


## Makes `p_grid` the grid that NavigationPaths uses. Returns the new NavGrid.
static func register(p_grid: BuildGrid) -> NavGrid:
	_active = NavGrid.new(p_grid)
	return _active


## Stops pathfinding on `p_grid`. It does nothing if another grid was registered later.
static func unregister(p_grid: BuildGrid) -> void:
	if _active != null and _active.grid == p_grid:
		_active = null


static func active() -> NavGrid:
	return _active


## Called by Building._ready / _exit_tree. It is cheap: it sets a flag and queues one flush.
static func mark_dirty() -> void:
	if _active != null:
		_active.invalidate()


func invalidate() -> void:
	dirty = true
	if _flush_queued:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	_flush_queued = true
	if not tree.process_frame.is_connected(_flush):
		tree.process_frame.connect(_flush, CONNECT_ONE_SHOT)


func ensure_built() -> void:
	if dirty:
		_rebuild()


## Waypoints from `from` to `to` that go around structures. The last point is `to` when that
## point is walkable and reachable. A target in a solid cell snaps to the nearest walkable cell.
## An unreachable target gives a path to the closest reachable cell.
func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	ensure_built()
	var start := nearest_walkable_cell(grid.world_to_cell(from), from)
	var goal := nearest_walkable_cell(grid.world_to_cell(to), to)
	last_path_partial = false
	if start == NO_CELL or goal == NO_CELL:
		return PackedVector2Array([to])
	var cache_key := Vector4i(start.x, start.y, goal.x, goal.y)
	if _partial_cache.has(cache_key):
		last_path_partial = true
		var cached_cell: Vector2i = _partial_cache[cache_key]
		return PackedVector2Array([_clamp_into_cell(to, cached_cell)])
	var ids: Array[Vector2i] = astar.get_id_path(start, goal, true)
	if ids.is_empty():
		return PackedVector2Array([to])
	var last_cell: Vector2i = ids[ids.size() - 1]
	if last_cell != goal:
		last_path_partial = true
		## Only cache once the unit already stands in the closest reachable cell: from there the
		## answer is a one-point path, so replaying it is exact and costs nothing.
		if start == last_cell:
			if _partial_cache.size() >= PARTIAL_CACHE_MAX:
				_partial_cache.clear()
			_partial_cache[cache_key] = last_cell
	var final_point := to
	if last_cell != goal or not is_world_walkable(to):
		final_point = _clamp_into_cell(to, last_cell)

	var corners := remove_collinear(ids)
	var points: Array[Vector2] = [from]
	var start_snapped := _clamped_cell(grid.world_to_cell(from)) != start
	for i in corners.size():
		if i == 0 and not start_snapped:
			continue
		points.append(grid.cell_to_world_center(corners[i]))
	if points.size() > 1 and corners.size() > 1:
		points[points.size() - 1] = final_point
	else:
		points.append(final_point)
	return string_pull(points)


## Keeps the first and last cells and every cell where the step direction changes.
static func remove_collinear(ids: Array[Vector2i]) -> Array[Vector2i]:
	if ids.size() <= 2:
		return ids.duplicate()
	var out: Array[Vector2i] = [ids[0]]
	for i in range(1, ids.size() - 1):
		if ids[i] - ids[i - 1] != ids[i + 1] - ids[i]:
			out.append(ids[i])
	out.append(ids[ids.size() - 1])
	return out


## Greedy string pull: from each kept point, jump to the farthest later point in line of sight.
## The next point is always kept, so a unit squeezed against a wall still gets a path.
## `points[0]` is the start position and is not part of the result.
func string_pull(points: Array[Vector2]) -> PackedVector2Array:
	var out := PackedVector2Array()
	var i := 0
	while i < points.size() - 1:
		var j := points.size() - 1
		while j > i + 1 and not segment_clear(points[i], points[j]):
			j -= 1
		out.append(points[j])
		i = j
	return out


## True when a body of radius CLEARANCE can travel from `a` to `b` without touching a solid cell.
## The clearance shrinks to 0 at both ends, so a point next to a wall can still be reached.
func segment_clear(a: Vector2, b: Vector2) -> bool:
	var length := a.distance_to(b)
	var step := maxf(grid.cell_size * LOS_STEP_FRACTION, 1.0)
	var samples := maxi(int(ceil(length / step)), 1)
	for k in samples + 1:
		var p := a.lerp(b, float(k) / float(samples))
		var r := minf(CLEARANCE, minf(p.distance_to(a), p.distance_to(b)))
		if _box_touches_solid(p, r):
			return false
	return true


func is_cell_solid(cell: Vector2i) -> bool:
	return astar.is_in_boundsv(cell) and astar.is_point_solid(cell)


## Points outside the grid count as walkable: no structure can be placed there.
func is_world_walkable(world_pos: Vector2) -> bool:
	ensure_built()
	return not is_cell_solid(grid.world_to_cell(world_pos))


## Nearest walkable cell to `cell` (clamped into the grid). Ties go to the cell whose center is
## nearest to `near`. Returns NO_CELL when every cell is solid.
func nearest_walkable_cell(cell: Vector2i, near: Vector2) -> Vector2i:
	ensure_built()
	var origin := _clamped_cell(cell)
	if not astar.is_point_solid(origin):
		return origin
	var region := astar.region
	var max_ring := maxi(region.size.x, region.size.y)
	for ring in range(1, max_ring + 1):
		var best := NO_CELL
		var best_dist := INF
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if absi(dx) != ring and absi(dy) != ring:
					continue
				var c := origin + Vector2i(dx, dy)
				if not astar.is_in_boundsv(c) or astar.is_point_solid(c):
					continue
				var d := grid.cell_to_world_center(c).distance_squared_to(near)
				if d < best_dist:
					best_dist = d
					best = c
		if best != NO_CELL:
			return best
	return NO_CELL


func solid_cell_count() -> int:
	ensure_built()
	var count := 0
	var region := astar.region
	for y in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			if astar.is_point_solid(Vector2i(x, y)):
				count += 1
	return count


func _rebuild() -> void:
	dirty = false
	rebuild_count += 1
	_partial_cache.clear()
	var cell := grid.cell_size
	astar.region = grid.bounds_cells
	astar.cell_size = Vector2(cell, cell)
	## Point position = offset + id * cell_size, so point positions are cell centers.
	astar.offset = grid.origin + Vector2(cell, cell) * 0.5
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	## update() only resets the points when region / cell size changed, so solids from the last
	## build survive it. Clear them explicitly.
	astar.update()
	astar.fill_solid_region(astar.region, false)
	for solid in _collect_solid_cells():
		if astar.is_in_boundsv(solid):
			astar.set_point_solid(solid, true)


func _collect_solid_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return cells
	for node in tree.get_nodes_in_group("buildings"):
		if not node is Building or not node.is_inside_tree() or node.is_queued_for_deletion():
			continue
		var building := node as Building
		if building.grid == grid:
			cells.append_array(grid.cells_in_footprint(building.anchor_cell, building.footprint))
		else:
			## No grid, or another grid (legacy test scenes): use the world rectangle.
			cells.append_array(_cells_in_rect(building.world_rect()))
	for node in tree.get_nodes_in_group("item_shop"):
		if not node is ItemShop or not node.is_inside_tree() or node.is_queued_for_deletion():
			continue
		var shop := node as ItemShop
		if shop.grid == grid:
			cells.append_array(grid.cells_in_footprint(shop.anchor_cell, ItemShop.FOOTPRINT))
		else:
			cells.append_array(_cells_in_rect(shop.world_rect()))
	return cells


func _cells_in_rect(rect: Rect2) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return cells
	var eps := Vector2(0.5, 0.5)
	var top_left := grid.world_to_cell(rect.position + eps)
	var bottom_right := grid.world_to_cell(rect.end - eps)
	for y in range(top_left.y, bottom_right.y + 1):
		for x in range(top_left.x, bottom_right.x + 1):
			cells.append(Vector2i(x, y))
	return cells


func _box_touches_solid(p: Vector2, r: float) -> bool:
	var half := Vector2(r, r)
	var lo := grid.world_to_cell(p - half)
	var hi := grid.world_to_cell(p + half)
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			if is_cell_solid(Vector2i(x, y)):
				return true
	return false


func _clamped_cell(cell: Vector2i) -> Vector2i:
	var region := astar.region
	return Vector2i(
		clampi(cell.x, region.position.x, region.end.x - 1),
		clampi(cell.y, region.position.y, region.end.y - 1)
	)


## Nearest point to `world_pos` inside `cell`, kept CLEARANCE + 1 px away from the cell edges.
func _clamp_into_cell(world_pos: Vector2, cell: Vector2i) -> Vector2:
	var top_left := grid.cell_to_world_top_left(cell)
	var margin := minf(CLEARANCE + 1.0, grid.cell_size * 0.5)
	return Vector2(
		clampf(world_pos.x, top_left.x + margin, top_left.x + grid.cell_size - margin),
		clampf(world_pos.y, top_left.y + margin, top_left.y + grid.cell_size - margin)
	)


func _flush() -> void:
	_flush_queued = false
	if _active != self:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var mp := tree.get_multiplayer()
	if mp == null or not mp.is_server():
		return
	ensure_built()
	repath_active_orders(tree)


## Host only: every unit with an active move order walks again from where it is to the stored
## destination, on the new grid.
func repath_active_orders(tree: SceneTree) -> int:
	var count := 0
	for node in tree.get_nodes_in_group("units"):
		if not node is Node2D or not node.is_inside_tree() or node.is_queued_for_deletion():
			continue
		var movement := node.get("movement") as UnitMovement
		if movement == null or not movement.has_order():
			continue
		movement.repath((node as Node2D).global_position)
		count += 1
	return count

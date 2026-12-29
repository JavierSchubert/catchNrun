class_name NavigationMap
extends Node
## Ways around cliffs, lava and structures (WP-26, docs/controls.README.md §4.1). Host only.
##
## Straight first: a free straight line is the way. Only a blocked one is searched on a grid
## (AStarGrid2D) of points the body can stand on, one grid per body size. The terrain part is
## measured once with the real collision shapes; structures and deposits are compared with the
## grid at every search, so nothing has to report that it was built or destroyed.
##
## Runners jump up and down cliffs (climbing_way): they search a second grid in which the cliffs
## can be crossed at CLIMB_COST; lava, props, the border and structures stay in the way.
##
## One per map (child of the ArenaMap, made on first use). Without a map there are no detours.

const NODE_NAME := "NavigationMap"
## Distance of the grid points; the build grid (64 px) is a multiple, so doors have points.
const STEP := 16.0
## The grid lets a body this much closer to obstacles than it can stand: tight doors must have
## points. Bodies slide along the last pixels.
const SQUEEZE := 4.0
const HUNTER_SQUEEZE := 2.0
const BIG_BODY := 30.0
## A target inside an obstacle: the nearest free point within so many grid steps is taken.
const SNAP_RINGS := 14
## Terrain is measured in blocks of so many points first; a free block is done with one query.
const BLOCK := 8
## A step across a cliff counts as so many steps on the ground: he takes a ramp that is right
## there, and jumps everywhere else.
const CLIMB_COST := 1.2
const TERRAIN := PhysicsLayers.OBSTACLE
const SOLID := PhysicsLayers.OBSTACLE | PhysicsLayers.BUILDING

class Grid:
	var radius := 0.0
	var astar := AStarGrid2D.new()
	## Per point: 1 = the body cannot stand there, 0 = free.
	var solid := PackedByteArray()
	var terrain := PackedByteArray()
	## Climbing grid only: 1 = a cliff, to be jumped over; nobody stands there.
	var cliff := PackedByteArray()
	## Structures and deposits on each point (they overlap).
	var covers := PackedByteArray()
	## Obstacle instance id -> the points it covers.
	var known := {}
	## Free points in a row next to each other: (first x, last x, y, area). Runs with the same
	## area hang together. Rebuilt when something has changed.
	var runs: Array[Vector4i] = []
	var runs_valid := false

## Physics frames until the collision shapes of a new map can be asked.
const SETTLE_FRAMES := 3

var _grids := {}
var _frames := 0
var _size := Vector2i.ZERO
var _origin := Vector2.ZERO


## The map's navigation, null where there is no map (isolated tests).
static func for_body(body: Node2D) -> NavigationMap:
	if body == null or not body.is_inside_tree():
		return null
	var map := ArenaMap.find_in(body.get_tree())
	if map == null:
		return null
	var found := map.get_node_or_null(NODE_NAME) as NavigationMap
	if found == null:
		found = NavigationMap.new()
		found.name = NODE_NAME
		map.add_child(found)
	return found


func _init() -> void:
	_origin = PlateauMap.world_bounds().position
	_size = Vector2i(PlateauMap.world_bounds().size / STEP) + Vector2i.ONE


## Measures the terrain at the start of the match, one body size per frame, not at the first click.
func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames < SETTLE_FRAMES:
		return
	var step := _frames - SETTLE_FRAMES
	var config := load("res://balance/units/%s.tres" % ("hunter" if step == 1 else "runner")) as RoleConfig
	_grid(config.body_radius, step == 2 and config.cliff_jump_speed > 0.0)
	set_physics_process(step < 2)


## Waypoints from `from` to `to`, never empty. An unreachable target ends at the nearest point
## that can be reached.
func way(from: Vector2, to: Vector2, radius: float) -> PackedVector2Array:
	if _frames < SETTLE_FRAMES or _is_free_line(from, to, radius):
		return PackedVector2Array([to])
	var grid := _grid(radius)
	_update_obstacles(grid)
	var start := _nearest_free(grid, _cell(from))
	if start.x < 0:
		return PackedVector2Array([to])
	var cells := grid.astar.get_id_path(start, _nearest_reachable(grid, start, _cell(to)))
	if cells.is_empty():
		return PackedVector2Array([to])
	var points := PackedVector2Array([from])
	for i in cells.size():
		## Only the corners.
		if i == 0 or i == cells.size() - 1 or cells[i] - cells[i - 1] != cells[i + 1] - cells[i]:
			points.append(_point(cells[i]))
	## The exact target when the body can stand there.
	if _is_free_line(points[-1], to, radius):
		points.append(to)
	return _pull_tight(points, radius)


static func walk_only(points: PackedVector2Array) -> Dictionary:
	var jumps := PackedByteArray()
	jumps.resize(points.size())
	return {"points": points, "jumps": jumps}


## way() for a unit that can jump cliffs. Returns {points, jumps} (NavigationPaths.climbing).
func climbing_way(from: Vector2, to: Vector2, radius: float) -> Dictionary:
	if _frames < SETTLE_FRAMES or _is_free_line(from, to, radius):
		return walk_only(PackedVector2Array([to]))
	var grid := _grid(radius, true)
	_update_obstacles(grid)
	var start := _nearest_free(grid, _cell(from))
	if start.x < 0:
		return walk_only(PackedVector2Array([to]))
	## A click onto the cliff itself means the nearest ground next to it.
	var target := _cell(to)
	if grid.cliff[_index(target)] == 1:
		var beside := _nearest_free(grid, target)
		target = beside if beside.x >= 0 else target
	var cells := grid.astar.get_id_path(start, _nearest_reachable(grid, start, target))
	while not cells.is_empty() and grid.cliff[_index(cells[-1])] == 1:
		cells.pop_back()
	if cells.is_empty():
		return walk_only(PackedVector2Array([from]))
	var points := PackedVector2Array()
	var jumps := PackedByteArray()
	var walk := PackedVector2Array([from])
	var over_cliff := false
	for cell in cells:
		if grid.cliff[_index(cell)] == 1:
			over_cliff = true
			continue
		if over_cliff:
			over_cliff = false
			_append_walk(points, jumps, walk, radius)
			points.append(_point(cell))
			jumps.append(1)
			walk = PackedVector2Array()
		walk.append(_point(cell))
	if _is_free_line(walk[-1], to, radius):
		walk.append(to)
	_append_walk(points, jumps, walk, radius)
	return {"points": points, "jumps": jumps}


## Adds a stretch on foot (it starts where the last one ended) without its needless corners.
func _append_walk(points: PackedVector2Array, jumps: PackedByteArray, walk: PackedVector2Array, radius: float) -> void:
	for point in _pull_tight(_corners(walk), radius):
		points.append(point)
		jumps.append(0)


static func _corners(line: PackedVector2Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for i in line.size():
		if i == 0 or i == line.size() - 1 or not (line[i] - line[i - 1]).is_equal_approx(line[i + 1] - line[i]):
			result.append(line[i])
	return result


## True when nothing solid stands where a body wants to be (the landing point of a jump). Measured
## like the grid: stricter, and a landing point the way chose could never be used.
func can_stand(at: Vector2, radius: float) -> bool:
	var params := _circle(radius - _squeeze(radius), SOLID)
	params.transform = Transform2D(0.0, at)
	return _space().intersect_shape(params, 1).is_empty()


## Leaves out every corner the body can skip.
func _pull_tight(points: PackedVector2Array, radius: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	var at := 0
	while at < points.size() - 1:
		var next := at + 1
		for further in range(points.size() - 1, at + 1, -1):
			if _is_free_line(points[at], points[further], radius):
				next = further
				break
		result.append(points[next])
		at = next
	return result


## The body fits along the whole line (real collision shapes).
func _is_free_line(from: Vector2, to: Vector2, radius: float) -> bool:
	var params := _circle(radius - _squeeze(radius) * 0.5, SOLID)
	params.transform = Transform2D(0.0, from)
	params.motion = to - from
	var space := _space()
	if space == null or space.cast_motion(params)[1] < 1.0:
		return false
	## A shape that already overlaps at the start does not count as a hit.
	params.motion = Vector2.ZERO
	return space.intersect_shape(params, 1).is_empty()


func _space() -> PhysicsDirectSpaceState2D:
	return (get_parent() as Node2D).get_world_2d().direct_space_state


static func _squeeze(radius: float) -> float:
	return HUNTER_SQUEEZE if radius > BIG_BODY else SQUEEZE


func _circle(radius: float, mask: int) -> PhysicsShapeQueryParameters2D:
	var shape := CircleShape2D.new()
	shape.radius = radius
	var params := PhysicsShapeQueryParameters2D.new()
	params.shape = shape
	params.collision_mask = mask
	return params


func _cell(world: Vector2) -> Vector2i:
	return Vector2i(((world - _origin) / STEP).round()).clamp(Vector2i.ZERO, _size - Vector2i.ONE)


func _point(cell: Vector2i) -> Vector2:
	return _origin + Vector2(cell) * STEP


func _is_open(grid: Grid, cell: Vector2i) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= _size.x or cell.y >= _size.y:
		return false
	var i := _index(cell)
	return grid.solid[i] == 0 and (grid.cliff.is_empty() or grid.cliff[i] == 0)


func _index(cell: Vector2i) -> int:
	return cell.y * _size.x + cell.x


## The free point closest to `cell`, (-1, -1) without one nearby.
func _nearest_free(grid: Grid, cell: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_distance := INF
	for ring in SNAP_RINGS + 1:
		if best_distance <= ring * ring:
			break
		for y in range(-ring, ring + 1):
			for x in range(-ring, ring + 1, 1 if absi(y) == ring else maxi(ring * 2, 1)):
				var distance := float(x * x + y * y)
				if distance < best_distance and _is_open(grid, cell + Vector2i(x, y)):
					best = cell + Vector2i(x, y)
					best_distance = distance
	return best


## The point nearest to `cell` that can be reached from `start`. Known before the search, because
## a search for a closed-off target would look at the whole map.
func _nearest_reachable(grid: Grid, start: Vector2i, cell: Vector2i) -> Vector2i:
	if not grid.runs_valid:
		_find_runs(grid)
	var area := 0
	for run in grid.runs:
		if run.z == start.y and run.x <= start.x and start.x <= run.y:
			area = run.w
			break
	var best := start
	var best_distance := INF
	for run in grid.runs:
		if run.w == area:
			var at := Vector2i(clampi(cell.x, run.x, run.y), run.z)
			var distance := float(at.distance_squared_to(cell))
			if distance < best_distance:
				best = at
				best_distance = distance
	return best


func _find_runs(grid: Grid) -> void:
	var runs: Array[Vector4i] = []
	var parent := PackedInt32Array()
	var above := 0 ## first run of the row above
	for y in _size.y:
		var row_start := y * _size.x
		var row_end := row_start + _size.x
		var row := runs.size()
		var from := grid.solid.find(0, row_start)
		while from >= 0 and from < row_end:
			var to := grid.solid.find(1, from)
			if to < 0 or to > row_end:
				to = row_end
			parent.append(runs.size())
			runs.append(Vector4i(from - row_start, to - 1 - row_start, y, runs.size()))
			from = grid.solid.find(0, to) if to < row_end else -1
		## Join it with the runs right above.
		var upper := above
		var lower := row
		while upper < row and lower < runs.size():
			if runs[upper].x <= runs[lower].y and runs[lower].x <= runs[upper].y:
				parent[_root(parent, lower)] = _root(parent, upper)
			if runs[upper].y < runs[lower].y:
				upper += 1
			else:
				lower += 1
		above = row
	for i in runs.size():
		runs[i].w = _root(parent, i)
	grid.runs = runs
	grid.runs_valid = true


static func _root(parent: PackedInt32Array, run: int) -> int:
	while parent[run] != run:
		parent[run] = parent[parent[run]]
		run = parent[run]
	return run


# --- Grid ----------------------------------------------------------------------------

func _grid(radius: float, climbing := false) -> Grid:
	var key := Vector2i(roundi(radius), int(climbing))
	if _grids.has(key):
		return _grids[key]
	var grid := Grid.new()
	grid.radius = radius
	grid.astar.region = Rect2i(Vector2i.ZERO, _size)
	grid.astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.astar.update()
	grid.terrain.resize(_size.x * _size.y)
	grid.covers.resize(_size.x * _size.y)
	grid.solid.resize(_size.x * _size.y)
	var cliffs: Array[RID] = []
	if climbing:
		for body in (get_parent() as ArenaMap).cliff_bodies():
			cliffs.append(body.get_rid())
	_measure_terrain(grid, cliffs)
	if climbing:
		_mark_cliffs(grid, _grid(radius))
	_grids[key] = grid
	return grid


## Cliffs = what blocks somebody on foot but not in the grid measured without them.
func _mark_cliffs(grid: Grid, on_foot: Grid) -> void:
	grid.cliff.resize(grid.terrain.size())
	for i in grid.terrain.size():
		if on_foot.terrain[i] == 1 and grid.terrain[i] == 0:
			grid.cliff[i] = 1
			@warning_ignore("integer_division")
			grid.astar.set_point_weight_scale(Vector2i(i % _size.x, i / _size.x), CLIMB_COST)


func _measure_terrain(grid: Grid, ignored: Array[RID] = []) -> void:
	var space := _space()
	var reach := grid.radius - _squeeze(grid.radius)
	var point := _circle(reach, TERRAIN)
	var block := PhysicsShapeQueryParameters2D.new()
	var box := RectangleShape2D.new()
	block.shape = box
	block.collision_mask = TERRAIN
	## Deposits come and go: they are obstacles like structures.
	for node in get_tree().get_nodes_in_group(MineralDeposit.GROUP):
		ignored.append((node as CollisionObject2D).get_rid())
	point.exclude = ignored
	block.exclude = ignored
	box.size = Vector2.ONE * ((BLOCK - 1) * STEP + reach * 2.0)
	for by in range(0, _size.y, BLOCK):
		for bx in range(0, _size.x, BLOCK):
			block.transform = Transform2D(0.0, _origin + (Vector2(bx, by) + Vector2.ONE * (BLOCK - 1) * 0.5) * STEP)
			if space.intersect_shape(block, 1).is_empty():
				continue
			for y in range(by, mini(by + BLOCK, _size.y)):
				for x in range(bx, mini(bx + BLOCK, _size.x)):
					point.transform = Transform2D(0.0, _point(Vector2i(x, y)))
					if not space.intersect_shape(point, 1).is_empty():
						grid.terrain[y * _size.x + x] = 1
						grid.solid[y * _size.x + x] = 1
						grid.astar.set_point_solid(Vector2i(x, y))


## Takes over what was built, destroyed or dug up since the last search.
func _update_obstacles(grid: Grid) -> void:
	var now := {}
	for group: StringName in [&"buildings", &"item_shop", MineralDeposit.GROUP]:
		for node in get_tree().get_nodes_in_group(group):
			var body := node as StaticBody2D
			if body == null or body.is_queued_for_deletion():
				continue
			var shape := body.get("collision_shape") as CollisionShape2D
			if shape == null:
				shape = body.get("_shape") as CollisionShape2D
			if shape != null and shape.shape != null and not shape.disabled:
				now[body.get_instance_id()] = shape
	for id: int in grid.known.keys():
		if not now.has(id):
			_cover(grid, grid.known[id], -1)
			grid.known.erase(id)
	for id: int in now:
		if not grid.known.has(id):
			grid.known[id] = _points_near(now[id], grid.radius - _squeeze(grid.radius))
			_cover(grid, grid.known[id], 1)


func _cover(grid: Grid, points: PackedInt32Array, change: int) -> void:
	grid.runs_valid = false
	for i in points:
		grid.covers[i] += change
		if grid.terrain[i] == 0:
			grid.solid[i] = mini(grid.covers[i], 1)
			@warning_ignore("integer_division")
			grid.astar.set_point_solid(Vector2i(i % _size.x, i / _size.x), grid.covers[i] > 0)


## Grid points closer than `reach` to a shape (box or circle, turned as it stands).
func _points_near(node: CollisionShape2D, reach: float) -> PackedInt32Array:
	var half := Vector2.ZERO
	if node.shape is RectangleShape2D:
		half = (node.shape as RectangleShape2D).size * 0.5
	elif node.shape is CircleShape2D:
		reach += (node.shape as CircleShape2D).radius
	var place := node.global_transform
	var far := Vector2.ONE * (half.length() + reach)
	var low := _cell(place.origin - far)
	var high := _cell(place.origin + far)
	var points := PackedInt32Array()
	var inside := place.affine_inverse()
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var local := (inside * _point(Vector2i(x, y))).abs() - half
			if local.max(Vector2.ZERO).length() < reach:
				points.append(y * _size.x + x)
	return points

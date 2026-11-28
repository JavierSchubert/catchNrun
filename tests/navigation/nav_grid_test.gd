extends Node2D
## Checks WP-19 grid pathfinding around structures (src/navigation/nav_grid.gd).
##   godot --headless --path . res://tests/navigation/nav_grid_test.tscn

const BUILDING_SCENE := preload("res://src/buildings/building.tscn")
const CELL := 48.0

var grid := BuildGrid.new(CELL, Vector2.ZERO, Rect2i(0, 0, 24, 16))
var nav: NavGrid
var _failures: PackedStringArray = PackedStringArray()


class FakeUnit:
	extends Node2D
	var movement: UnitMovement


func _ready() -> void:
	nav = NavGrid.register(grid)
	_test_open_grid()
	_test_single_wall()
	_test_l_shape()
	_test_closed_box()
	_test_target_in_solid()
	_test_start_in_solid()
	await _test_repath_after_change()
	_test_fallback_without_grid()
	if _failures.is_empty():
		print("PASS: nav grid")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _center(cell: Vector2i) -> Vector2:
	return grid.cell_to_world_center(cell)


func _place(anchor: Vector2i, footprint: Vector2i) -> Building:
	var building := BUILDING_SCENE.instantiate() as Building
	add_child(building)
	building.setup(grid, anchor, footprint)
	return building


func _clear_buildings() -> void:
	for node in get_tree().get_nodes_in_group("buildings"):
		node.free()


func _test_open_grid() -> void:
	var to := _center(Vector2i(20, 12))
	var path := NavigationPaths.to_point(_center(Vector2i(2, 2)), to)
	_equal(path.size(), 1, "open grid: the smoothed path is one straight segment")
	if path.size() == 1:
		_near(path[0], to, "open grid: the waypoint is the exact target")


func _test_single_wall() -> void:
	var wall := _place(Vector2i(10, 3), Vector2i(1, 10))
	_equal(nav.solid_cell_count(), 10, "wall: the footprint marks 10 solid cells")
	var from := _center(Vector2i(4, 8))
	var to := _center(Vector2i(16, 8))
	var path := NavigationPaths.to_point(from, to)
	_check_path(path, from, "wall")
	if path.size() < 2:
		_fail("wall: the path bends around the wall (got %d points)" % path.size())
	elif not path[path.size() - 1].is_equal_approx(to):
		_fail("wall: the last waypoint is the exact walkable target")
	var detour := false
	for p in path:
		if p.y < 3.0 * CELL or p.y > 13.0 * CELL:
			detour = true
	if not detour:
		_fail("wall: a waypoint passes above or below the wall")
	_check_no_collinear(path, from, "wall")
	wall.free()


func _test_l_shape() -> void:
	var vertical := _place(Vector2i(10, 3), Vector2i(1, 8))
	var horizontal := _place(Vector2i(4, 10), Vector2i(6, 1))
	var from := _center(Vector2i(7, 7))
	var to := _center(Vector2i(14, 13))
	var path := NavigationPaths.to_point(from, to)
	_check_path(path, from, "L")
	if path.is_empty() or not path[path.size() - 1].is_equal_approx(to):
		_fail("L: the last waypoint is the exact target")
	if _path_length(from, path) <= from.distance_to(to) + 1.0:
		_fail("L: the path is longer than the blocked straight line")
	vertical.free()
	horizontal.free()


func _test_closed_box() -> void:
	_place(Vector2i(14, 4), Vector2i(5, 1))
	_place(Vector2i(14, 8), Vector2i(5, 1))
	_place(Vector2i(14, 5), Vector2i(1, 3))
	_place(Vector2i(18, 5), Vector2i(1, 3))
	var from := _center(Vector2i(4, 6))
	var to := _center(Vector2i(16, 6))
	var path := NavigationPaths.to_point(from, to)
	_check_path(path, from, "box")
	if path.is_empty():
		_fail("box: an unreachable target still gives a path to the closest point")
	else:
		var last := path[path.size() - 1]
		var box := Rect2(Vector2(14, 4) * CELL, Vector2(5, 5) * CELL)
		if box.has_point(last):
			_fail("box: the last waypoint is outside the closed box (got %s)" % last)
		if last.distance_to(to) > 3.5 * CELL:
			_fail("box: the last waypoint is next to the box (%.0f px away)" % last.distance_to(to))
		if not nav.last_path_partial:
			_fail("box: an unreachable target is reported as a partial path")
		## Standing at the closest reachable point, a chasing Hunter re-orders every frame:
		## the repeat must come from the partial cache with the same one-point answer.
		var first := NavigationPaths.to_point(last, to)
		var builds := nav.rebuild_count
		var again := NavigationPaths.to_point(last, to)
		if not nav.last_path_partial:
			_fail("box: the repeated chase order is still partial")
		if first.size() != 1 or again.size() != 1 or not again[0].is_equal_approx(first[0]):
			_fail("box: the cached re-order gives the same one-point path (%s vs %s)" % [first, again])
		_equal(nav.rebuild_count, builds, "box: a cached re-order does not rebuild the grid")
	_clear_buildings()


func _test_target_in_solid() -> void:
	_place(Vector2i(10, 3), Vector2i(1, 10))
	var from := _center(Vector2i(4, 8))
	var to := _center(Vector2i(10, 8))
	var path := NavigationPaths.to_point(from, to)
	_check_path(path, from, "solid target")
	if path.is_empty():
		_fail("solid target: a click on a wall still gives a path")
	else:
		var last := path[path.size() - 1]
		if nav.is_cell_solid(grid.world_to_cell(last)):
			_fail("solid target: the last waypoint is in a walkable cell")
		if last.distance_to(to) > 1.5 * CELL:
			_fail("solid target: the waypoint snaps to the nearest walkable cell (%s)" % last)
	_clear_buildings()


func _test_start_in_solid() -> void:
	_place(Vector2i(10, 3), Vector2i(2, 2))
	var from := _center(Vector2i(10, 3))
	var to := _center(Vector2i(4, 3))
	var path := NavigationPaths.to_point(from, to)
	if path.is_empty() or not path[path.size() - 1].is_equal_approx(to):
		_fail("solid start: a unit inside a structure footprint still reaches the target")
	elif nav.is_cell_solid(grid.world_to_cell(path[0])):
		_fail("solid start: the first waypoint leaves the solid cell")
	_clear_buildings()


func _test_repath_after_change() -> void:
	var wall := _place(Vector2i(10, 3), Vector2i(1, 10))
	var unit := FakeUnit.new()
	unit.movement = UnitMovement.new()
	unit.add_child(unit.movement)
	add_child(unit)
	unit.add_to_group("units")
	unit.global_position = _center(Vector2i(4, 8))
	var to := _center(Vector2i(16, 8))
	unit.movement.order_move(unit.global_position, to)
	if unit.movement.path_points().size() < 2:
		_fail("repath: the first order bends around the wall")
	_near(unit.movement.destination(), to, "repath: the order keeps its final destination")

	var rebuilds := nav.rebuild_count
	wall.queue_free()
	await _frames(3)
	if nav.rebuild_count <= rebuilds:
		_fail("repath: destroying the wall rebuilds the grid")
	var after_destroy := unit.movement.path_points()
	_equal(after_destroy.size(), 1, "repath: with the wall gone the order goes straight")
	if after_destroy.size() == 1:
		_near(after_destroy[0], to, "repath: the straight path ends at the destination")
	if not unit.movement.has_order():
		_fail("repath: the unit keeps its order")

	_place(Vector2i(10, 3), Vector2i(1, 10))
	await _frames(3)
	var after_build := unit.movement.path_points()
	if after_build.size() < 2:
		_fail("repath: a new wall in the way re-routes the active order")
	_check_path(after_build, unit.global_position, "repath")

	var idle := FakeUnit.new()
	idle.movement = UnitMovement.new()
	idle.add_child(idle.movement)
	add_child(idle)
	idle.add_to_group("units")
	_clear_buildings()
	await _frames(3)
	if idle.movement.has_order():
		_fail("repath: a unit without an order gets no new order")
	unit.queue_free()
	idle.queue_free()
	await _frames(1)


func _test_fallback_without_grid() -> void:
	NavGrid.unregister(grid)
	if NavGrid.active() != null:
		_fail("fallback: unregister clears the active grid")
	_place(Vector2i(10, 3), Vector2i(1, 10))
	var to := _center(Vector2i(16, 8))
	var path := NavigationPaths.to_point(_center(Vector2i(4, 8)), to)
	_equal(path.size(), 1, "fallback: no registered grid gives the straight line")
	_clear_buildings()


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


## Every segment stays out of solid cells (point samples every 4 px) and every waypoint is walkable.
func _check_path(path: PackedVector2Array, from: Vector2, label: String) -> void:
	var prev := from
	var start_cell := grid.world_to_cell(from)
	for p in path:
		var length := prev.distance_to(p)
		var samples := maxi(int(ceil(length / 4.0)), 1)
		for k in samples + 1:
			var q := prev.lerp(p, float(k) / float(samples))
			var cell := grid.world_to_cell(q)
			if cell == start_cell and nav.is_cell_solid(start_cell):
				continue
			if nav.is_cell_solid(cell):
				_fail("%s: segment %s -> %s crosses solid cell %s" % [label, prev, p, cell])
				return
		prev = p


func _check_no_collinear(path: PackedVector2Array, from: Vector2, label: String) -> void:
	var points: Array[Vector2] = [from]
	for p in path:
		points.append(p)
	for i in range(1, points.size() - 1):
		var a := (points[i] - points[i - 1]).normalized()
		var b := (points[i + 1] - points[i]).normalized()
		if a.is_equal_approx(b):
			_fail("%s: waypoint %d is collinear and should be removed" % [label, i])


func _path_length(from: Vector2, path: PackedVector2Array) -> float:
	var total := 0.0
	var prev := from
	for p in path:
		total += prev.distance_to(p)
		prev = p
	return total


func _equal(actual: int, expected: int, message: String) -> void:
	if actual != expected:
		_fail("%s (got %d, expected %d)" % [message, actual, expected])


func _near(actual: Vector2, expected: Vector2, message: String) -> void:
	if not actual.is_equal_approx(expected):
		_fail("%s (got %s, expected %s)" % [message, actual, expected])


func _fail(message: String) -> void:
	_failures.append(message)

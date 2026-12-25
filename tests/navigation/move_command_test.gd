extends Node
## Checks right-click movement orders from docs/controls.README.md: straight lines, following a
## path, and real units finding their way around cliffs and Walls (NavigationMap).
##   godot --headless --path . res://tests/navigation/move_command_test.tscn

var _failures: PackedStringArray = PackedStringArray()


func _ready() -> void:
	_test_straight_path()
	_test_follow_and_stop()
	_test_replace_order()
	await _test_detours()
	if _failures.is_empty():
		print("PASS: move command")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _test_straight_path() -> void:
	var path := NavigationPaths.to_point(Vector2.ZERO, Vector2(300, 0))
	_equal(path.size(), 1, "a click builds one waypoint when nothing blocks the ground")
	_near(path[0], Vector2(300, 0), "the waypoint is the clicked world position")
	var same := NavigationPaths.to_point(Vector2(4, 4), Vector2(4, 4))
	_equal(same.size(), 0, "clicking the current position clears the path")


func _test_follow_and_stop() -> void:
	var follow := PathFollow.new()
	follow.set_path(PackedVector2Array([Vector2(100, 0), Vector2(100, 80)]))
	var first := follow.direction(Vector2.ZERO)
	_near(first, Vector2.RIGHT, "the unit walks toward the first path point")
	_near_length(first.length(), 1.0, "the movement direction is normalized")
	var diagonal := PathFollow.new()
	diagonal.set_path(PackedVector2Array([Vector2(80, 80)]))
	_near_length(diagonal.direction(Vector2.ZERO).length(), 1.0, "a diagonal step stays at length 1")
	var toward_second := follow.direction(Vector2(100, 0))
	_near(toward_second, Vector2.DOWN, "passing a point advances to the next one")
	var stopped := follow.direction(Vector2(100, 80))
	_near(stopped, Vector2.ZERO, "the unit stops when it reaches the destination")
	if not follow.finished():
		_fail("the path is finished at the destination")


func _test_replace_order() -> void:
	var follow := PathFollow.new()
	follow.set_path(PackedVector2Array([Vector2(200, 0)]))
	follow.set_path(NavigationPaths.to_point(Vector2.ZERO, Vector2(0, 150)))
	_near(follow.direction(Vector2.ZERO), Vector2.DOWN, "a new move order replaces the current path")


## Real units on the real map.
func _test_detours() -> void:
	GameManager.prepare_sandbox()
	GameManager.phase = GameManager.Phase.HUNTER_ACTIVE
	var game := (load("res://game/match/match.tscn") as PackedScene).instantiate()
	add_child(game)
	for i in 10:
		await get_tree().physics_frame
	var runner: Unit
	var hunter: Unit
	for unit: Unit in get_tree().get_nodes_in_group("units"):
		if unit.role() == RoleConfig.Role.RUNNER:
			runner = unit
		else:
			hunter = unit
	var map := VolcanoMap.find_in(get_tree())
	var construction := game.get_node("ConstructionManager") as ConstructionManager
	runner.health.current = 100000.0

	## Up a plateau: the straight line ends at the cliff.
	var top := map.plateau_point(1)
	runner.call("_server_direct_move", top)
	await _until(func() -> bool: return not runner.movement.has_order(), 25.0)
	_true(runner.global_position.distance_to(top) <= PathFollow.ARRIVE_DISTANCE, "a Runner finds the ramp (%.0f px away)" % runner.global_position.distance_to(top))

	## A row of Walls appears in front of a walking Runner.
	var field := map.shop_position() + Vector2(-260, 230)
	runner.global_position = field
	var goal := field + Vector2(520, 0)
	runner.call("_server_direct_move", goal)
	_equal(runner.movement._follow.points.size(), 1, "a free line stays straight")
	await _until(func() -> bool: return runner.global_position.x > field.x + 40.0, 3.0)
	var walls: Array[Building] = []
	var middle := construction.grid.world_to_cell(field + Vector2(260, 0))
	for y in range(-2, 3):
		var wall := (load("res://src/buildings/wall.tscn") as PackedScene).instantiate() as Building
		wall.grid = construction.grid
		wall.anchor_cell = middle + Vector2i(0, y)
		game.get_node("BuildingsRoot").add_child(wall)
		walls.append(wall)
	await _until(func() -> bool: return not runner.movement.has_order(), 12.0)
	_true(runner.global_position.distance_to(goal) <= PathFollow.ARRIVE_DISTANCE, "a Runner walks around Walls that went up in his way (%.0f px away)" % runner.global_position.distance_to(goal))

	## Clicking into an obstacle or a closed box: as near as possible, then stop.
	runner.call("_server_direct_move", walls[2].global_position)
	await _until(func() -> bool: return not runner.movement.has_order(), 8.0)
	_true(not runner.movement.has_order() and runner.global_position.distance_to(walls[2].global_position) < 90.0, "a click on a Wall ends next to it")

	## The Hunter follows a Runner who runs off, around the Walls.
	hunter.global_position = walls[2].global_position + Vector2(-110, 0)
	runner.global_position = walls[2].global_position + Vector2(110, 0)
	hunter.call("_request_attack", runner)
	await _until(func() -> bool: return hunter.global_position.distance_to(runner.global_position) < 90.0, 8.0)
	_true(hunter.attack.in_attack_range(hunter.global_position, runner), "the Hunter gets around the Walls to his target")
	runner.call("_server_direct_move", field + Vector2(420, 300))
	var missed := runner.health.current
	await _until(func() -> bool: return not runner.movement.has_order(), 8.0)
	await _until(func() -> bool: return hunter.attack.in_attack_range(hunter.global_position, runner), 3.0)
	_true(runner.health.current < missed, "and stays on him")
	game.free()


## Waits in game time.
func _until(condition: Callable, seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		if condition.call():
			return
		await get_tree().physics_frame


func _true(condition: bool, message: String) -> void:
	if not condition:
		_fail(message)


func _equal(actual: int, expected: int, message: String) -> void:
	if actual != expected:
		_fail("%s (got %d, expected %d)" % [message, actual, expected])


func _near(actual: Vector2, expected: Vector2, message: String) -> void:
	if not actual.is_equal_approx(expected):
		_fail("%s (got %s, expected %s)" % [message, actual, expected])


func _near_length(actual: float, expected: float, message: String) -> void:
	if not is_equal_approx(actual, expected):
		_fail("%s (got %s, expected %s)" % [message, actual, expected])


func _fail(message: String) -> void:
	_failures.append(message)
	print("failed: %s" % message)

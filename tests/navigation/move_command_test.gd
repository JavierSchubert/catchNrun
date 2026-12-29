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
	var map := ArenaMap.find_in(get_tree())
	var construction := game.get_node("ConstructionManager") as ConstructionManager
	runner.health.current = 100000.0

	await _test_cliffs(map, runner, hunter)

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


## A Runner jumps up and down cliffs, the Hunter has to take the ramp (controls.README.md §4.1).
func _test_cliffs(map: ArenaMap, runner: Unit, hunter: Unit) -> void:
	var top := map.plateau_point(1)
	var foot := _behind_the_plateau(map, top)
	_true(foot != Vector2.INF, "there is open ground behind the plateau")
	var hops := [0]
	runner.jumped.connect(func(_from: Vector2, _to: Vector2, _seconds: float) -> void: hops[0] += 1)
	for way: Array in [[foot, top, "up"], [top, foot, "down"]]:
		hops[0] = 0
		runner.global_position = way[0]
		runner.movement.clear_order()
		runner.movement.jump_cooldown_left = 0.0
		await get_tree().physics_frame
		runner.call("_server_direct_move", way[1])
		var seconds := (way[0] as Vector2).distance_to(way[1]) / runner.movement.speed * 1.6 + 1.0
		await _until(func() -> bool: return not runner.movement.has_order(), seconds)
		_true(runner.global_position.distance_to(way[1]) <= PathFollow.ARRIVE_DISTANCE,
			"a Runner jumps %s the cliff (%.0f px away)" % [way[2], runner.global_position.distance_to(way[1])])
		_true(hops[0] >= 1, "and really jumps on the way %s" % way[2])

	## From the middle of the map onto every plateau: no landing point the way chose is refused.
	var middle: Vector2 = map.runner_spawn_positions(1)[0]
	for plateau in range(1, map.ramp_count() + 1):
		var goal := map.plateau_point(plateau)
		runner.global_position = middle
		runner.movement.clear_order()
		runner.movement.jump_cooldown_left = 0.0
		await get_tree().physics_frame
		runner.call("_server_direct_move", goal)
		await _until(func() -> bool: return not runner.movement.has_order(), 30.0)
		_true(runner.global_position.distance_to(goal) <= PathFollow.ARRIVE_DISTANCE,
			"a Runner gets from the middle onto plateau %d (%.0f px away)" % [plateau, runner.global_position.distance_to(goal)])

	## An order in the air does not leave him hanging on the cliff.
	runner.global_position = foot
	runner.movement.clear_order()
	await get_tree().physics_frame
	hops[0] = 0
	runner.movement.jump_cooldown_left = 0.0
	runner.call("_server_direct_move", top)
	await _until(func() -> bool: return runner.movement.is_jumping(), 5.0)
	_true(runner.movement.is_jumping() and not runner.can_dodge(), "no roll in the air")
	runner.call("_server_direct_move", foot)
	await _until(func() -> bool: return not runner.movement.has_order(), 20.0)
	_true(runner.global_position.distance_to(foot) <= PathFollow.ARRIVE_DISTANCE, "an order in the air counts from the landing point")

	## On cooldown: a long one sends him over the ramp, a short one lets him wait at the cliff.
	for wait: Array in [[60.0, false], [3.0, true]]:
		runner.global_position = foot
		runner.movement.clear_order()
		await get_tree().physics_frame
		hops[0] = 0
		runner.movement.jump_cooldown_left = wait[0]
		var frames := [0]
		runner.call("_server_direct_move", top)
		await _until(func() -> bool:
			frames[0] += 1 if hops[0] == 0 else 0
			return not runner.movement.has_order(), 30.0)
		_true(runner.global_position.distance_to(top) <= PathFollow.ARRIVE_DISTANCE, "he gets up with %s s of cooldown left" % wait[0])
		_true((hops[0] > 0) == wait[1], "jump with %s s of cooldown left: %s" % wait)
		_true(hops[0] == 0 or frames[0] >= int(wait[0] * Engine.physics_ticks_per_second) - 1,
			"no jump before the cooldown is over (after %d frames)" % frames[0])
		if hops[0] > 0:
			print("[jump] took off after %d frames" % frames[0])

	## The Hunter: no jump, the way leads over the ramp.
	hunter.global_position = foot
	hunter.movement.clear_order()
	await get_tree().physics_frame
	hunter.call("_server_direct_move", top)
	var crossed_ramp := [false]
	await _until(func() -> bool:
		crossed_ramp[0] = crossed_ramp[0] or map.ramp_at(hunter.global_position) == 1
		return not hunter.movement.has_order(), 30.0)
	_true(hunter.global_position.distance_to(top) <= PathFollow.ARRIVE_DISTANCE, "the Hunter gets up too")
	_true(crossed_ramp[0], "but only over the ramp")


## Open ground on the side of plateau 1 that faces away from its ramp.
func _behind_the_plateau(map: ArenaMap, top: Vector2) -> Vector2:
	var ramp := map.ramp_polygons()[0]
	var ramp_middle := Vector2.ZERO
	for corner in ramp:
		ramp_middle += corner / ramp.size()
	var nav := NavigationMap.for_body(map)
	var best := Vector2.INF
	var farthest := 0.0
	for turn in 24:
		var direction := Vector2.from_angle(TAU * turn / 24.0)
		for distance in range(200, 900, 20):
			var at := top + direction * distance
			if map.plateau_at(at) == 0 and map.ramp_at(at) == 0 and PlateauMap.world_bounds().grow(-80.0).has_point(at) \
					and nav.can_stand(at, 60.0):
				if at.distance_to(ramp_middle) > farthest:
					farthest = at.distance_to(ramp_middle)
					best = at
				break
	return best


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

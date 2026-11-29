extends Node
## Headless checks for the Runner build range (RoleConfig.build_range, ConstructionManager):
## the ghost and the host both refuse a structure whose nearest edge is out of reach.
##   godot --headless --path . res://tests/construction/build_range_test.tscn

const RUNNER_SCENE := preload("res://src/units/runner/runner.tscn")
const RUNNER_CONFIG: RoleConfig = preload("res://balance/units/runner.tres")
const HUNTER_CONFIG: RoleConfig = preload("res://balance/units/hunter.tres")
const PEER := 1 ## prepare_game_test() makes peer 1 the local Runner.

var _failures: PackedStringArray = PackedStringArray()


func _ready() -> void:
	GameManager.prepare_game_test()
	var manager := get_tree().get_first_node_in_group("construction_manager") as ConstructionManager
	if manager == null:
		_failures.append("the test scene provides a ConstructionManager")
	else:
		_test_config()
		_test_distance_to_footprint(manager)
		_test_no_unit_means_no_limit(manager)
		await _test_preview_and_host(manager)
	if _failures.is_empty():
		print("PASS: build range")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _test_config() -> void:
	_check(RUNNER_CONFIG.build_range > 0.0, "the Runner has a build range in balance/units/runner.tres")
	_near(RUNNER_CONFIG.build_range, 300.0, "the Runner build range is 300 px")
	_near(HUNTER_CONFIG.build_range, 0.0, "the Hunter has no build range (it cannot build)")


func _test_distance_to_footprint(manager: ConstructionManager) -> void:
	var anchor := Vector2i(10, 10)
	var rect := manager.grid.footprint_world_rect(anchor, Vector2i(2, 2))
	_near(manager.distance_to_footprint(rect.get_center(), anchor, Vector2i(2, 2)), 0.0,
		"a point inside the footprint is 0 px away")
	_near(manager.distance_to_footprint(rect.position - Vector2(30.0, 0.0), anchor, Vector2i(2, 2)), 30.0,
		"the distance is measured to the nearest edge, not the centre")
	_near(manager.distance_to_footprint(rect.end + Vector2(30.0, 40.0), anchor, Vector2i(2, 2)), 50.0,
		"past a corner the distance is to that corner")


func _test_no_unit_means_no_limit(manager: ConstructionManager) -> void:
	_check(manager.builder_unit(PEER) == null, "no Runner unit exists yet")
	_near(manager.build_range_of(PEER), 0.0, "without a unit there is no build range")
	_check(manager.in_build_range(PEER, Vector2i(5, 5), Vector2i(1, 1)),
		"without a unit nothing is out of range (headless sandboxes keep working)")


func _test_preview_and_host(manager: ConstructionManager) -> void:
	var runner := RUNNER_SCENE.instantiate() as Unit
	runner.name = str(PEER) ## Unit reads its peer id from the node name.
	add_child(runner)
	runner.set_physics_process(false)
	var center := PlateauMap.spawn_center() + Vector2(-900.0, 600.0) ## clear of the Item Shop
	runner.global_position = center
	runner.sync_position = center
	await get_tree().physics_frame

	_check(manager.builder_unit(PEER) == runner, "the Runner unit is found as the builder")
	var reach := manager.build_range_of(PEER)
	_near(reach, RUNNER_CONFIG.build_range, "build range comes from the Runner's RoleConfig")

	var footprint := ConstructionManager.WALL_DEF.footprint
	var near_anchor := manager.grid.snap_anchor_cell(center + Vector2(reach * 0.5, 0.0), footprint)
	var far_anchor := manager.grid.snap_anchor_cell(center + Vector2(reach * 2.0, 0.0), footprint)
	_check(manager.in_build_range(PEER, near_anchor, footprint), "a Wall half the range away is in range")
	_check(not manager.in_build_range(PEER, far_anchor, footprint), "a Wall twice the range away is out of range")
	_check(manager.can_place_preview("wall", near_anchor), "the ghost accepts an in-range cell")
	_check(not manager.can_place_preview("wall", far_anchor), "the ghost refuses an out-of-range cell")

	## Edge, not centre: a cell whose edge is just inside the ring is allowed.
	var edge_anchor := manager.grid.snap_anchor_cell(center + Vector2(reach + 10.0, 0.0), footprint)
	var edge_gap := manager.distance_to_footprint(center, edge_anchor, footprint)
	_check(
		manager.in_build_range(PEER, edge_anchor, footprint) == (edge_gap <= reach),
		"in_build_range agrees with the nearest-edge distance (%.1f px)" % edge_gap
	)

	## Host authority: an out-of-range request spends nothing and builds nothing.
	var buildings_root := get_node("%BuildingsRoot")
	var crystals_before := GameManager.crystals_for(PEER)
	var count_before := buildings_root.get_child_count()
	manager._server_build(PEER, "wall", far_anchor)
	_near(GameManager.crystals_for(PEER), crystals_before, "an out-of-range build spends no Crystals")
	_check(buildings_root.get_child_count() == count_before, "an out-of-range build spawns nothing")

	manager._server_build(PEER, "wall", near_anchor)
	_check(buildings_root.get_child_count() == count_before + 1, "an in-range build spawns the Wall")
	_near(
		GameManager.crystals_for(PEER),
		crystals_before - ConstructionManager.WALL_DEF.cost_for_level(1),
		"an in-range build pays the Wall cost"
	)

	## Walking closer brings the far cell into range.
	runner.global_position = center + Vector2(reach * 1.5, 0.0)
	_check(manager.in_build_range(PEER, far_anchor, footprint), "moving closer brings a cell into range")
	runner.queue_free()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _near(actual: float, expected: float, message: String) -> void:
	if absf(actual - expected) > 0.01:
		_failures.append("%s (got %s expected %s)" % [message, actual, expected])

extends Node
## Headless checks for walk-to-build (BuildOrder, Unit.server_build_tick,
## ConstructionManager.place_now): a placement click queues an order, the Runner walks next
## to the site, and the structure is placed and paid for only when it gets there.
##   godot --headless --path . res://tests/construction/build_order_test.tscn

const RUNNER_SCENE := preload("res://src/units/runner/runner.tscn")
const PEER := 1 ## prepare_game_test() makes peer 1 the local Runner (and the host).
const TICK := 1.0 / 60.0

var _failures: PackedStringArray = PackedStringArray()
var _manager: ConstructionManager
var _buildings_root: Node


func _ready() -> void:
	GameManager.prepare_game_test()
	GameManager.grant_crystals(PEER, 10000.0)
	_manager = get_tree().get_first_node_in_group("construction_manager") as ConstructionManager
	_buildings_root = get_node("%BuildingsRoot")
	if _manager == null:
		_failures.append("the test scene provides a ConstructionManager")
	else:
		_test_geometry()
		_test_no_unit_builds_at_once()
		await _test_walk_then_build()
		await _test_queue_and_replace()
		await _test_other_orders_cancel()
		await _test_build_then_waypoint()
		await _test_waypoints_then_build()
		await _test_mixed_chain_order()
		await _test_blocked_site_gives_up()
		await _test_real_walk()
	if _failures.is_empty():
		print("PASS: build order")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _test_geometry() -> void:
	var rect := Rect2(Vector2(0.0, 0.0), Vector2(96.0, 96.0))
	var r := 16.0
	_near(BuildOrder.gap_to_rect(Vector2(-40.0, 48.0), r, rect), 24.0, "gap is measured from the body edge to the rect")
	_check(BuildOrder.gap_to_rect(Vector2(48.0, 48.0), r, rect) < 0.0, "standing inside the footprint is a negative gap")
	_check(BuildOrder.in_reach(Vector2(-40.0, 48.0), r, rect), "a body 24 px from the edge is in reach")
	_check(not BuildOrder.in_reach(Vector2(-200.0, 48.0), r, rect), "a body far away is not in reach")
	_check(not BuildOrder.in_reach(Vector2(10.0, 48.0), r, rect), "a body overlapping the footprint is not in reach")
	for from in [Vector2(-500.0, 48.0), Vector2(48.0, 600.0), Vector2(300.0, -300.0), Vector2(20.0, 50.0)]:
		var stand := BuildOrder.approach_point(from, r, rect)
		_check(
			BuildOrder.in_reach(stand, r, rect),
			"the approach point from %s is outside the footprint and in reach" % from
		)
		## PathFollow stops up to 12 px (+ a frame) short or past: still a valid stand.
		var short := stand + (stand - rect.get_center()).normalized() * 12.0
		_check(BuildOrder.in_reach(short, r, rect), "stopping 12 px short of the approach point is still in reach")


func _test_no_unit_builds_at_once() -> void:
	var count := _buildings_root.get_child_count()
	var anchor := _manager.grid.snap_anchor_cell(_site(Vector2(0.0, -500.0)), Vector2i.ONE)
	_manager.request_build("wall", anchor)
	_check(_buildings_root.get_child_count() == count + 1, "without a builder unit (sandbox) the Wall is placed at once")


func _test_walk_then_build() -> void:
	var runner := await _spawn_runner(_site(Vector2.ZERO))
	var anchor := _anchor_for("wall", runner.global_position + Vector2(400.0, 0.0))
	var crystals := GameManager.crystals_for(PEER)
	var count := _buildings_root.get_child_count()

	_manager.request_build("wall", anchor)
	_check(runner.is_building_order_active(), "a placement click queues a build order on the Runner")
	_check(_buildings_root.get_child_count() == count, "nothing is built at click time")
	_near(GameManager.crystals_for(PEER), crystals, "nothing is paid at click time")
	_check(runner.build_orders_view.size() == 1, "the owner gets the queue for its markers")
	_check(runner._chain_visual != null and runner._chain_visual.site_count() == 1,
		"the owner's chain line draws the pending site")
	_check(runner._chain_visual != null and not runner._chain_visual.show_path,
		"a plain placement shows the site but no dotted path to it")

	runner.server_build_tick(TICK)
	_check(runner.movement.has_order(), "an out-of-reach order makes the Runner walk")
	_check(_buildings_root.get_child_count() == count, "walking does not build yet")

	_arrive(runner, "wall", anchor)
	runner.server_build_tick(TICK)
	_check(_buildings_root.get_child_count() == count + 1, "the Wall is placed once the Runner stands next to it")
	_near(GameManager.crystals_for(PEER), crystals - ConstructionManager.WALL_DEF.cost_for_level(1),
		"the Wall is paid for when it is placed")
	_check(not runner.is_building_order_active(), "a placed order is removed from the queue")
	_check(runner.build_orders_view.is_empty(), "the owner's markers clear once built")
	_check(not runner.movement.has_order(), "the Runner stops at the site")
	runner.free()


func _test_queue_and_replace() -> void:
	var runner := await _spawn_runner(_site(Vector2(0.0, 300.0)))
	var a := _anchor_for("wall", runner.global_position + Vector2(-400.0, 0.0))
	var b := _anchor_for("wall", runner.global_position + Vector2(-400.0, 200.0))
	var c := _anchor_for("wall", runner.global_position + Vector2(-600.0, 0.0))
	_manager.request_build("wall", a)
	_manager.request_build("wall", b, true)
	_check(runner.build_orders_view.size() == 2, "Shift/Ctrl queues a second site")
	_manager.request_build("wall", c)
	_check(runner.build_orders_view.size() == 1, "a plain click replaces the queue")
	_check(runner.build_orders_view[0].anchor == c, "the replacing click is the active order")

	_manager.request_build("wall", a, true)
	var count := _buildings_root.get_child_count()
	_arrive(runner, "wall", c)
	runner.server_build_tick(TICK)
	_check(_buildings_root.get_child_count() == count + 1, "the first queued site is built")
	_check(runner.build_orders_view.size() == 1 and runner.build_orders_view[0].anchor == a,
		"after building, the next queued site becomes active")
	runner.free()
	await get_tree().physics_frame


func _test_other_orders_cancel() -> void:
	var runner := await _spawn_runner(_site(Vector2(-300.0, -300.0)))
	_manager.request_build("wall", _anchor_for("wall", runner.global_position + Vector2(0.0, -300.0)))
	_check(runner.is_building_order_active(), "order queued before the move")
	runner._request_move(runner.global_position + Vector2(100.0, 0.0))
	_check(not runner.is_building_order_active(), "a move order cancels the build order")
	_check(runner.build_orders_view.is_empty(), "the cancelled site's marker is cleared")

	## One Crystal Mine per Runner also counts a mine that is only queued.
	if not _manager.owns_crystal_mine(PEER):
		var m1 := _anchor_for("crystal_mine", runner.global_position + Vector2(-400.0, 0.0))
		var m2 := _anchor_for("crystal_mine", runner.global_position + Vector2(-400.0, 300.0))
		_manager.request_build("crystal_mine", m1)
		_manager.request_build("crystal_mine", m2, true)
		_check(runner.build_orders_view.size() == 1, "a second Crystal Mine cannot be queued")
		_check(not _manager.can_place_preview("crystal_mine", m2), "the ghost refuses a second (queued) mine")
	runner.free()
	await get_tree().physics_frame


func _test_blocked_site_gives_up() -> void:
	var runner := await _spawn_runner(_site(Vector2(400.0, -400.0)))
	var anchor := _anchor_for("wall", runner.global_position + Vector2(300.0, 0.0))
	_manager.request_build("wall", anchor)
	## Someone steps onto the site after the click.
	var squatter := await _spawn_runner(_manager.footprint_rect("wall", anchor).get_center(), 77)
	var count := _buildings_root.get_child_count()
	_arrive(runner, "wall", anchor)
	runner.server_build_tick(1.0)
	_check(runner.is_building_order_active(), "a blocked site is retried, not dropped at once")
	runner.server_build_tick(BuildOrder.BLOCKED_WAIT)
	_check(not runner.is_building_order_active(), "a site that stays blocked is given up")
	_check(_buildings_root.get_child_count() == count, "nothing is built on a blocked site")
	squatter.free()
	runner.free()
	await get_tree().physics_frame


## Build, then Shift+RMB waypoint: the waypoint waits behind the site instead of cancelling it.
func _test_build_then_waypoint() -> void:
	var runner := await _spawn_runner(_site(Vector2(600.0, 300.0)))
	var anchor := _anchor_for("wall", runner.global_position + Vector2(0.0, 300.0))
	var waypoint := runner.global_position + Vector2(300.0, 0.0)
	_manager.request_build("wall", anchor)
	runner._request_chain_append(waypoint)
	_check(runner.queued_command_count() == 2, "a Shift waypoint after a build is queued, not a cancel")
	_check(runner._chain_visual.show_path, "a Shift command turns the dotted path on for the whole queue")
	_check(runner.is_building_order_active(), "the build site survives the Shift waypoint")
	var count := _buildings_root.get_child_count()
	_arrive(runner, "wall", anchor)
	runner.server_build_tick(TICK)
	_check(_buildings_root.get_child_count() == count + 1, "the site is built first")
	_check(runner.queued_command_count() == 1 and not runner.is_building_order_active(),
		"then only the waypoint is left")
	_check(runner.movement.has_order(), "and the Runner walks on to it")
	_place(runner, waypoint)
	runner.server_build_tick(TICK)
	_check(runner.queued_command_count() == 0, "reaching the waypoint finishes the chain")
	runner.free()
	await get_tree().physics_frame


## Shift+RMB waypoints, then Shift+place: the waypoints are walked first, then it builds.
func _test_waypoints_then_build() -> void:
	var runner := await _spawn_runner(_site(Vector2(-600.0, 0.0)))
	var w1 := runner.global_position + Vector2(200.0, 0.0)
	var w2 := runner.global_position + Vector2(200.0, 200.0)
	var anchor := _anchor_for("wall", runner.global_position + Vector2(500.0, 200.0))
	runner._request_chain_append(w1)
	runner._request_chain_append(w2)
	_manager.request_build("wall", anchor, true)
	_check(runner.queued_command_count() == 3, "Shift+place appends after the waypoints")
	var count := _buildings_root.get_child_count()
	runner.server_build_tick(TICK)
	_check(_buildings_root.get_child_count() == count, "nothing is built while waypoints come first")
	_place(runner, w1)
	runner.server_build_tick(TICK)
	_place(runner, w2)
	runner.server_build_tick(TICK)
	_check(runner.queued_command_count() == 1 and runner.is_building_order_active(),
		"after both waypoints the build site is next")
	_arrive(runner, "wall", anchor)
	runner.server_build_tick(TICK)
	_check(_buildings_root.get_child_count() == count + 1, "the site is built after the waypoints")
	_check(runner.queued_command_count() == 0, "the mixed chain is done")
	runner.free()
	await get_tree().physics_frame


## Build A -> Shift waypoint -> Shift build B runs in click order; a plain command clears all.
func _test_mixed_chain_order() -> void:
	var runner := await _spawn_runner(_site(Vector2(0.0, -800.0)))
	var a := _anchor_for("wall", runner.global_position + Vector2(-300.0, 0.0))
	var waypoint := runner.global_position + Vector2(0.0, 300.0)
	var b := _anchor_for("wall", runner.global_position + Vector2(300.0, 300.0))
	_manager.request_build("wall", a)
	runner._request_chain_append(waypoint)
	_manager.request_build("wall", b, true)
	_check(runner.queued_command_count() == 3, "site, waypoint, site are all queued")
	var visual := runner._chain_visual
	_check(
		visual != null and visual.waypoint_rects.size() == 3 and visual._is_site(0)
			and not visual._is_site(1) and visual._is_site(2),
		"the chain line shows site -> waypoint -> site in click order"
	)
	_check(visual != null and visual.show_path, "a chain shows its dotted path")
	var count := _buildings_root.get_child_count()
	_arrive(runner, "wall", a)
	runner.server_build_tick(TICK)
	_place(runner, waypoint)
	runner.server_build_tick(TICK)
	_check(_buildings_root.get_child_count() == count + 1 and runner.queued_command_count() == 1,
		"A is built and the waypoint walked; B is next")
	_check(runner.build_orders_view.size() == 1 and runner.build_orders_view[0].anchor == b, "B is the last site")

	## A plain command replaces the whole mixed queue.
	runner._request_chain_append(waypoint + Vector2(100.0, 0.0))
	_check(runner.queued_command_count() == 2, "a further Shift waypoint queues behind B")
	runner._request_move(runner.global_position + Vector2(-50.0, 0.0))
	_check(runner.queued_command_count() == 0, "a plain move clears waypoints and build sites alike")
	_check(runner.build_orders_view.is_empty() and runner._chain_visual == null, "the chain line is cleared")
	## A Shift placement does not cancel a plain move that is under way.
	runner._request_move(runner.global_position + Vector2(-300.0, 0.0))
	_manager.request_build("wall", b, true)
	_check(runner.queued_command_count() == 2 and not runner._command_queue[0].type == "build",
		"Shift+placement queues behind a running plain move")
	## And a plain placement replaces a pending chain too.
	runner._request_chain_append(waypoint)
	_manager.request_build("wall", a)
	_check(runner.queued_command_count() == 1 and runner.is_building_order_active(),
		"a plain placement replaces queued waypoints")
	_check(not runner._chain_visual.show_path, "after a plain placement replaces a chain, the path is hidden again")
	_manager.request_build("wall", b, true)
	_check(runner._chain_visual.show_path, "Shift+placement is a chain command and shows the path")
	runner.free()
	await get_tree().physics_frame


## End to end with real physics: the Runner actually walks there and builds.
func _test_real_walk() -> void:
	var runner := await _spawn_runner(_site(Vector2(-700.0, 500.0)))
	runner.set_physics_process(true)
	var anchor := _anchor_for("tower", runner.global_position + Vector2(260.0, 0.0))
	var count := _buildings_root.get_child_count()
	_manager.request_build("tower", anchor)
	var waited := 0.0
	while _buildings_root.get_child_count() == count and waited < 6.0:
		await get_tree().physics_frame
		waited += TICK
	_check(_buildings_root.get_child_count() == count + 1, "the Runner walks to the Tower site and builds it (%.1f s)" % waited)
	var rect := _manager.footprint_rect("tower", anchor)
	_check(
		BuildOrder.gap_to_rect(runner.global_position, runner._body_radius(), rect) >= 0.0,
		"the Runner ends up outside the footprint it built"
	)
	runner.free()


## Free ground well away from the Item Shop at the map centre.
## Inside the 3840x2560 map (rescale 2026-12-02) with room for every offset the tests use.
func _site(offset: Vector2) -> Vector2:
	return PlateauMap.spawn_center() + Vector2(-700.0, 400.0) + offset


func _anchor_for(key: String, world: Vector2) -> Vector2i:
	return _manager.grid.snap_anchor_cell(world, ConstructionManager.def_for(key).footprint)


## Teleport the Runner to the order's approach point (what walking would do).
func _arrive(runner: Unit, key: String, anchor: Vector2i) -> void:
	var rect := _manager.footprint_rect(key, anchor)
	var stand := BuildOrder.approach_point(runner.global_position, runner._body_radius(), rect)
	runner.global_position = stand
	runner.sync_position = stand


func _place(runner: Unit, at: Vector2) -> void:
	runner.global_position = at
	runner.sync_position = at


func _spawn_runner(at: Vector2, peer := PEER) -> Unit:
	var runner := RUNNER_SCENE.instantiate() as Unit
	runner.name = str(peer) ## Unit reads its peer id from the node name.
	add_child(runner)
	runner.set_physics_process(false) ## Ticks are driven by the test.
	runner.global_position = at
	runner.sync_position = at
	await get_tree().physics_frame
	return runner


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _near(actual: float, expected: float, message: String) -> void:
	if absf(actual - expected) > 0.01:
		_failures.append("%s (got %s expected %s)" % [message, actual, expected])

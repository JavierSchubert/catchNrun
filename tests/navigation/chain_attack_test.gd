extends Node
## Chained commands never interrupt a running attack (docs/controls.README.md shift chain):
## Shift+RMB queues behind the current attack / attack-move; Shift+RMB on an enemy queues an
## attack; only a plain command (RMB, A+click) interrupts.
##   godot --headless --path . res://tests/navigation/chain_attack_test.tscn

const HUNTER_SCENE := preload("res://src/units/hunter/hunter.tscn")
const RUNNER_SCENE := preload("res://src/units/runner/runner.tscn")
const HUNTER_PEER := 1
const TICK := 1.0 / 60.0

var _failures: PackedStringArray = PackedStringArray()
var _world: Node2D


func _ready() -> void:
	GameManager.prepare_game_test()
	var hunter_entry: Dictionary = GameManager.players[HUNTER_PEER]
	hunter_entry["role"] = RoleConfig.Role.HUNTER
	GameManager.players[HUNTER_PEER] = hunter_entry
	for peer in [2, 3]:
		GameManager.players[peer] = {"name": "R%d" % peer, "role": RoleConfig.Role.RUNNER, "alive": true}
	GameManager._set_phase(GameManager.Phase.HUNTER_ACTIVE)
	_world = Node2D.new()
	add_child(_world)

	await _test_chain_waits_for_a_plain_move()
	await _test_waypoint_waits_for_the_attack()
	await _test_shift_rmb_on_enemy_queues_an_attack()
	await _test_plain_commands_interrupt()
	await _test_red_leg_attacks_on_the_way()
	await _test_green_leg_ignores_enemies()
	await _test_a_click_then_shift_a()
	if _failures.is_empty():
		print("PASS: chain attack")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


## RMB move, then Ctrl+RMB: the unit still walks to the first click, then to the second.
func _test_chain_waits_for_a_plain_move() -> void:
	var origin := _origin(Vector2(0.0, -600.0))
	var hunter := await _spawn(HUNTER_SCENE, HUNTER_PEER, origin, true)
	var first := origin + Vector2(250.0, 0.0)
	var second := origin + Vector2(250.0, 250.0)
	hunter._request_move(first)
	await _frames(5)
	hunter._request_chain_append(second)
	_check(hunter.queued_command_count() == 2, "the running move becomes the chain head, the new waypoint follows")
	_check(hunter._chain_visual != null and hunter._chain_visual.waypoints.size() == 2
		and hunter._chain_visual.show_path, "the chain line shows unit -> first click -> second click")
	var closest_to_first := INF
	var waited := 0.0
	while hunter.queued_command_count() > 0 and waited < 6.0:
		await get_tree().physics_frame
		waited += TICK
		closest_to_first = minf(closest_to_first, hunter.global_position.distance_to(first))
	_check(closest_to_first <= 20.0, "the first destination is still reached (closest %.0f px)" % closest_to_first)
	_check(hunter.global_position.distance_to(second) <= 20.0,
		"then the chained one (%.0f px away)" % hunter.global_position.distance_to(second))
	## A plain move after a chain replaces it (direct events cancel).
	hunter._request_chain_append(origin)
	hunter._request_move(first)
	_check(hunter.queued_command_count() == 0, "a plain right-click replaces the chain")
	hunter.free()
	await get_tree().physics_frame


## RMB attack, then Shift+RMB ground: the Hunter keeps attacking, kills, then walks on.
func _test_waypoint_waits_for_the_attack() -> void:
	var origin := _origin(Vector2.ZERO)
	var hunter := await _spawn(HUNTER_SCENE, HUNTER_PEER, origin, true)
	var runner := await _spawn(RUNNER_SCENE, 2, origin + Vector2(300.0, 0.0), false)
	var waypoint := origin + Vector2(0.0, -300.0)

	hunter._request_attack(runner)
	hunter._request_chain_append(waypoint)
	_check(hunter.attack.explicit_target == runner, "Shift+RMB does not clear the running attack")
	_check(hunter.queued_command_count() == 1, "the waypoint is queued behind the attack")
	await _frames(20)
	_check(hunter.attack.explicit_target == runner, "the attack keeps running while a chain waits")
	_check(hunter.global_position.x > origin.x + 20.0, "the Hunter keeps chasing its target, not the waypoint")
	_check(hunter.queued_command_count() == 1, "the waypoint still waits")

	runner.health.current = 1.0 ## one swing kills it
	runner.sync_health = 1.0
	var waited := await _until(func() -> bool: return not runner.is_alive(), 6.0)
	_check(not runner.is_alive(), "the Hunter finishes the attack (%.1f s)" % waited)
	waited = await _until(func() -> bool: return hunter.queued_command_count() == 0, 6.0)
	_check(hunter.queued_command_count() == 0, "after the kill the chain continues (%.1f s)" % waited)
	_check(hunter.global_position.distance_to(waypoint) <= 20.0,
		"and the Hunter walks to the queued waypoint (%.0f px away)" % hunter.global_position.distance_to(waypoint))
	hunter.free()
	runner.free()
	await get_tree().physics_frame


## Shift+RMB waypoint, then Shift+RMB on an enemy: walk there first, then attack it.
func _test_shift_rmb_on_enemy_queues_an_attack() -> void:
	var origin := _origin(Vector2(0.0, 600.0))
	var hunter := await _spawn(HUNTER_SCENE, HUNTER_PEER, origin, false)
	var runner := await _spawn(RUNNER_SCENE, 3, origin + Vector2(400.0, 200.0), false)
	var waypoint := origin + Vector2(200.0, 0.0)
	hunter._request_chain_append(waypoint)
	hunter._server_chain_attack(runner)
	_check(hunter.queued_command_count() == 2, "Shift+RMB on an enemy queues an attack entry")
	_check(hunter.attack.explicit_target == null, "the queued attack does not start before the waypoint")
	_check(hunter._chain_visual != null and hunter._chain_visual.waypoint_colors.size() == 2
		and hunter._chain_visual.waypoint_colors[1] == MoveChainVisual.ATTACK_COLOR,
		"the queued attack shows as a red ring on the chain")
	hunter.global_position = waypoint
	hunter.sync_position = waypoint
	hunter.server_build_tick(TICK) ## one queue step
	_check(hunter.attack.explicit_target == runner, "reaching the waypoint starts the queued attack")
	_check(hunter.queued_command_count() == 0, "the attack entry left the queue")
	_check(hunter.movement.has_order(), "the Hunter moves in on the queued target")
	hunter.free()
	runner.free()
	await get_tree().physics_frame


## Plain RMB / A+click interrupt the attack and drop the chain.
func _test_plain_commands_interrupt() -> void:
	var origin := _origin(Vector2(-800.0, 0.0))
	var hunter := await _spawn(HUNTER_SCENE, HUNTER_PEER, origin, false)
	var runner := await _spawn(RUNNER_SCENE, 2, origin + Vector2(300.0, 0.0), false)
	hunter._request_attack(runner)
	hunter._request_chain_append(origin + Vector2(0.0, 200.0))
	hunter._request_move(origin + Vector2(-100.0, 0.0))
	_check(hunter.attack.explicit_target == null, "a plain right-click interrupts the attack")
	_check(hunter.queued_command_count() == 0, "and drops the queued chain")
	hunter._request_attack(runner)
	hunter._request_chain_append(origin + Vector2(0.0, 200.0))
	hunter._request_attack_move(origin + Vector2(0.0, -200.0))
	_check(hunter.attack.explicit_target == null and hunter.attack.attack_move_active,
		"A+click replaces the attack with an attack-move")
	_check(hunter.queued_command_count() == 0, "A+click drops the queued chain")
	hunter._request_chain_append(origin + Vector2(200.0, 0.0))
	## The running A-click becomes the (red) chain head, the Shift waypoint follows it.
	_check(hunter.attack.attack_move_active and hunter.queued_command_count() == 2,
		"Shift+RMB queues behind a running attack-move instead of cancelling it")
	hunter.free()
	runner.free()
	await get_tree().physics_frame


## Shift+A waypoint: a real attack-move — the enemy near the path is killed, then it arrives.
func _test_red_leg_attacks_on_the_way() -> void:
	var origin := _origin(Vector2(-600.0, 700.0))
	var hunter := await _spawn(HUNTER_SCENE, HUNTER_PEER, origin, true)
	var runner := await _spawn(RUNNER_SCENE, 2, origin + Vector2(250.0, 90.0), false)
	runner.health.current = 1.0
	runner.sync_health = 1.0
	var waypoint := origin + Vector2(550.0, 0.0)
	hunter._request_chain_append(waypoint, true)
	var waited := await _until(func() -> bool: return hunter.queued_command_count() == 0, 8.0)
	_check(not runner.is_alive(), "a chained A-click attacks the enemy in range on the way")
	_check(hunter.global_position.distance_to(waypoint) <= 20.0,
		"and still arrives at the waypoint (%.0f px away, %.1f s)" % [hunter.global_position.distance_to(waypoint), waited])
	_check(not hunter.attack.attack_move_active, "the chained attack-move ends at its waypoint")
	hunter.free()
	runner.free()
	await get_tree().physics_frame


## Green Shift+RMB waypoint: the path outranks auto-attack — the enemy is left alone.
func _test_green_leg_ignores_enemies() -> void:
	var origin := _origin(Vector2(-600.0, 1000.0))
	var hunter := await _spawn(HUNTER_SCENE, HUNTER_PEER, origin, true)
	var runner := await _spawn(RUNNER_SCENE, 2, origin + Vector2(250.0, 90.0), false)
	runner.health.current = 1.0
	runner.sync_health = 1.0
	var waypoint := origin + Vector2(550.0, 0.0)
	hunter._request_chain_append(waypoint)
	await _until(func() -> bool: return hunter.queued_command_count() == 0, 8.0)
	_check(runner.is_alive(), "a green chain waypoint does not stop to attack")
	_check(hunter.global_position.distance_to(waypoint) <= 20.0, "the green leg arrives at its waypoint")
	hunter.free()
	runner.free()
	await get_tree().physics_frame


## Plain A-click, then Shift+A: the running attack-move stays the first leg.
func _test_a_click_then_shift_a() -> void:
	var origin := _origin(Vector2(-1000.0, 300.0))
	var hunter := await _spawn(HUNTER_SCENE, HUNTER_PEER, origin, false)
	var first := origin + Vector2(300.0, 0.0)
	hunter._request_attack_move(first)
	hunter._request_chain_append(origin + Vector2(300.0, 300.0), true)
	_check(hunter.queued_command_count() == 2, "Shift+A after an A-click queues a second leg")
	_check(hunter.attack.attack_move_active and hunter.attack.attack_move_destination == first,
		"the running A-click keeps going to its own destination")
	_check(hunter._chain_visual != null and hunter._chain_visual.waypoints.size() == 2
		and hunter._chain_visual.waypoint_colors[0] == MoveChainVisual.ATTACK_COLOR,
		"the line shows both red legs")
	hunter.free()
	await get_tree().physics_frame


## Open ground away from the Item Shop at the map centre.
func _origin(offset: Vector2) -> Vector2:
	return PlateauMap.spawn_center() + Vector2(900.0, -500.0) + offset


func _spawn(scene: PackedScene, peer: int, at: Vector2, physics: bool) -> Unit:
	var unit := scene.instantiate() as Unit
	unit.name = str(peer) ## Unit reads its peer id from the node name.
	_world.add_child(unit)
	unit.set_physics_process(physics)
	unit.global_position = at
	unit.sync_position = at
	await get_tree().physics_frame
	return unit


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame


func _until(condition: Callable, timeout: float) -> float:
	var waited := 0.0
	while not condition.call() and waited < timeout:
		await get_tree().physics_frame
		waited += TICK
	return waited


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)

extends Node
## Infection (docs/gameplay.README.md §3.4): a caught Runner loses his base and comes back as a
## Catcher on the Hunter's side; the Runners win when the Hunter himself falls.
## Run: godot --headless --fixed-fps 60 res://tests/session/infection_test.tscn

const MATCH_SCENE := preload("res://game/match/match.tscn")
const RUNNER := RoleConfig.Role.RUNNER
const HUNTER := RoleConfig.Role.HUNTER
const ME := 1

var _failures := 0
var _game: Node


func _ready() -> void:
	await _test_becoming_a_catcher()
	await _test_fallen_catcher()
	_test_income()
	_test_results()
	_test_catcher_titles()
	await _test_rematch()
	await _test_ends()
	print("PASS: infection" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("failed: ", what)


## Me and `runners` - 1 others against a Hunter; nobody is played by the computer.
func _start(runners: int) -> void:
	GameManager.start_practice(RUNNER, runners)
	for id: int in GameManager.players:
		GameManager.players[id].ai = false
		GameManager._loaded_peers[id] = true
	_game = MATCH_SCENE.instantiate()
	add_child(_game)
	GameManager._check_all_loaded()
	GameManager._enter_hunter_phase()
	await _frames(3)
	## He would go on hitting whoever stands near.
	_unit(GameManager.resolved_hunter_id).set_physics_process(false)


func _stop() -> void:
	_game.free()
	GameManager._reset_to_lobby_local()


func _test_becoming_a_catcher() -> void:
	await _start(3)
	var me := _unit(ME)
	var hunter := _unit(GameManager.resolved_hunter_id)
	var mate_id: int = GameManager.living_runner_ids().filter(func(id: int) -> bool: return id != ME)[0]
	GameManager.grant_crystals(ME, 500.0)
	GameManager.players[ME].research = {"wall_shield": 1}
	var construction := _game.get_node("ConstructionManager") as ConstructionManager
	for i in 3:
		_wall(construction, ME, me.global_position + Vector2(200 + 70 * i, 200))
	_wall(construction, mate_id, me.global_position + Vector2(200, 400))
	_check(_walls(ME) == 3 and _walls(mate_id) == 1, "the bases stand")

	hunter._perform_melee_on_unit(me)
	_check(me.is_alive(), "one hit is not enough")
	me.health.take_damage(me.health.current - 0.5, me.health.current)
	hunter._perform_melee_on_unit(me)
	_check(not me.is_alive() and GameManager.is_eliminated(ME), "caught")
	_check(MatchStats.value(GameManager.match_stats.values, hunter.peer_id, MatchStats.Stat.CAUGHT) == 1.0, "the Hunter gets the catch")
	_check(GameManager.phase == GameManager.Phase.HUNTER_ACTIVE, "the match goes on")
	var s := MatchObjective.read(get_tree())
	_check(s.returns_in > 0 and MatchObjective.next(s).goal.contains("Catcher"), "the panel says what happens next")

	await _until(func() -> bool: return _walls(ME) < 3, GameManager.config.infection_seconds)
	_check(_walls(ME) in [1, 2], "the base falls apart piece by piece")
	_check(not GameManager.is_catcher(ME), "before the change of sides")
	await _until(func() -> bool: return GameManager.is_catcher(ME), GameManager.config.infection_seconds + 1.0)
	await _frames(2)
	_check(_walls(ME) == 0 and _walls(mate_id) == 1, "his base is gone, the others' stand")
	var catcher := _unit(ME)
	_check(catcher != null and catcher != me and catcher.is_alive(), "he is back with a new unit")
	if catcher == null:
		_stop()
		return
	_check(catcher.role() == HUNTER and catcher.config.display_name == "Catcher", "as a Catcher")
	_check(catcher.config.base_stats.max_health < hunter.config.base_stats.max_health
		and catcher.config.base_stats.melee_damage < hunter.config.base_stats.melee_damage, "weaker than the Hunter")
	_check(GameManager.crystals_for(ME) == GameManager.economy_config.starting_crystals_for(HUNTER), "Runner Crystals are gone")
	_check((GameManager.players[ME].research as Dictionary).is_empty(), "and so is his research")
	_check(GameManager.resolved_hunter_id == hunter.peer_id, "the Hunter stays the Hunter")
	_check(NavigationMap.for_body(catcher).can_stand(catcher.global_position, catcher.config.body_radius), "he stands on free ground")
	_check(catcher.global_position.distance_to(hunter.global_position) > 1.0, "not inside the Hunter")
	var targets := catcher._enemy_candidates()
	_check(targets.has(_unit(mate_id)) and not targets.has(hunter), "he hunts the Runners, not the Hunter")
	_check(hunter.minimap_marker_color(ME) == SelectionCircle.COLOR_RUNNER_TEAM and hunter.selection_affinity_color(ME) == SelectionCircle.COLOR_RUNNER_TEAM
		and _unit(mate_id).minimap_marker_color(ME) == SelectionCircle.COLOR_HUNTER, "the Hunter is a friend now, the Runner an enemy")
	var selection := _game.get_node("SelectionManager") as SelectionManager
	_check(selection.selected == catcher, "the player controls the new unit")
	_check((_game.get_node("VisionSystem") as VisionSystem).viewer_role() == HUNTER, "and sees what the Hunter sees")


## Goes on with the match above.
func _test_fallen_catcher() -> void:
	var catcher := _unit(ME)
	catcher.grant_xp(5000.0)
	catcher.shop_inventory.append(Guidance.ITEM_ORDER[0])
	var level := catcher.level
	_check(level > 1, "a Catcher learns")
	catcher.health.take_damage(99999.0, 99999.0)
	_check(GameManager.is_eliminated(ME) and GameManager.phase == GameManager.Phase.HUNTER_ACTIVE, "a fallen Catcher ends nothing")
	await _until(func() -> bool: return not GameManager.is_eliminated(ME), GameManager.config.catcher_return_seconds + 1.0)
	await _frames(2)
	var again := _unit(ME)
	_check(again != null and again != catcher and again.is_alive(), "he gets up again")
	_check(again.level == level and again.shop_inventory == PackedStringArray([Guidance.ITEM_ORDER[0]]), "with his level and his items")
	_check(again.health.current > again.config.base_stats.max_health, "which count at once")


func _test_income() -> void:
	var hunter := GameManager.resolved_hunter_id
	var before := [GameManager.crystals_for(hunter), GameManager.crystals_for(ME)]
	GameManager.award_damage_crystals(hunter, 100.0)
	GameManager.award_damage_crystals(ME, 100.0)
	var share := GameManager.economy_config.catcher_income_share
	_check(is_equal_approx(GameManager.crystals_for(ME) - before[1], (GameManager.crystals_for(hunter) - before[0]) * share), "a Catcher earns a share of the Hunter's income")


func _test_results() -> void:
	for id: int in GameManager.living_runner_ids():
		_unit(id).health.take_damage(99999.0, 99999.0)
	_check(GameManager.phase == GameManager.Phase.ENDED and GameManager.last_result.winner == "hunter", "the last Runner ends the match")
	_check(bool(GameManager.last_result.won), "a Catcher wins with the Hunter")
	_check(not bool(GameManager.last_result.counted), "but not for his skins")
	_check(_game.find_child("Stats", true, false) != null, "the result shows the numbers")
	_check(not _game.find_children("*", "Label", true, false).filter(func(l: Label) -> bool: return l.text.contains("(Catcher)")).is_empty(), "with him as a Catcher")


func _test_catcher_titles() -> void:
	var stats := MatchStats.new()
	var roster := {1: {"role": HUNTER, "catcher": true}, 2: {"role": HUNTER}}
	stats.add(1, MatchStats.Stat.BUILT, 3.0)
	stats.add(2, MatchStats.Stat.CAUGHT)
	var titles := MatchStats.titles(stats.values, roster)
	_check(titles.get(1) == "Master builder" and MatchStats.title_role(titles[1]) == RUNNER, "a Catcher can earn a title for his time as a Runner")


func _test_rematch() -> void:
	_check(GameManager.can_rematch(), "a rematch is on offer")
	var hunter := GameManager.resolved_hunter_id
	GameManager._apply_preparation(GameManager.players, 1.0)
	_check(GameManager.resolved_hunter_id == hunter and int(GameManager.players[ME].role) == RUNNER and not GameManager.is_catcher(ME), "in a rematch everybody is on the first side again")
	_stop()
	await _frames(1)


func _test_ends() -> void:
	await _start(3)
	var me := _unit(ME)
	me.health.take_damage(99999.0, 99999.0)
	await _until(func() -> bool: return GameManager.is_catcher(ME), GameManager.config.infection_seconds + 1.0)
	await _frames(2)
	_unit(GameManager.resolved_hunter_id).health.take_damage(99999.0, 99999.0)
	_check(GameManager.phase == GameManager.Phase.ENDED and GameManager.last_result.winner == "runner", "the Runners win when the Hunter falls, Catcher or not")
	_check(not bool(GameManager.last_result.won), "a Catcher loses with him")
	_stop()
	await _frames(1)

	await _start(2)
	_unit(ME).health.take_damage(99999.0, 99999.0)
	var last: int = GameManager.living_runner_ids()[0]
	GameManager._on_peer_left(last)
	_check(GameManager.phase == GameManager.Phase.ENDED, "the match does not hang when the last Runner leaves")
	_stop()
	await _frames(1)

	GameManager.config.infection = false
	await _start(2)
	_unit(ME).health.take_damage(99999.0, 99999.0)
	_check(GameManager.seconds_until_return(ME) < 0.0, "switched off, he stays out")
	GameManager.config.infection = true
	_stop()


func _unit(peer_id: int) -> Unit:
	return _game.get_node("Players").get_node_or_null(str(peer_id)) as Unit


func _wall(construction: ConstructionManager, peer_id: int, at: Vector2) -> void:
	var wall := preload("res://src/buildings/wall.tscn").instantiate() as Building
	wall.owner_peer_id = peer_id
	wall.position = at
	construction.buildings_root.add_child(wall, true)


func _walls(peer_id: int) -> int:
	return get_tree().get_nodes_in_group("buildings").filter(func(node: Node) -> bool:
		return node is Building and (node as Building).owner_peer_id == peer_id and not node.is_queued_for_deletion()).size()


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _until(condition: Callable, seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		if condition.call():
			return
		await get_tree().physics_frame

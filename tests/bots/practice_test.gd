extends Node
## Practice match against computer players: roster and rules, what a Runner bot buys and where it
## runs (RunnerBotBrain), and a real match in which the bots build their bases.
## Run: godot --headless --fixed-fps 60 res://tests/bots/practice_test.tscn

const MATCH_SCENE := preload("res://game/match/match.tscn")
const RUNNER := RoleConfig.Role.RUNNER
const HUNTER := RoleConfig.Role.HUNTER

var _failures := 0


func _ready() -> void:
	_test_purchases()
	_test_escape()
	_test_roster()
	_test_lobby_bots()
	_test_stats()
	await _test_match()
	print("PASS: practice" if _failures == 0 else "FAIL: %d check(s)" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("failed: ", what)


func _test_purchases() -> void:
	var free := func(_key: String, _level: int) -> bool: return false
	var owned := {}
	var bought := PackedStringArray()
	for i in 5:
		var next := RunnerBotBrain.next_purchase(owned, 3, free)
		_check(next.action == "build", "a new base starts with buildings, not upgrades")
		bought.append(next.key)
		(owned.get_or_add(next.key, []) as Array).append({"name": "%s%d" % [next.key, i], "level": 1, "busy": false})
	_check(bought == PackedStringArray(["crystal_mine", "wall", "wall", "wall", "tower"]), "Mine, closed ramp, Tower: %s" % [bought])
	var upgrade := RunnerBotBrain.next_purchase(owned, 3, free)
	_check(upgrade.action == "upgrade" and upgrade.key == "crystal_mine" and upgrade.level == 2, "then the Mine goes up")
	owned["crystal_mine"][0].busy = true
	_check(RunnerBotBrain.next_purchase(owned, 3, free).key == "wall", "a busy Mine does not hold up the Walls")
	owned["wall"].pop_back()
	_check(RunnerBotBrain.next_purchase(owned, 3, free) == {"action": "build", "key": "wall"}, "a lost Wall comes first")
	_check(RunnerBotBrain.next_purchase(owned, 3, func(_k: String, _l: int) -> bool: return true).is_empty(), "nothing to be had, nothing bought")


func _test_escape() -> void:
	var places: Array[Vector2] = [Vector2(1000, 0), Vector2(-1000, 0)]
	_check(RunnerBotBrain.escape_place(Vector2.ZERO, Vector2(200, 0), places) == places[1], "it runs away from the Hunter, not past him")
	var none: Array[Vector2] = []
	_check(RunnerBotBrain.escape_place(Vector2.ZERO, Vector2(200, 0), none).x < 0.0, "without a place it just runs off")


func _test_roster() -> void:
	GameManager.start_practice(RUNNER, 3)
	_check(GameManager.players.size() == 4 and GameManager.ai_count() == 3, "three Runners and a Hunter, one of them is me")
	_check(int(GameManager.players[1].role) == RUNNER and GameManager.is_ai(GameManager.resolved_hunter_id), "a bot is the Hunter")
	_check(GameManager.phase == GameManager.Phase.RUNNER_PREPARATION and not GameManager.sandbox_mode, "it is a normal match")
	var normal := GameManager.time_left
	GameManager.start_practice(RUNNER, 3, true)
	_check(GameManager.time_left > normal, "easy: a Runner has more time")
	GameManager.report_scene_ready()
	_check(GameManager.everyone_loaded(), "nobody waits for a bot to load")
	GameManager._finish_match("runner")
	_check(bool(GameManager.last_result.won) and not bool(GameManager.last_result.counted), "a win against bots does not count for skins")
	_check(GameManager.can_rematch(), "a rematch is on offer")
	GameManager._reset_to_lobby_local()
	_check(GameManager.players.is_empty(), "no bots stay behind in the start menu")

	GameManager.start_practice(HUNTER, 2, true)
	_check(GameManager.resolved_hunter_id == 1 and GameManager.living_runner_ids().size() == 2, "as the Hunter against two bots")
	_check(GameManager.time_left < normal, "easy: the bots have less time")
	GameManager.start_practice(RUNNER, 99)
	_check(GameManager.players.size() == NetworkManager.MAX_PLAYERS, "never more than fit in a match")
	GameManager._reset_to_lobby_local()


func _test_lobby_bots() -> void:
	GameManager.prepare_lobby_test()
	GameManager.players[1] = GameManager._new_player("Host", GameManager.ANY_ROLE)
	for i in NetworkManager.MAX_PLAYERS + 2:
		GameManager.add_ai_player()
	_check(GameManager.players.size() == NetworkManager.MAX_PLAYERS, "bots fill the lobby up to the limit")
	for i in NetworkManager.MAX_PLAYERS - 2:
		GameManager.remove_ai_player()
	_check(GameManager.ai_count() == 1, "and leave one by one")
	GameManager.players[1].preferred_role = RUNNER
	_check(GameManager.is_ai(GameManager.choose_hunter_id(GameManager.players)), "a bot is the Hunter when no human wants to be")
	GameManager.players[1].preferred_role = HUNTER
	_check(GameManager.choose_hunter_id(GameManager.players) == 1, "a human who wants to be the Hunter is")
	_check(GameManager.is_ai(int(GameManager._normalize_players(GameManager.players).keys()[1])), "clients know who is a bot")
	GameManager._reset_to_lobby_local()


func _test_stats() -> void:
	var stats := MatchStats.new()
	var roster := {1: {"role": RUNNER}, 2: {"role": RUNNER}, 3: {"role": HUNTER}}
	stats.add(1, MatchStats.Stat.BUILT, 3.0)
	stats.add(2, MatchStats.Stat.BUILT, 1.0)
	stats.add(2, MatchStats.Stat.EARNED, 500.0)
	stats.add(1, MatchStats.Stat.EARNED, 900.0)
	stats.add(3, MatchStats.Stat.DESTROYED)
	stats.add(2, MatchStats.Stat.SURVIVED, 125.0)
	var titles := MatchStats.titles(stats.values, roster)
	_check(titles[1] == "Master builder" and titles[3] == "Wrecking ball", "the best get a title: %s" % titles)
	_check(titles[2] == "Escape artist", "one title each")
	_check(MatchStats.text(stats.values, 2, MatchStats.Stat.SURVIVED) == "2:05", "times read as minutes")
	_check(MatchStats.titles({}, roster).is_empty(), "no numbers, no titles")


## Two Runner bots on the default map: both have a base when the Hunter comes, and he fights them.
func _test_match() -> void:
	GameManager.start_practice(HUNTER, 2)
	var game := MATCH_SCENE.instantiate()
	add_child(game)
	var ids := GameManager.living_runner_ids()
	await _until(func() -> bool: return ids.all(func(id: int) -> bool: return _has_base(id)), GameManager.time_left)
	for id in ids:
		_check(_has_base(id), "bot %d has a Mine, a closed ramp and a Tower when the Hunter comes" % id)
		_check(MatchStats.value(GameManager.match_stats.values, id, MatchStats.Stat.BUILT) >= 5.0, "its buildings are counted")
	var homes := {}
	for node in get_tree().get_nodes_in_group("units"):
		homes[(node as Unit).runner_bot().home] = true
	_check(homes.size() == ids.size(), "every bot has a plateau of its own")

	## The same bots with the Hunter played by the computer.
	game.free()
	GameManager.start_practice(RUNNER, 2)
	GameManager.players[1].ai = true
	game = MATCH_SCENE.instantiate()
	add_child(game)
	GameManager._check_all_loaded()
	await _until(func() -> bool: return GameManager.phase == GameManager.Phase.HUNTER_ACTIVE, GameManager.time_left + 1.0)
	var hunter := GameManager.resolved_hunter_id
	await _until(func() -> bool: return MatchStats.value(GameManager.match_stats.values, hunter, MatchStats.Stat.DAMAGE) > 0.0, 60.0)
	_check(MatchStats.value(GameManager.match_stats.values, hunter, MatchStats.Stat.DAMAGE) > 0.0, "the Hunter bot finds a base and attacks it")
	game.free()
	GameManager._reset_to_lobby_local()


func _has_base(peer_id: int) -> bool:
	var count := {}
	for node in get_tree().get_nodes_in_group("buildings"):
		var building := node as Building
		if building != null and building.def != null and building.owner_peer_id == peer_id:
			count[building.def.kind] = int(count.get(building.def.kind, 0)) + 1
	return int(count.get(BuildingDef.Kind.CRYSTAL_MINE, 0)) >= 1 and int(count.get(BuildingDef.Kind.WALL, 0)) >= 3 \
		and int(count.get(BuildingDef.Kind.TOWER, 0)) >= 1


func _until(condition: Callable, seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		if condition.call():
			return
		await get_tree().physics_frame

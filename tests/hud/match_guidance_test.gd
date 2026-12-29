extends Node
## Guidance and feedback of a match: MatchObjective (next step), MatchFeedback (alarm, heartbeat,
## roster news), ObjectivePanel / AlertBanner and the minimap ping.

const HUD_SCENE := preload("res://game/match/hud.tscn")
const WALL_SCENE := preload("res://src/buildings/wall.tscn")
const LOCAL_PEER := 1

var _failures := PackedStringArray()


func _ready() -> void:
	GameManager.prepare_game_test()
	_test_runner_steps()
	_test_hunter_steps()
	_test_heartbeat_interval()
	_test_loudness()
	_test_recommendations()
	await _test_panel()
	await _test_alarm()
	await _test_caught_runner()

	if _failures.is_empty():
		print("PASS: match guidance")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures.append(what)


func _test_recommendations() -> void:
	var owned := {}
	var owns := func(kind: BuildingDef.Kind) -> bool: return owned.has(kind)
	_check(Guidance.build_shown("wall", owns) and Guidance.build_shown("crystal_mine", owns), "the first buildings are always there")
	_check(not Guidance.build_shown("research_center", owns), "no Research Center before the first Tower")
	owned[BuildingDef.Kind.TOWER] = true
	_check(Guidance.build_shown("research_center", owns), "with a Tower it appears")
	_check(not Guidance.build_shown("collector_hub", owns), "drones come after research")
	owned[BuildingDef.Kind.RESEARCH_CENTER] = true
	_check(Guidance.build_shown("collector_hub", owns) and Guidance.build_shown("crystal_extractor", owns), "with it the rest")
	for id in Guidance.ITEM_ORDER:
		_check(not ShopCatalog.item_by_id(id).is_empty(), "%s is in the shop" % id)
	var inventory := PackedStringArray()
	for i in Guidance.ITEM_ORDER.size() * 40:
		var next := Guidance.item(inventory)
		if next.is_empty():
			break
		_check(ShopCatalog.has_room(inventory, next), "there is room for %s" % next)
		inventory.append(next)
	_check(inventory[0] != inventory[1], "one level of each, not all of the first")
	_check(Guidance.item(inventory).is_empty(), "nothing is recommended once all is bought")
	var card := Button.new()
	Guidance.mark(card, true)
	Guidance.mark(card, true)
	_check(card.get_child_count() == 1, "a card is marked once")
	Guidance.mark(card, false)
	_check(card.get_child_count() == 0, "and the mark goes away")
	card.free()


func _test_runner_steps() -> void:
	var s := MatchObjective.Situation.new()
	s.preparing = true
	s.seconds_left = 42
	var first := MatchObjective.next(s)
	_check(first.title.contains("0:42"), "the preparation counts down in the title")
	_check(not first.urgent, "42 s are not urgent")
	_check(first.building == "crystal_mine" and first.step == 1, "the Mine comes first")
	s.mine_level = 1
	_check(MatchObjective.next(s).building == "wall", "then Walls")
	s.walls = 1
	_check(MatchObjective.next(s).building == "tower", "then a Tower")
	s.towers = 1
	_check(MatchObjective.next(s).step == 4, "then the Mine's upgrade")
	s.mine_level = MatchObjective.MINE_GOAL_LEVEL
	_check(MatchObjective.next(s).step == MatchObjective.RUNNER_STEPS, "the Research Center is the last step")
	s.has_research_center = true
	_check(MatchObjective.next(s).step == 0, "after the steps only the goal is left")
	s.walls = 0
	_check(MatchObjective.next(s).building == "wall", "lost Walls bring their step back")
	s.seconds_left = 5
	_check(MatchObjective.next(s).urgent, "the last seconds are urgent")
	s.eliminated = true
	s.runners_alive = 1
	_check(MatchObjective.next(s).goal == "1 Runner still alive", "a fallen Runner sees who is left")


func _test_hunter_steps() -> void:
	var s := MatchObjective.Situation.new()
	s.role = RoleConfig.Role.HUNTER
	s.preparing = true
	_check(MatchObjective.next(s).goal == "Pick your skills", "the Hunter picks skills while he waits")
	s.preparing = false
	s.skill_points = 1
	s.can_buy_item = true
	_check(MatchObjective.next(s).goal == "Spend your skill point", "skill points before the shop")
	s.skill_points = 0
	_check(MatchObjective.next(s).goal == "Buy an item", "then the shop")
	s.can_buy_item = false
	_check(MatchObjective.next(s).goal == "Find a base", "no hit yet: find a base")


func _test_heartbeat_interval() -> void:
	_check(MatchFeedback.heartbeat_interval(900.0, 900.0) == INF, "no heartbeat at the edge of the range")
	_check(MatchFeedback.heartbeat_interval(10.0, 0.0) == INF, "range 0 switches it off")
	_check(
		MatchFeedback.heartbeat_interval(100.0, 900.0) < MatchFeedback.heartbeat_interval(600.0, 900.0),
		"the heart beats faster the closer the Hunter is"
	)


func _test_loudness() -> void:
	_check(is_equal_approx(SoundManager.loudness_at(0.0, 960.0), 1.0), "full volume at the screen centre")
	_check(SoundManager.loudness_at(1500.0, 960.0) < 1.0, "quieter off screen")
	_check(is_zero_approx(SoundManager.loudness_at(5000.0, 960.0)), "silent far away")


func _test_panel() -> void:
	var hud := HUD_SCENE.instantiate()
	add_child(hud)
	await get_tree().process_frame
	await get_tree().process_frame
	var panel := hud.find_child("ObjectivePanel", true, false) as ObjectivePanel
	_check(panel != null and panel.visible, "a match shows the objective")
	_check(not (hud.get_node("%Status") as Label).visible, "the debug status line is for the sandbox only")
	var step := panel.find_child("Step", true, false) as Control
	_check(step.visible, "the next step shows while hints are on")
	SettingsManager.set_hints(false)
	panel.show_objective(MatchObjective.next(MatchObjective.read(get_tree())))
	_check(not step.visible, "hints off: only the title stays")
	SettingsManager.set_hints(true)
	hud.queue_free()
	await get_tree().process_frame


func _add_wall(at: Vector2, peer_id: int) -> Building:
	var wall := WALL_SCENE.instantiate() as Building
	wall.owner_peer_id = peer_id
	wall.position = at
	add_child(wall)
	return wall


func _test_alarm() -> void:
	var feedback := MatchFeedback.new()
	add_child(feedback)
	var warnings: Array[String] = []
	var pings: Array[Vector2] = []
	feedback.warned.connect(func(message: String, _place: Vector2, _danger: bool) -> void: warnings.append(message))
	feedback.pinged.connect(func(place: Vector2) -> void: pings.append(place))
	var own := _add_wall(Vector2(300, 0), LOCAL_PEER)
	var foreign := _add_wall(Vector2(-900, 0), LOCAL_PEER + 1)
	await _seconds(0.3)
	foreign.health.take_damage(5.0, foreign.max_health)
	await _seconds(0.3)
	_check(warnings.is_empty(), "a team mate's Wall raises no alarm")
	for hit in 3:
		own.health.take_damage(1.0, own.max_health)
		await _seconds(0.3)
	_check(warnings.size() == 1, "one attack raises one alarm, not one per hit (%d)" % warnings.size())
	_check(pings.size() == 1 and pings[0] == own.global_position, "the minimap pings the attacked Wall")
	own.health.take_damage(own.max_health * 2.0, own.max_health)
	await _seconds(0.3)
	_check(warnings.size() == 2 and warnings[-1].contains("destroyed"), "losing it is reported")
	var sold := _add_wall(Vector2(600, 0), LOCAL_PEER)
	await _seconds(0.3)
	sold.queue_free()
	await _seconds(0.3)
	_check(warnings.size() == 2, "a Wall its owner removes is no loss")
	foreign.queue_free()
	feedback.queue_free()
	await get_tree().process_frame


func _test_caught_runner() -> void:
	var mate: Dictionary = GameManager.players[LOCAL_PEER].duplicate(true)
	mate.name = "Mate"
	GameManager.players[2] = mate
	var feedback := MatchFeedback.new()
	add_child(feedback)
	var warnings: Array[String] = []
	feedback.warned.connect(func(message: String, _place: Vector2, _danger: bool) -> void: warnings.append(message))
	mate.alive = false
	GameManager.players_changed.emit()
	GameManager.players_changed.emit()
	_check(warnings == ["Mate was caught"], "a caught team mate is announced once: %s" % [warnings])
	feedback.queue_free()
	await get_tree().process_frame


func _seconds(duration: float) -> void:
	await get_tree().create_timer(duration).timeout

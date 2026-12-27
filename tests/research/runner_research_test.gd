extends Node2D
## WP-27 Character-tab research + Repair Efficiency on a real Runner (offline peer 1 = host =
## owner): Repair Efficiency, Toughness, First Aid, Light Feet (incl. A-5) and Dodge Roll
## (distance, cooldown per level, blocked by a Wall, host validation). Levels 1–3, nothing
## without research.
##   godot --headless --path . res://tests/research/runner_research_test.tscn

const RUNNER_SCENE := preload("res://src/units/runner/runner.tscn")
const HUNTER_SCENE := preload("res://src/units/hunter/hunter.tscn")
const WALL_SCENE := preload("res://src/buildings/wall.tscn")
const OWNER := 1
const HUNTER_PEER := 1000
const IDS := ["repair_efficiency", "toughness", "first_aid", "light_feet", "dodge_roll"]

var _failures: PackedStringArray = PackedStringArray()


func _ready() -> void:
	GameManager.prepare_game_test()
	GameManager._set_phase(GameManager.Phase.HUNTER_ACTIVE)
	await _test_repair_efficiency()
	await _test_toughness()
	await _test_first_aid()
	await _test_light_feet()
	await _test_dodge_roll()
	await _test_dodge_slot()
	await _test_mineral_mining()
	await _test_collector()
	if _failures.is_empty():
		print("PASS: runner research")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _test_repair_efficiency() -> void:
	_reset()
	var wall := _wall("RepairWall", Vector2.ZERO)
	var runner := await _runner("RepairRunner", Vector2(40, 0))
	var per_second := RepairSkill.DEF.value_per_second
	_near(RunnerResearchEffects.repair_multiplier(OWNER), 1.0, "no bonus without research")
	var bonus := ResearchCatalog.get_def("repair_efficiency").value_per_level
	for lvl in [0, 1, 2, 3]:
		GameManager.set_research_level(OWNER, "repair_efficiency", lvl)
		wall.health.current = wall.max_health * 0.2
		var before := wall.health.current
		runner._server_begin_repair(wall)
		runner.server_repair_tick(1.0)
		var expected := per_second * (1.0 + (bonus[lvl - 1] if lvl > 0 else 0.0))
		_near(wall.health.current - before, expected, "repair level %d heals %s per second" % [lvl, expected])
	_free([wall, runner])


## Collector drones (docs/economy.README.md §2.4): fetch Minerals on their own, obey orders, and can
## be shot down.
func _test_collector() -> void:
	_reset()
	for old in get_tree().get_nodes_in_group(MineralDeposit.GROUP):
		old.take(INF)
	GameManager.players[OWNER]["role"] = RoleConfig.Role.RUNNER
	var hub := preload("res://src/buildings/collector_hub.tscn").instantiate() as Building
	hub.owner_peer_id = OWNER
	hub.position = PlateauMap.world_bounds().get_center()
	add_child(hub)
	hub.process_mode = Node.PROCESS_MODE_DISABLED
	hub.state = Building.State.IDLE
	var def := hub.def
	var drone := _drone(hub.position + Vector2(200.0, 0.0), def)
	_fly(drone, 3.0)
	_check(drone.global_position.distance_to(hub.position) < CollectorDrone.UNLOAD_DISTANCE + 10.0, "no deposit: it waits at its Hub")
	var deposits: Array[MineralDeposit] = []
	for distance in [700.0, 300.0]:
		var deposit := MineralDeposit.new()
		deposit.position = hub.position + Vector2(distance, 0.0)
		add_child(deposit)
		deposit.remaining = def.collector_load * 1.5
		deposits.append(deposit)
	var far := deposits[0]
	var near := deposits[1]
	var trip := 2.0 * 300.0 / def.collector_speed + def.collector_dig_seconds + 1.0
	var before := GameManager.minerals_for(OWNER)
	_fly(drone, 0.5)
	_check(drone.deposit() == near, "it flies to the nearest deposit")
	_fly(drone, trip)
	_near(GameManager.minerals_for(OWNER) - before, def.collector_load, "it brings one load home")
	_near(near.remaining, def.collector_load * 0.5, "the deposit shrinks by it")
	_eq_int(hub.drone_factory().deliveries, 1, "the Hub counts the load")

	drone.server_order(hub.position + Vector2(0.0, 500.0))
	_fly(drone, 10.0)
	_check(drone.state == CollectorDrone.State.IDLE, "sent somewhere it stays there")
	_near(drone.global_position.distance_to(hub.position + Vector2(0.0, 500.0)), 0.0, "exactly where it was sent", 10.0)
	drone.server_order(far.position, far)
	_check(drone.deposit() == far and drone.state == CollectorDrone.State.OUTBOUND, "a deposit as target: it digs there")
	drone.cargo = 1.0
	drone.server_order(hub.position, hub)
	before = GameManager.minerals_for(OWNER)
	_fly(drone, 10.0)
	_check(GameManager.minerals_for(OWNER) - before >= 1.0, "sent to its Hub it brings home what it has")

	var hunter := await _hunter("DroneHunter", drone.global_position + Vector2(30.0, 0.0))
	GameManager.players[HUNTER_PEER] = {"name": "Hunter", "role": RoleConfig.Role.HUNTER, "crystals": 0.0}
	_check(hunter._enemy_candidates().has(drone), "the Hunter may attack it")
	_check(hunter._clickable_enemy_building_at(drone.global_position) == drone, "and can click it")
	hunter._perform_melee(drone)
	_check(drone.health.current < drone.max_health(), "his blow hurts it")
	_near(drone.sync_health, drone.health.current, "and everybody hears of it")
	drone.health.current = 0.1
	var crystals := GameManager.crystals_for(HUNTER_PEER)
	hunter._perform_melee(drone)
	_check(not drone.is_alive() and drone.is_queued_for_deletion(), "without health it is gone")
	_check(GameManager.crystals_for(HUNTER_PEER) - crystals >= def.collector_bounty, "and he is paid for it")
	_check(not hunter._enemy_candidates().has(drone), "it is no target any more")
	GameManager.players.erase(HUNTER_PEER)
	await get_tree().process_frame
	_free([hub, far, near, hunter])


## Only the test ticks it.
func _drone(at: Vector2, def: BuildingDef) -> CollectorDrone:
	var drone := ConstructionManager.DRONE_SCENE.instantiate() as CollectorDrone
	drone.def = def
	drone.owner_peer_id = OWNER
	drone.position = at
	add_child(drone)
	drone.set_physics_process(false)
	return drone


func _fly(drone: CollectorDrone, seconds: float) -> void:
	for i in ceili(seconds * 20.0):
		drone.server_tick(0.05)


## Minerals (docs/economy.README.md §2.3): locked without the research, walk there, one load per
## dig, stopped by an order or damage, and a dry deposit comes back elsewhere.
func _test_mineral_mining() -> void:
	_reset()
	var config := GameManager.economy_config
	var field := MineralField.new()
	add_child(field)
	var places: Array[Vector2] = []
	for i in config.mineral_deposit_count + 2:
		places.append(Vector2(-1800.0 + 500.0 * i, 1000.0))
	field.setup(places)
	_check(field.filled().size() == config.mineral_deposit_count, "the field starts with the configured number of deposits")
	var deposit := field.filled()[0]
	var runner := await _runner("DigRunner", deposit.global_position + Vector2(0.0, -300.0))
	runner.set_physics_process(true)
	runner._server_begin_mine(deposit)
	_check(not runner.is_mining(), "no digging without the research")
	GameManager.set_research_level(OWNER, "mineral_mining", 1)
	var before := GameManager.minerals_for(OWNER)
	runner._server_begin_mine(deposit)
	_check(runner.is_mining(), "the research unlocks digging")
	await _frames(240, func() -> bool: return MineralMining.in_range(runner, deposit))
	_check(MineralMining.in_range(runner, deposit), "the Runner walks to the deposit")
	_near(GameManager.minerals_for(OWNER), before, "nothing before the first load is dug out")
	var full := deposit.remaining
	await _frames(ceili(config.mineral_dig_seconds * 60.0) + 30, func() -> bool: return deposit.remaining < full)
	_near(GameManager.minerals_for(OWNER) - before, MineralMining.load_size(OWNER), "one dig brings one load")
	_near(full - deposit.remaining, MineralMining.load_size(OWNER), "and the deposit shrinks by it")
	await _frames(20)
	_check(runner.mining_progress > 0.0, "digging goes on by itself")
	runner.health.take_damage(1.0, runner.stats.final_value(StatBlock.Stat.MAX_HEALTH))
	await _frames(2)
	_check(not runner.is_mining() and runner.mining_progress == 0.0, "damage stops the digging")
	runner._server_begin_mine(deposit)
	await _frames(5)
	runner._stop_channels()
	_check(not runner.is_mining(), "another order stops the digging")
	deposit.take(deposit.remaining)
	runner._server_begin_mine(deposit)
	_check(not runner.is_mining(), "a dry deposit cannot be dug")
	field._physics_process(0.1)
	_check(field.filled().size() == config.mineral_deposit_count - 1, "a dry deposit stays dry for a while")
	field._physics_process(config.mineral_respawn_seconds)
	_check(field.filled().size() == config.mineral_deposit_count, "then another place holds Minerals")
	GameManager.set_research_level(OWNER, "mineral_mining", 0)
	_free([runner, field])


## Waits up to `count` physics frames, or until `done`.
func _frames(count: int, done := Callable()) -> void:
	for i in count:
		if done.is_valid() and done.call():
			return
		await get_tree().physics_frame


func _test_toughness() -> void:
	_reset()
	var runner := await _runner("ToughRunner", Vector2.ZERO)
	var base := runner.stats.final_value(StatBlock.Stat.MAX_HEALTH)
	var bonus := ResearchCatalog.get_def("toughness").value_per_level
	for lvl in [1, 2, 3]:
		GameManager.set_research_level(OWNER, "toughness", lvl)
		runner.runner_research().tick(0.0)
		_near(runner.stats.final_value(StatBlock.Stat.MAX_HEALTH), base + bonus[lvl - 1],
			"Toughness level %d: +%d max HP" % [lvl, int(bonus[lvl - 1])])
	_near(runner.health.current, base + bonus[2], "the extra HP arrives filled on the host")
	GameManager.set_research_level(OWNER, "toughness", 0)
	runner.runner_research().tick(0.0)
	_near(runner.stats.final_value(StatBlock.Stat.MAX_HEALTH), base, "no bonus without the research")
	_free([runner])


func _test_first_aid() -> void:
	_reset()
	var runner := await _runner("AidRunner", Vector2.ZERO)
	var research := runner.runner_research()
	var maximum := runner.stats.final_value(StatBlock.Stat.MAX_HEALTH)
	runner.health.take_damage(60.0, maximum)
	var hurt := runner.health.current
	research.server_tick(10.0)
	_near(runner.health.current, hurt, "no regeneration without First Aid")
	var def := ResearchCatalog.get_def("first_aid")
	for lvl in [1, 2, 3]:
		GameManager.set_research_level(OWNER, "first_aid", lvl)
		runner.health.current = hurt
		research.on_damage_taken()
		research.server_tick(def.duration - 0.5)
		_near(runner.health.current, hurt, "level %d: nothing during the first %s s after a hit" % [lvl, def.duration])
		research.server_tick(1.5)
		_near(runner.health.current, hurt + def.value(lvl) * 1.0,
			"level %d heals %s HP/s once the delay is over" % [lvl, def.value(lvl)])
	## A new hit restarts the delay (through the health signal).
	runner.health.take_damage(5.0, maximum)
	var after_hit := runner.health.current
	research.server_tick(1.0)
	_near(runner.health.current, after_hit, "a hit restarts the First Aid delay")
	_free([runner])


## F-6 / A-5: Light Feet only while no Hunter is within 600 px, so a Runner is never faster
## than the Hunter's base speed near him.
func _test_light_feet() -> void:
	_reset()
	var runner := await _runner("FeetRunner", Vector2.ZERO)
	var research := runner.runner_research()
	var base := runner.stats.final_value(StatBlock.Stat.MOVEMENT_SPEED)
	var def := ResearchCatalog.get_def("light_feet")
	research.refresh_light_feet()
	_near(runner.stats.final_value(StatBlock.Stat.MOVEMENT_SPEED), base, "no bonus without research")
	var hunter := await _hunter("FeetHunter", Vector2(5000, 5000))
	var hunter_base := hunter.stats.base_value(StatBlock.Stat.MOVEMENT_SPEED)
	for lvl in [1, 2, 3]:
		GameManager.set_research_level(OWNER, "light_feet", lvl)
		hunter.global_position = Vector2(def.threshold + 100.0, 0)
		research.refresh_light_feet()
		_near(runner.stats.final_value(StatBlock.Stat.MOVEMENT_SPEED), base * (1.0 + def.value(lvl)),
			"level %d: +%d %% speed with no Hunter near" % [lvl, int(def.value(lvl) * 100.0)])
		_near(runner.movement.speed, base * (1.0 + def.value(lvl)), "the movement component follows (level %d)" % lvl)
		hunter.global_position = Vector2(def.threshold - 50.0, 0)
		research.refresh_light_feet()
		var near_speed := runner.stats.final_value(StatBlock.Stat.MOVEMENT_SPEED)
		_near(near_speed, base, "level %d: no bonus with a Hunter within %d px" % [lvl, int(def.threshold)])
		_check(near_speed <= hunter_base, "A-5: level %d never faster than the Hunter's base speed near him (%s vs %s)" % [lvl, near_speed, hunter_base])
	_check(def.threshold >= 600.0, "the Hunter radius is at least 600 px (F-6)")
	_free([runner, hunter])


func _test_dodge_roll() -> void:
	_reset()
	var runner := await _runner("DodgeRunner", Vector2.ZERO)
	_check(not runner.can_dodge(), "no Dodge Roll without research")
	_check(not runner._server_dodge(Vector2.RIGHT), "the host rejects a roll without research")
	var def := ResearchCatalog.get_def("dodge_roll")
	GameManager.set_research_level(OWNER, "dodge_roll", 1)
	var start := runner.global_position
	_check(runner._server_dodge(Vector2.RIGHT), "level 1: the roll starts")
	_near(runner.dodge_cooldown_left(), def.value(1), "level 1 cooldown %s s" % def.value(1))
	_near(runner.dodge_cooldown_view, def.value(1), "the owner's HUD gets the cooldown")
	_check(not runner._server_dodge(Vector2.RIGHT), "no second roll while it runs / cools down")
	for i in 20:
		runner._server_tick_dodge(1.0 / 60.0)
	_near(runner.global_position.distance_to(start), def.threshold, "the roll covers %d px" % int(def.threshold))
	_check(not runner._server_tick_dodge(1.0 / 60.0), "the roll ends after its duration")
	runner._server_tick_dodge(def.value(1))
	_check(runner.can_dodge(), "ready again after the cooldown")
	for lvl in [2, 3]:
		GameManager.set_research_level(OWNER, "dodge_roll", lvl)
		runner._dodge_cooldown_left = 0.0
		runner._dodge_time_left = 0.0
		runner._server_dodge(Vector2.UP)
		_near(runner.dodge_cooldown_left(), def.value(lvl), "level %d cooldown %s s" % [lvl, def.value(lvl)])
		for i in 20:
			runner._server_tick_dodge(1.0 / 60.0)
	## A Wall in the way stops the roll.
	runner._dodge_cooldown_left = 0.0
	runner.global_position = Vector2(-600, 400)
	var wall := _wall("DodgeWall", Vector2(-520, 400))
	await get_tree().physics_frame
	await get_tree().physics_frame
	runner._server_dodge(Vector2.RIGHT)
	for i in 20:
		runner._server_tick_dodge(1.0 / 60.0)
	_check(runner.global_position.x < -520.0 - 20.0,
		"a Wall stops the roll before it (x %s)" % runner.global_position.x)
	## Host validation: phase lock.
	runner._dodge_cooldown_left = 0.0
	GameManager._set_phase(GameManager.Phase.LOBBY)
	_check(not runner._server_dodge(Vector2.RIGHT), "no roll outside the match phases")
	GameManager._set_phase(GameManager.Phase.HUNTER_ACTIVE)
	_free([runner, wall])


## The Runner's Dodge Roll slot in the selection panel's skill slot (same look as the Hunter bar).
func _test_dodge_slot() -> void:
	_reset()
	var runner := await _runner("SlotRunner", Vector2(300, -300))
	var slot := RunnerDodgeSlot.new()
	add_child(slot)
	await get_tree().process_frame
	slot.set_process(false)
	slot.bind_runner(runner)
	_check(not slot.button().visible, "no Dodge slot without the research")
	_check(slot.jump_button().visible and not slot.jump_button().disabled, "the cliff jump is always there")
	runner._on_movement_jumped(Vector2.ZERO, Vector2.ONE, 0.3)
	slot.bind_runner(runner)
	_near(slot.jump_button().cooldown_left, runner.config.cliff_jump_cooldown, "its sweep follows the jump cooldown")
	GameManager.set_research_level(OWNER, "dodge_roll", 2)
	slot.bind_runner(runner)
	_check(slot.button().visible, "the slot shows once Dodge Roll is researched")
	_check(slot.button().key_label == "SP", "the key badge reads SP (Space)")
	_check(slot.button().rank == 2 and slot.button().max_rank == 3, "pips show the research level")
	_check(not slot.button().disabled, "ready to roll")
	runner._server_dodge(Vector2.RIGHT)
	slot.bind_runner(runner)
	_near(slot.button().cooldown_left, runner.dodge_cooldown_view, "the sweep follows the owner's cooldown")
	_check(slot.button().disabled, "on cooldown the slot cannot be clicked")
	_check(slot.button().tooltip_text.contains("Dodge Roll"), "the tooltip names the skill")
	slot.bind_runner(null)
	_check(not slot.visible, "no Runner selected: no slot")
	slot.free()
	_free([runner])


func _reset() -> void:
	for research_id in IDS:
		GameManager.set_research_level(OWNER, research_id, 0)


func _wall(node_name: String, at: Vector2) -> Building:
	var wall := WALL_SCENE.instantiate() as Building
	wall.name = node_name
	wall.owner_peer_id = OWNER
	add_child(wall)
	wall.global_position = at
	wall.state = Building.State.IDLE
	return wall


func _runner(holder_name: String, at: Vector2) -> Unit:
	return await _unit(RUNNER_SCENE, holder_name, OWNER, at)


func _hunter(holder_name: String, at: Vector2) -> Unit:
	return await _unit(HUNTER_SCENE, holder_name, HUNTER_PEER, at)


## Units take their peer id from the node name; each gets its own parent.
func _unit(scene: PackedScene, holder_name: String, peer: int, at: Vector2) -> Unit:
	var holder := Node2D.new()
	holder.name = holder_name
	add_child(holder)
	var unit := scene.instantiate() as Unit
	unit.name = str(peer)
	holder.add_child(unit)
	unit.global_position = at
	unit.set_physics_process(false)
	await get_tree().physics_frame
	return unit


func _free(nodes: Array) -> void:
	for node in nodes:
		if node == null or not is_instance_valid(node):
			continue
		var target: Node = node
		if node is Unit:
			target = (node as Node).get_parent()
		target.free()


func _eq_int(actual: int, expected: int, message: String) -> void:
	_check(actual == expected, "%s (got %d, expected %d)" % [message, actual, expected])


func _near(actual: float, expected: float, message: String, tolerance := 0.0) -> void:
	if tolerance > 0.0 and absf(actual - expected) <= tolerance:
		return
	if not is_equal_approx(snappedf(actual, 0.001), snappedf(expected, 0.001)):
		_failures.append("%s (got %s, expected %s)" % [message, actual, expected])


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)

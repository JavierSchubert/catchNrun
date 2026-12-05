extends Node
## A balance edit reaches what is already on the map (docs/sandbox.README.md §4, "Why an edit
## takes effect immediately"): a placed Tower and the played Runner, in a real sandbox match.
##   godot --headless --path . res://tests/sandbox/balance_live_test.tscn

const TOWER_PATH := "res://balance/buildings/tower.tres"
const RUNNER_PATH := "res://balance/units/runner.tres"

var _failures: PackedStringArray = PackedStringArray()


func _ready() -> void:
	GameManager.prepare_sandbox(SandboxScenarios.FREE)
	var match_scene: Node = load("res://game/match/match.tscn").instantiate()
	get_tree().root.add_child.call_deferred(match_scene)
	await get_tree().process_frame
	get_tree().current_scene = match_scene
	await _wait(1.5)

	var runner := SelectionQueries.unit_for_peer(get_tree(), GameManager.SANDBOX_RUNNER_ID)
	_check(runner != null, "the sandbox Runner is on the map")
	var tower := await _place_tower(runner) if runner != null else null
	_check(tower != null, "a Tower could be placed next to the Runner")
	if runner != null and tower != null:
		_test_tower(tower)
		_test_runner(runner)
	SandboxBalanceTuner.reset_all(get_tree())
	_check(SandboxBalanceTuner.change_count() == 0, "the test leaves the balance as found")
	_finish()


func _test_tower(tower: Building) -> void:
	var def := load(TOWER_PATH) as BuildingDef
	_check(def == tower.def, "the placed Tower reads the cached tower.tres instance")
	SandboxBalanceTuner.set_table_entry(def, "hp_per_level", 0, 999.0, TOWER_PATH, get_tree())
	_check(is_equal_approx(tower.max_health, 999.0),
		"an HP table edit reaches the placed Tower (%s)" % tower.max_health)
	_check(is_equal_approx(tower.health.current, 999.0), "an undamaged Tower stays full")
	var before := tower.stats.final_value(StatBlock.Stat.RANGED_DAMAGE)
	SandboxBalanceTuner.set_value(def.tower_base_stats, "ranged_damage", before + 40.0, TOWER_PATH, get_tree())
	_check(tower.stats.final_value(StatBlock.Stat.RANGED_DAMAGE) > before,
		"a damage edit reaches the placed Tower")


func _test_runner(runner: Unit) -> void:
	var config := load(RUNNER_PATH) as RoleConfig
	_check(config == runner.config, "the Runner reads the cached runner.tres instance")
	var before := runner.stats.final_value(StatBlock.Stat.MAX_HEALTH)
	SandboxBalanceTuner.set_value(config.base_stats, "max_health", before + 50.0, RUNNER_PATH, get_tree())
	_check(is_equal_approx(runner.stats.final_value(StatBlock.Stat.MAX_HEALTH), before + 50.0),
		"a max-health edit reaches the Runner")
	## Regression: the share used to be measured against the already-edited sheet.
	_check(is_equal_approx(runner.health.current, before + 50.0),
		"a full-health Runner stays full after a max-health edit (%s)" % runner.health.current)
	SandboxBalanceTuner.set_value(config.base_stats, "movement_speed", 400.0, RUNNER_PATH, get_tree())
	_check(is_equal_approx(runner.movement.speed, 400.0), "a speed edit reaches the Runner")


## Places a real Tower through the construction rules on the first free spot around `runner`.
func _place_tower(runner: Unit) -> Building:
	var cm := get_tree().current_scene.get_node("ConstructionManager") as ConstructionManager
	GameManager.grant_crystals(GameManager.SANDBOX_RUNNER_ID, 100000.0)
	for radius: float in [200.0, 350.0, 500.0, 700.0]:
		for step in 12:
			var spot: Vector2 = runner.global_position + Vector2.RIGHT.rotated(TAU * step / 12.0) * radius
			var anchor := cm.grid.snap_anchor_cell(spot, Vector2i(2, 2))
			if cm.place_now(GameManager.SANDBOX_RUNNER_ID, "tower", anchor) != ConstructionManager.PlaceResult.PLACED:
				continue
			await _wait(0.3)
			for node in get_tree().get_nodes_in_group("buildings"):
				if node is Building and (node as Building).def != null \
						and (node as Building).def.resource_path == TOWER_PATH:
					return node as Building
	return null


func _finish() -> void:
	if _failures.is_empty():
		print("PASS: sandbox balance live")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures.append(what)
		print("failed: %s" % what)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

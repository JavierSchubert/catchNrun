extends Node
## Sandbox scenarios (docs/sandbox.README.md): the data table and what
## GameManager.prepare_sandbox() makes of it.
##   godot --headless --path . res://tests/sandbox/sandbox_scenario_test.tscn

var _failures: PackedStringArray = PackedStringArray()


func _ready() -> void:
	_test_catalog()
	_test_scenario_values()
	_test_prepare_free()
	_test_prepare_hunter_dummy()
	_test_prepare_early_game()
	_test_restart_keeps_scenario()
	_test_unknown_scenario_falls_back()
	_test_scene_ready_spawns_everyone()
	if _failures.is_empty():
		print("PASS: sandbox scenarios (%d scenarios)" % SandboxScenarios.ids().size())
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


## The match scene reports only the played character as loaded (sender_id() resolves to
## sandbox_active_peer). In every scenario that single report must complete the roster, or
## match.gd never spawns the characters — hunter_dummy, which starts on the Hunter, once did.
func _test_scene_ready_spawns_everyone() -> void:
	for scenario_id in SandboxScenarios.ids():
		GameManager.prepare_sandbox(scenario_id)
		_check(not GameManager.everyone_loaded(),
			"%s: not loaded before the match scene reports" % scenario_id)
		GameManager.report_scene_ready()
		_check(GameManager.everyone_loaded(),
			"%s: the played character's scene-ready completes the roster" % scenario_id)


## Every scenario is complete and distinguishable: the picker shows title + summary, and the
## id is what GameManager stores and --sandbox-scenario accepts.
func _test_catalog() -> void:
	var ids := SandboxScenarios.ids()
	_check(ids.size() >= 3, "at least three scenarios (got %d)" % ids.size())
	var seen := {}
	for scenario_id in ids:
		_check(not seen.has(scenario_id), "scenario id '%s' is unique" % scenario_id)
		seen[scenario_id] = true
		_check(not scenario_id.is_empty(), "no scenario has an empty id")
		_check(not SandboxScenarios.title_of(scenario_id).is_empty(),
			"%s has a title" % scenario_id)
		_check(not SandboxScenarios.summary_of(scenario_id).is_empty(),
			"%s has a summary" % scenario_id)
		var role := SandboxScenarios.active_role(scenario_id)
		_check(role == RoleConfig.Role.RUNNER or role == RoleConfig.Role.HUNTER,
			"%s starts on a real role" % scenario_id)
		_check(SandboxScenarios.has(scenario_id), "%s is found by has()" % scenario_id)
	_check(SandboxScenarios.has(SandboxScenarios.default_id()), "the default id exists")
	_check(not SandboxScenarios.has("no_such_scenario"), "an unknown id is not reported as known")


## The three shipped scenarios differ in exactly the ways the sandbox relies on.
func _test_scenario_values() -> void:
	_check(SandboxScenarios.active_role(SandboxScenarios.HUNTER_DUMMY) == RoleConfig.Role.HUNTER,
		"the training ground starts you on the Hunter")
	_check(SandboxScenarios.dummy_count(SandboxScenarios.HUNTER_DUMMY) > 0,
		"the training ground asks for dummies")
	_check(SandboxScenarios.dummy_count(SandboxScenarios.FREE) == 0,
		"free play asks for no dummies")
	_check(SandboxScenarios.dummy_count(SandboxScenarios.EARLY_GAME) == 0,
		"the early game asks for no dummies")

	_check(not SandboxScenarios.prepares(SandboxScenarios.FREE),
		"free play opens with the Hunter phase already running")
	_check(SandboxScenarios.prepares(SandboxScenarios.EARLY_GAME),
		"the early game opens in the Runner preparation")

	## MATCH_VALUE means "ask balance/", a fixed number means "ignore balance/".
	_check(is_equal_approx(SandboxScenarios.crystals_for(SandboxScenarios.EARLY_GAME, 20.0), 20.0),
		"the early game uses the match starting Crystals")
	_check(is_equal_approx(SandboxScenarios.crystals_for(SandboxScenarios.FREE, 20.0), 20.0),
		"free play uses the match starting Crystals")
	_check(SandboxScenarios.uses_match_crystals(SandboxScenarios.FREE)
		and SandboxScenarios.uses_match_crystals(SandboxScenarios.EARLY_GAME)
		and not SandboxScenarios.uses_match_crystals(SandboxScenarios.HUNTER_DUMMY),
		"only free play and early game read the match starting Crystals")
	_check(is_equal_approx(
			SandboxScenarios.crystals_for(SandboxScenarios.HUNTER_DUMMY, 20.0),
			SandboxScenarios.TEST_CRYSTALS),
		"the training ground keeps the test budget")
	_check(is_equal_approx(SandboxScenarios.head_start_for(SandboxScenarios.EARLY_GAME, 60.0), 60.0),
		"the early game uses the match head start")
	## A scenario that does not prepare has no preparation time, whatever match.tres says.
	_check(is_equal_approx(SandboxScenarios.head_start_for(SandboxScenarios.FREE, 60.0), 0.0),
		"free play has no preparation time")


func _test_prepare_free() -> void:
	GameManager.prepare_sandbox(SandboxScenarios.FREE)
	_check(GameManager.sandbox_mode, "prepare_sandbox turns sandbox mode on")
	_check(GameManager.sandbox_scenario == SandboxScenarios.FREE, "the scenario is remembered")
	_check(GameManager.phase == GameManager.Phase.HUNTER_ACTIVE, "free play opens in HUNTER_ACTIVE")
	_check(is_equal_approx(GameManager.time_left, 0.0), "free play has no countdown")
	_check(GameManager.local_peer_id() == GameManager.SANDBOX_RUNNER_ID,
		"free play starts on the Runner")
	_check(GameManager.players.has(GameManager.SANDBOX_RUNNER_ID)
		and GameManager.players.has(GameManager.SANDBOX_HUNTER_ID),
		"both sandbox characters are in the roster")
	_check(int(GameManager.players[GameManager.SANDBOX_HUNTER_ID]["role"]) == RoleConfig.Role.HUNTER,
		"the sandbox Hunter has the Hunter role")
	_check(GameManager.resolved_hunter_id == GameManager.SANDBOX_HUNTER_ID,
		"the Hunter is the resolved Hunter")
	var economy := GameManager.economy_config
	var runner_start := economy.runner_starting_crystals
	var hunter_start := economy.hunter_starting_crystals
	_check(is_equal_approx(GameManager.crystals_for(GameManager.SANDBOX_RUNNER_ID), runner_start),
		"free play gives the Runner the Runner starting Crystals")
	_check(is_equal_approx(GameManager.crystals_for(GameManager.SANDBOX_HUNTER_ID), hunter_start),
		"free play gives the Hunter the Hunter starting Crystals")
	## The sandbox panel's Start Crystals dials: edit the balance values, restart, they apply
	## separately per role.
	SandboxBalanceTuner.set_value(economy, "runner_starting_crystals", runner_start + 500.0, "res://balance/rules/economy.tres")
	SandboxBalanceTuner.set_value(economy, "hunter_starting_crystals", hunter_start + 70.0, "res://balance/rules/economy.tres")
	GameManager.prepare_sandbox(SandboxScenarios.FREE)
	_check(is_equal_approx(GameManager.crystals_for(GameManager.SANDBOX_RUNNER_ID), runner_start + 500.0),
		"an edited runner_starting_crystals applies to the Runner on the next sandbox start")
	_check(is_equal_approx(GameManager.crystals_for(GameManager.SANDBOX_HUNTER_ID), hunter_start + 70.0),
		"an edited hunter_starting_crystals applies to the Hunter on the next sandbox start")
	SandboxBalanceTuner.reset(economy, "runner_starting_crystals")
	SandboxBalanceTuner.reset(economy, "hunter_starting_crystals")
	GameManager.prepare_sandbox(SandboxScenarios.FREE)
	_check(is_equal_approx(GameManager.crystals_for(GameManager.SANDBOX_RUNNER_ID), runner_start)
		and is_equal_approx(GameManager.crystals_for(GameManager.SANDBOX_HUNTER_ID), hunter_start),
		"resetting the starting Crystals restores the defaults on the next start")

func _test_prepare_hunter_dummy() -> void:
	GameManager.prepare_sandbox(SandboxScenarios.HUNTER_DUMMY)
	_check(GameManager.local_peer_id() == GameManager.SANDBOX_HUNTER_ID,
		"the training ground starts you on the Hunter")
	_check(GameManager.phase == GameManager.Phase.HUNTER_ACTIVE,
		"the training ground opens in HUNTER_ACTIVE so the Hunter is on the map")
	_check(SandboxScenarios.dummy_count(GameManager.sandbox_scenario) > 0,
		"the match scene is asked for dummies in this scenario")


func _test_prepare_early_game() -> void:
	GameManager.prepare_sandbox(SandboxScenarios.EARLY_GAME)
	_check(GameManager.phase == GameManager.Phase.RUNNER_PREPARATION,
		"the early game opens in RUNNER_PREPARATION")
	_check(GameManager.local_peer_id() == GameManager.SANDBOX_RUNNER_ID,
		"the early game starts you on the Runner")
	_check(is_equal_approx(GameManager.time_left, GameManager.head_start_duration),
		"the early game runs the full preparation timer (%.1f s, got %.1f s)" % [
			GameManager.head_start_duration, GameManager.time_left
		])
	var starting := GameManager.economy_config.runner_starting_crystals
	_check(is_equal_approx(GameManager.crystals_for(GameManager.SANDBOX_RUNNER_ID), starting),
		"the early game funds the Runner with the Runner starting Crystals (%.0f)" % starting)
	_check(is_equal_approx(GameManager.crystals_for(GameManager.SANDBOX_HUNTER_ID),
			GameManager.economy_config.hunter_starting_crystals),
		"the early game funds the Hunter with the Hunter starting Crystals")
	_check(GameManager.crystals_for(GameManager.SANDBOX_RUNNER_ID) < SandboxScenarios.TEST_CRYSTALS,
		"the early game is not the million-Crystal budget")


## An empty id means "same scenario again" — that is what the Restart button relies on.
func _test_restart_keeps_scenario() -> void:
	GameManager.prepare_sandbox(SandboxScenarios.HUNTER_DUMMY)
	GameManager.prepare_sandbox("")
	_check(GameManager.sandbox_scenario == SandboxScenarios.HUNTER_DUMMY,
		"an empty scenario id keeps the current scenario")


func _test_unknown_scenario_falls_back() -> void:
	_check(SandboxScenarios.sanitize("no_such_scenario") == SandboxScenarios.default_id(),
		"an unknown id sanitizes to the default")
	GameManager.prepare_sandbox("no_such_scenario")
	_check(GameManager.sandbox_scenario == SandboxScenarios.default_id(),
		"preparing with an unknown id lands on the default scenario")
	_check(GameManager.sandbox_mode, "an unknown id still gives a usable sandbox")


func _check(condition: bool, message: String) -> bool:
	if not condition:
		_failures.append(message)
	return condition

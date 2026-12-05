extends Node
## Training dummy (docs/sandbox.README.md): it takes real structure damage, never dies for
## good, pays no bounty and measures DPS. The physics process is switched off and server_tick()
## is driven by hand, so every check is deterministic instead of frame-rate dependent.
##   godot --headless --path . res://tests/sandbox/training_dummy_test.tscn

const DUMMY_SCENE := preload("res://src/sandbox/training_dummy.tscn")
const TEST_HP := 1000.0

var _failures: PackedStringArray = PackedStringArray()


func _ready() -> void:
	## The dummy reads GameManager.players through Building.team_role(); a prepared sandbox
	## gives it the roster it would have in the real training ground.
	GameManager.prepare_sandbox(SandboxScenarios.HUNTER_DUMMY)
	TrainingDummy.max_health_setting = TEST_HP
	TrainingDummy.reset_delay = 2.0
	TrainingDummy.invincible = false

	_test_builds_instantly()
	_test_records_damage()
	_test_goes_down_and_comes_back()
	_test_invincible_never_goes_down()
	_test_dps_window_expires()
	_test_no_bounty_and_no_upgrade()
	_test_hp_setting_applies_to_a_standing_dummy()

	## Leave the shared dials as the game ships them.
	TrainingDummy.max_health_setting = 5000.0
	TrainingDummy.invincible = false
	if _failures.is_empty():
		print("PASS: sandbox training dummy")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


## A dummy is usable the moment it exists: no build timer to wait out.
func _test_builds_instantly() -> void:
	var dummy := _spawn()
	dummy.server_tick(0.1)
	_check(not dummy.is_under_construction(), "a dummy finishes building on its first tick")
	_check(is_equal_approx(dummy.max_health, TEST_HP),
		"a dummy has the configured HP (%.0f, got %.0f)" % [TEST_HP, dummy.max_health])
	_check(dummy.is_attackable(), "a fresh dummy is a valid target")
	_check(dummy.is_in_group("buildings"),
		"a dummy is in the buildings group, so the Hunter can acquire it")
	_check(dummy.is_in_group(TrainingDummy.GROUP), "a dummy is findable by the sandbox panel")
	_free(dummy)


## apply_damage is the single entry point for structure damage; the dummy measures exactly
## what was applied, which is what the DPS readout reports.
func _test_records_damage() -> void:
	var dummy := _ready_dummy()
	var applied := dummy.apply_damage(150.0)
	_check(is_equal_approx(applied, 150.0), "the dummy applies the damage it was given")
	_check(is_equal_approx(dummy.total_damage, 150.0), "the dummy records the damage")
	_check(is_equal_approx(dummy.health.current, TEST_HP - 150.0), "the dummy loses the health")
	dummy.apply_damage(50.0)
	_check(is_equal_approx(dummy.total_damage, 200.0), "damage accumulates across hits")
	_check(dummy.dps() > 0.0, "the rolling DPS is above zero right after a hit")

	dummy.reset_stats()
	_check(is_equal_approx(dummy.total_damage, 0.0), "clearing the counters zeroes the total")
	_check(is_equal_approx(dummy.dps(), 0.0), "clearing the counters zeroes the DPS")
	_check(dummy.health.current < TEST_HP, "clearing the counters does not heal the dummy")
	_free(dummy)


## At 0 HP it goes down for reset_delay and comes back full — it is never freed, so the
## Hunter keeps a target without respawning anything.
func _test_goes_down_and_comes_back() -> void:
	var dummy := _ready_dummy()
	dummy.apply_damage(TEST_HP * 2.0)
	_check(dummy.is_down(), "a dummy at 0 HP goes down")
	_check(not dummy.is_attackable(), "a dummy that is down is not a target")
	_check(is_instance_valid(dummy), "a dummy is never freed, unlike a real structure")
	_check(is_equal_approx(dummy.total_damage, TEST_HP),
		"the killing blow counts only the health it actually removed (%.0f, got %.0f)" % [
			TEST_HP, dummy.total_damage
		])

	dummy.server_tick(TrainingDummy.reset_delay * 0.5)
	_check(dummy.is_down(), "the dummy stays down for the configured delay")
	dummy.server_tick(TrainingDummy.reset_delay)
	_check(not dummy.is_down(), "the dummy comes back after the delay")
	_check(is_equal_approx(dummy.health.current, TEST_HP), "the dummy comes back at full health")
	_check(dummy.is_attackable(), "the dummy is a target again")
	_free(dummy)


## Invincible is for sustained-DPS runs: the dummy must not interrupt the measurement, and
## the killing blow must still be counted in full.
func _test_invincible_never_goes_down() -> void:
	var dummy := _ready_dummy()
	TrainingDummy.invincible = true
	dummy.apply_damage(TEST_HP * 3.0)
	_check(not dummy.is_down(), "an invincible dummy never goes down")
	_check(is_equal_approx(dummy.health.current, TEST_HP), "an invincible dummy stays at full health")
	_check(dummy.total_damage > 0.0, "an invincible dummy still counts the damage")
	_check(dummy.is_attackable(), "an invincible dummy stays a target")
	TrainingDummy.invincible = false
	_free(dummy)


## The rolling window is what makes the readout a "current" DPS rather than a session average.
func _test_dps_window_expires() -> void:
	var dummy := _ready_dummy()
	dummy.apply_damage(100.0)
	_check(dummy.dps() > 0.0, "DPS is above zero inside the window")
	## Ticking past the window with no further hits must drop the old hit.
	dummy.server_tick(TrainingDummy.DPS_WINDOW + 1.0)
	_check(is_equal_approx(dummy.dps(), 0.0),
		"DPS falls back to zero once the window has passed (got %.2f)" % dummy.dps())
	_check(dummy.total_damage > 0.0, "the total damage is not a rolling value")
	_free(dummy)


## Hitting a dummy must not move the Crystal economy the sandbox is there to measure.
func _test_no_bounty_and_no_upgrade() -> void:
	var dummy := _ready_dummy()
	_check(is_equal_approx(dummy.invested_crystals(), 0.0),
		"a dummy holds no invested Crystals, so destroying it pays no bounty")
	_check(is_equal_approx(GameManager.structure_bounty_for(dummy.invested_crystals()), 0.0),
		"the bounty for a dummy is zero")
	_check(not dummy.can_upgrade(), "a dummy cannot be upgraded")
	_free(dummy)


## The HP dial in the sandbox panel has to reach dummies that are already standing.
func _test_hp_setting_applies_to_a_standing_dummy() -> void:
	var dummy := _ready_dummy()
	dummy.apply_damage(100.0)
	TrainingDummy.max_health_setting = TEST_HP * 2.0
	dummy.refresh_from_settings()
	_check(is_equal_approx(dummy.max_health, TEST_HP * 2.0),
		"a standing dummy takes the new HP (%.0f, got %.0f)" % [TEST_HP * 2.0, dummy.max_health])
	_check(is_equal_approx(dummy.health.current, TEST_HP * 2.0),
		"re-seeding a dummy puts it back to full")
	TrainingDummy.max_health_setting = TEST_HP
	_free(dummy)


# --- Helpers ---------------------------------------------------------------------------

## A dummy in the tree with its own physics switched off, so only the test drives server_tick.
func _spawn() -> TrainingDummy:
	var dummy := DUMMY_SCENE.instantiate() as TrainingDummy
	add_child(dummy)
	dummy.set_physics_process(false)
	return dummy


## A dummy that has finished building and is at full health.
func _ready_dummy() -> TrainingDummy:
	var dummy := _spawn()
	dummy.server_tick(0.1)
	dummy.reset_now()
	return dummy


func _free(dummy: TrainingDummy) -> void:
	remove_child(dummy)
	dummy.free()


func _check(condition: bool, message: String) -> bool:
	if not condition:
		_failures.append(message)
	return condition

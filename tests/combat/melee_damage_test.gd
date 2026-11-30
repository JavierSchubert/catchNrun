extends Node
## Checks hunter melee damage and zero runner damage.
##   godot --headless --path . res://tests/combat/melee_damage_test.tscn

var _failures: PackedStringArray = PackedStringArray()


func _ready() -> void:
	_test_hunter_damages_runner()
	_test_runner_deals_zero()
	_test_health_reaches_zero()
	_test_defense_diminishing_returns()
	_test_structure_melee()
	if _failures.is_empty():
		print("PASS: melee damage")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _test_hunter_damages_runner() -> void:
	var hunter := _sheet(25.0, 0.0)
	var runner := _sheet(0.0, 0.0)
	var result := CombatDamage.resolve_melee(hunter, runner)
	_near(float(result.damage), 25.0, "hunter melee damage passes through with zero defense")


func _test_runner_deals_zero() -> void:
	var runner := _sheet(0.0, 0.0)
	var hunter := _sheet(25.0, 0.0)
	var result := CombatDamage.resolve_melee(runner, hunter)
	_near(float(result.damage), 0.0, "runner melee damage is zero")


func _test_health_reaches_zero() -> void:
	var health := HealthComponent.new()
	add_child(health)
	## Lambdas capture locals by value; a one-slot array lets the callback report back.
	var died := [false]
	health.died.connect(func() -> void: died[0] = true)
	health.setup(50.0)
	health.take_damage(25.0, 50.0)
	_near(health.current, 25.0, "partial damage reduces current health")
	health.take_damage(25.0, 50.0)
	_near(health.current, 0.0, "lethal damage empties health")
	if not bool(died[0]):
		_fail("health emits died at zero")
	if health.is_alive():
		_fail("health is not alive after lethal damage")


## WP-23: damage = raw * K / (K + defense), K = 100 from balance/rules/combat.tres.
func _test_defense_diminishing_returns() -> void:
	_near(CombatDamage.defense_constant(), 100.0, "defense constant K comes from balance/rules/combat.tres")
	var hunter := _sheet(25.0, 0.0)
	var result := CombatDamage.resolve_melee(hunter, _sheet(0.0, 100.0))
	_near(float(result.damage), 12.5, "100 defense halves damage")
	result = CombatDamage.resolve_melee(hunter, _sheet(0.0, 300.0))
	_near(float(result.damage), 6.25, "300 defense removes 75 %")
	result = CombatDamage.resolve_melee(hunter, _sheet(0.0, 20.0))
	_near(float(result.damage), 25.0 * 100.0 / 120.0, "base 20 defense removes 1/6")
	result = CombatDamage.resolve_melee(hunter, _sheet(0.0, 10000.0))
	if float(result.damage) <= 0.0:
		_fail("very high defense never reduces damage to 0")
	result = CombatDamage.resolve_melee(hunter, _sheet(0.0, -50.0))
	_near(float(result.damage), 25.0, "negative defense is clamped to 0 (no amplification)")
	_near(CombatDamage.defense_reduction(100.0), 0.5, "defense_reduction(100) = 50 %")
	_near(CombatDamage.defense_reduction(0.0), 0.0, "defense_reduction(0) = 0 %")


## Structures have no StatSheet: crit applies, defense 0, raw damage passes through.
func _test_structure_melee() -> void:
	var hunter := _sheet(25.0, 0.0)
	var result := CombatDamage.resolve_melee_vs_structure(hunter)
	_near(float(result.damage), 25.0, "structure melee passes raw damage through (defense 0)")
	if bool(result.critical):
		_fail("structure melee does not crit at 0 crit chance")
	var crit_block := StatBlock.new()
	crit_block.melee_damage = 20.0
	crit_block.critical_chance = 1.0
	crit_block.critical_damage_multiplier = 2.0
	crit_block.lifesteal_chance = 0.0
	var crit_sheet := StatSheet.new()
	crit_sheet.set_base(crit_block)
	result = CombatDamage.resolve_melee_vs_structure(crit_sheet)
	_near(float(result.damage), 40.0, "structure melee applies the crit multiplier")
	if not bool(result.critical):
		_fail("structure melee reports the crit")
	result = CombatDamage.resolve_melee_vs_structure(_sheet(0.0, 0.0))
	_near(float(result.damage), 0.0, "zero melee damage deals nothing to structures")
	_near(CombatDamage.roll_lifesteal(hunter), 0.0, "no lifesteal at 0 lifesteal chance")


func _sheet(melee_damage: float, defense: float) -> StatSheet:
	var block := StatBlock.new()
	block.melee_damage = melee_damage
	block.defense = defense
	block.critical_chance = 0.0
	block.lifesteal_chance = 0.0
	var sheet := StatSheet.new()
	sheet.set_base(block)
	return sheet


func _near(actual: float, expected: float, label: String) -> void:
	if absf(actual - expected) > 0.001:
		_fail("%s (got %s, expected %s)" % [label, actual, expected])


func _fail(message: String) -> void:
	_failures.append(message)

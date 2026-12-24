extends Node
## Headless checks for building levels, costs, and the Crystal economy from
## docs/economy.README.md and docs/construction.README.md §7.
##   godot --headless --path . res://tests/construction/building_economy_test.tscn

var _failures: PackedStringArray = PackedStringArray()


func _ready() -> void:
	_test_building_def_formulas()
	_test_cost_table()
	_test_max_levels()
	_test_build_time_cap()
	_test_crystal_mine_def_matches_docs()
	_test_wall_shield()
	_test_construction_catalog()
	_test_building_icons()
	_test_economy_spend_and_grant()
	_test_starting_crystals_per_role()
	_test_damage_resolution()
	_test_attack_range_stat()
	if _failures.is_empty():
		print("PASS: building economy")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _test_building_def_formulas() -> void:
	var def := BuildingDef.new()
	def.base_cost = 40.0
	def.cost_growth = 1.5
	def.base_hp = 100.0
	def.hp_growth = 1.3
	def.base_build_seconds = 3.0
	def.build_time_growth = 1.2
	_near(def.cost_for_level(1), 40.0, "level 1 cost equals base_cost")
	_near(def.cost_for_level(2), 60.0, "level 2 cost applies cost_growth once")
	_near(def.hp_for_level(1), 100.0, "level 1 hp equals base_hp")
	_near(def.hp_for_level(3), 100.0 * 1.3 * 1.3, "level 3 hp applies hp_growth twice")
	_near(def.build_seconds_for_level(1), 3.0, "level 1 build time equals base_build_seconds")
	_check(def.build_seconds_for_level(4) > def.build_seconds_for_level(1), "build time increases with level")
	_check(def.cost_for_level(5) > def.cost_for_level(1), "build cost increases with level")
	_check(def.hp_for_level(5) > def.hp_for_level(1), "max hp increases with level")
	# Per-level tables win over the formula; levels past the table fall back to it.
	def.hp_per_level = PackedFloat64Array([111.0, 222.0])
	def.cost_per_level = PackedFloat64Array([7.0])
	def.build_seconds_per_level = PackedFloat64Array([2.5])
	_near(def.hp_for_level(1), 111.0, "hp_per_level[0] is the level 1 hp")
	_near(def.hp_for_level(2), 222.0, "hp_per_level[1] is the level 2 hp")
	_near(def.hp_for_level(3), 100.0 * 1.3 * 1.3, "a level past hp_per_level uses the formula")
	_near(def.hp_for_level(0), 111.0, "level 0 clamps to the level 1 table entry")
	_near(def.cost_for_level(1), 7.0, "cost_per_level[0] is the level 1 cost")
	_near(def.cost_for_level(2), 60.0, "a level past cost_per_level uses the formula")
	_near(def.build_seconds_for_level(1), 2.5, "build_seconds_per_level[0] is the level 1 build time")


## Rebalance 2026-12-02 (Crystal numbers x10, flatter curves): Wall and Tower cost x1.35 per
## level (tables rounded to readable numbers, so each step stays within ~6 % of x1.35). The Mine
## follows its own table, checked below.
func _test_cost_table() -> void:
	var expected := {"wall": 80.0, "tower": 240.0, "crystal_mine": 160.0}
	for key in expected.keys():
		var def := _def(str(key))
		if def == null:
			continue
		var base: float = expected[key]
		_near(def.cost_for_level(1), base, "%s level 1 costs %s crystals" % [key, base])
		_check(def.cost_per_level.size() == def.max_level, "%s has one cost per level" % key)
		for level in range(2, def.max_level + 1):
			_check(def.cost_for_level(level) > def.cost_for_level(level - 1), "%s cost rises into Lv %d" % [key, level])
	for key in ["wall", "tower"]:
		var def := _def(key)
		if def == null:
			continue
		_near(def.cost_growth, 1.35, "%s cost grows x1.35 per level" % key)
		for level in range(2, def.max_level + 1):
			_near(def.cost_for_level(level) / def.cost_for_level(level - 1), 1.35,
				"%s cost x1.35 into Lv %d" % [key, level], 0.08)


func _test_max_levels() -> void:
	var expected := {"wall": 12, "tower": 12, "crystal_mine": 11}
	for key in expected.keys():
		var def := _def(str(key))
		if def == null:
			continue
		_check(def.max_level == int(expected[key]), "%s max level is %d" % [key, int(expected[key])])


func _test_build_time_cap() -> void:
	for key in ["wall", "tower", "crystal_mine"]:
		var def := _def(key)
		if def == null:
			continue
		_check(
			def.build_seconds_for_level(def.max_level) <= def.max_build_seconds,
			"%s build time at its max level stays within max_build_seconds" % key
		)


func _test_crystal_mine_def_matches_docs() -> void:
	var def := _def("crystal_mine")
	if def == null:
		return
	_check(def.kind == BuildingDef.Kind.CRYSTAL_MINE, "crystal mine def is kind CRYSTAL_MINE")
	## Output per 2 s tick, max 540 (270 / s) at Lv 11 (rebalance 2026-12-02, x10 numbers).
	var outputs := [20.0, 30.0, 45.0, 65.0, 90.0, 125.0, 170.0, 230.0, 310.0, 410.0, 540.0]
	for i in outputs.size():
		_near(def.mine_output_for_level(i + 1), outputs[i], "Lv %d mine produces %s crystals/tick" % [i + 1, outputs[i]])
	## Payback rises from 70 s (Lv 2) to 400 s (Lv 11), see balance_curve_test A-1 / E-1.
	var costs := [160.0, 350.0, 710.0, 1200.0, 1900.0, 3200.0, 4800.0, 7600.0, 12000.0, 18000.0, 26000.0]
	for i in costs.size():
		_near(def.cost_for_level(i + 1), costs[i], "Lv %d mine costs %s" % [i + 1, costs[i]])
	_near(def.mine_interval, 2.0, "mine generation interval defaults to 2.0 seconds")


## Lastenheft R-2: no wall shield without the "wall_shield" research (WP-27, not wired yet).
func _test_wall_shield() -> void:
	var def := _def("wall")
	if def == null:
		return
	for legacy in ["shield_unlock_level", "shield_base", "shield_growth"]:
		_check(not _has_property(def, legacy), "the level-based wall shield field %s is gone" % legacy)
	var wall := (load("res://src/buildings/wall.tscn") as PackedScene).instantiate() as Building
	add_child(wall)
	wall.state = Building.State.IDLE
	while wall.level < def.max_level:
		wall.begin_upgrade()
		wall._complete_construction()
	_near(wall.max_shield, 0.0, "even a max-level wall has no shield without the research")
	wall.free()


func _has_property(object: Object, property: String) -> bool:
	for entry in object.get_property_list():
		if str(entry.get("name", "")) == property:
			return true
	return false


func _test_construction_catalog() -> void:
	_check(ConstructionManager.scene_for("wall") != null, "wall has a scene")
	_check(ConstructionManager.scene_for("tower") != null, "tower has a scene")
	_check(ConstructionManager.scene_for("crystal_mine") != null, "crystal mine has a scene")
	_check(ConstructionManager.scene_for("nope") == null, "unknown key has no scene")
	_check(ConstructionManager.def_for("wall").footprint == Vector2i(1, 1), "wall footprint is 1x1")
	_check(ConstructionManager.def_for("tower").footprint == Vector2i(2, 2), "tower footprint is 2x2")
	_check(ConstructionManager.def_for("crystal_mine").footprint == Vector2i(2, 2), "mine footprint is 2x2")


func _test_building_icons() -> void:
	for key in ["wall", "tower", "crystal_mine"]:
		var icon := BuildingIcons.icon_for(key)
		_check(icon != null, "%s has a building icon" % key)
		if icon != null:
			_check(icon.get_width() == ModelPictures.SIZE, "%s icon has the expected width" % key)
	_check(
		BuildingIcons.texture_for_level("tower", 5, 20)
			== load("res://assets/sprites/buildings/tower_128/tower_blue_01.png"),
		"tower uses its first art through level 5"
	)
	_check(
		BuildingIcons.texture_for_level("tower", 6, 20)
			== load("res://assets/sprites/buildings/tower_128/tower_blue_02.png"),
		"tower switches to its second art at level 6"
	)
	_check(
		BuildingIcons.texture_for_level("tower", 10, 20)
			== load("res://assets/sprites/buildings/tower_128/tower_blue_02.png"),
		"tower level 10 uses the second art"
	)
	_check(
		BuildingIcons.texture_for_level("tower", 20, 20)
			== load("res://assets/sprites/buildings/tower_128/tower_blue_04.png"),
		"tower uses its fourth art at max level"
	)
	_check(
		BuildingIcons.texture_for_level("crystal_mine", 9, 11)
			== load("res://assets/sprites/buildings/crystal_mine_128/mine_blue_03.png"),
		"mine uses its third art from level 9"
	)
	var wall := _def("wall")
	if wall == null:
		return
	## Eight art stages spread over max level 12.
	var wall_stage_levels := [1, 3, 4, 6, 7, 9, 10, 12]
	for stage_index in wall_stage_levels.size():
		var stage := stage_index + 1
		var expected_path := "res://assets/sprites/buildings/crystal_wall_128/crystal_wall_level_%02d.png" % stage
		_check(
			BuildingIcons.texture_for_level("wall", wall_stage_levels[stage_index], wall.max_level)
				== load(expected_path),
			"wall uses crystal art stage %d at level %d" % [stage, wall_stage_levels[stage_index]]
		)
	_check(
		BuildingIcons.texture_for_level("wall", wall.max_level, wall.max_level)
			== load("res://assets/sprites/buildings/crystal_wall_128/crystal_wall_level_08.png"),
		"wall uses its eighth art at max level"
	)


## Runners and the Hunter start a match with different budgets (balance/rules/economy.tres):
## the preparation broadcast funds every roster entry by its assigned role.
func _test_starting_crystals_per_role() -> void:
	var economy := GameManager.economy_config
	_near(economy.runner_starting_crystals, 200.0, "Runners start with 200 Crystals")
	_near(economy.hunter_starting_crystals, 0.0, "the Hunter starts with 0 Crystals")
	_near(economy.starting_crystals_for(RoleConfig.Role.RUNNER), 200.0, "the Runner role maps to the Runner value")
	_near(economy.starting_crystals_for(RoleConfig.Role.HUNTER), 0.0, "the Hunter role maps to the Hunter value")
	GameManager._apply_preparation({
		1: {"name": "Hunter", "role": RoleConfig.Role.HUNTER, "crystals": 999.0},
		2: {"name": "Runner A", "role": RoleConfig.Role.RUNNER, "crystals": 999.0},
		3: {"name": "Runner B", "role": RoleConfig.Role.RUNNER},
	}, 10.0)
	_near(GameManager.crystals_for(1), economy.hunter_starting_crystals, "the match Hunter gets the Hunter starting Crystals")
	_near(GameManager.crystals_for(2), economy.runner_starting_crystals, "a match Runner gets the Runner starting Crystals")
	_near(GameManager.crystals_for(3), economy.runner_starting_crystals, "every Runner gets the Runner starting Crystals")


func _test_economy_spend_and_grant() -> void:
	GameManager.prepare_game_test()
	var starting := GameManager.crystals_for(1)
	_near(starting, 200.0, "a fresh match grants a Runner 200 starting crystals")
	_near(starting, GameManager.economy_config.runner_starting_crystals, "Runner starting crystals match EconomyConfig")

	var spent := GameManager.try_spend_crystals(1, 8.0)
	_check(spent, "spending less than the balance succeeds")
	_near(GameManager.crystals_for(1), starting - 8.0, "balance decreases by the spent amount")

	var overspent := GameManager.try_spend_crystals(1, starting * 10.0)
	_check(not overspent, "spending more than the balance fails")
	_near(GameManager.crystals_for(1), starting - 8.0, "a failed spend does not change the balance")

	GameManager.grant_crystals(1, 50.0)
	_near(GameManager.crystals_for(1), starting - 8.0 + 50.0, "granting crystals increases the balance")

	_check(not GameManager.try_spend_crystals(999, 1.0), "spending for an unknown player fails")

	## WP-32 H-14: damage pays hunter_crystals_per_damage per point (the rate is tuning).
	var rate := GameManager.economy_config.hunter_crystals_per_damage
	_check(rate > 0.0, "the Hunter earns Crystals for damage")
	var before := GameManager.crystals_for(1)
	GameManager.award_damage_crystals(1, 100.0)
	_near(GameManager.crystals_for(1), before + 100.0 * rate, "100 damage pays the hunter 100 x the rate")
	GameManager.award_damage_crystals(1, 0.0)
	_near(GameManager.crystals_for(1), before + 100.0 * rate, "zero damage pays nothing")


func _test_damage_resolution() -> void:
	var attacker := _damage_sheet(10.0, 40.0)
	var target := _damage_sheet(0.0, 0.0)

	var melee := CombatDamage.resolve_melee(attacker, target)
	_check(melee.has("damage"), "resolve_melee returns a damage key")
	_check(melee.has("critical"), "resolve_melee returns a critical key")
	_check(melee.has("lifesteal"), "resolve_melee returns a lifesteal key")
	_near(float(melee.damage), 10.0, "resolve_melee reads MELEE_DAMAGE")

	var ranged := CombatDamage.resolve_ranged(attacker, target)
	_check(ranged.has("damage"), "resolve_ranged returns a damage key")
	_check(ranged.has("critical"), "resolve_ranged returns a critical key")
	_check(ranged.has("lifesteal"), "resolve_ranged returns a lifesteal key")
	_near(float(ranged.damage), 40.0, "resolve_ranged reads RANGED_DAMAGE")


func _test_attack_range_stat() -> void:
	_check(
		int(StatBlock.Stat.ATTACK_RANGE) == int(StatBlock.Stat.ATTACK_SPEED) + 1,
		"ATTACK_RANGE is appended after ATTACK_SPEED"
	)
	var block := StatBlock.new()
	block.attack_range = 200.0
	_near(block.get_base(StatBlock.Stat.ATTACK_RANGE), 200.0, "StatBlock exposes attack_range")

	var sheet := StatSheet.new()
	sheet.set_base(block)
	_near(sheet.final_value(StatBlock.Stat.ATTACK_RANGE), 200.0, "attack range starts at its base value")

	var modifier := StatModifier.new()
	modifier.kind = StatModifier.Kind.PERCENT
	modifier.scope = StatModifier.Scope.ONE_STAT
	modifier.stat = StatBlock.Stat.ATTACK_RANGE
	modifier.value = 0.25
	sheet.add_modifier(modifier)
	_near(sheet.final_value(StatBlock.Stat.ATTACK_RANGE), 250.0, "attack range honours percentage modifiers")

	var penalty := StatModifier.new()
	penalty.kind = StatModifier.Kind.FLAT
	penalty.scope = StatModifier.Scope.ONE_STAT
	penalty.stat = StatBlock.Stat.ATTACK_RANGE
	penalty.value = -1000.0
	sheet.add_modifier(penalty)
	_near(sheet.final_value(StatBlock.Stat.ATTACK_RANGE), 0.0, "attack range is clamped to zero")

	_check(StatIcons.display_name(StatBlock.Stat.ATTACK_RANGE) == "Attack Range", "attack range has a label")
	_check(StatIcons.ICON_PATHS.has(StatBlock.Stat.ATTACK_RANGE), "attack range has an icon path")


func _def(key: String) -> BuildingDef:
	var def := load("res://balance/buildings/%s.tres" % key) as BuildingDef
	_check(def != null, "balance/buildings/%s.tres loads" % key)
	return def


func _damage_sheet(melee_damage: float, ranged_damage: float) -> StatSheet:
	var block := StatBlock.new()
	block.melee_damage = melee_damage
	block.ranged_damage = ranged_damage
	block.defense = 0.0
	block.critical_chance = 0.0
	block.lifesteal_chance = 0.0
	var sheet := StatSheet.new()
	sheet.set_base(block)
	return sheet


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _near(actual: float, expected: float, message: String, eps := 0.01) -> void:
	if absf(actual - expected) > eps:
		_failures.append("%s (got %s expected %s)" % [message, actual, expected])

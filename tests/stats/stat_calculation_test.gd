extends Node
## Checks final stat values from docs/stats.README.md.
##   godot --headless --path . res://tests/stats/stat_calculation_test.tscn

const HUNTER_CONFIG: RoleConfig = preload("res://balance/units/hunter.tres")

var _failures: PackedStringArray = PackedStringArray()


func _ready() -> void:
	_test_formula()
	_test_documented_damage_example()
	_test_constraints()
	_test_hud_display_format()
	_test_hunter_survivability_balance()
	_test_hunter_reward_icons()
	_test_shop_price_scaling()
	_test_shared_bonus_format()
	if _failures.is_empty():
		print("PASS: stat calculation")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _test_formula() -> void:
	var sheet := _sheet(10.0)
	_near(sheet.final_value(StatBlock.Stat.MELEE_DAMAGE), 10.0, "no modifiers leaves the base value")
	var health := StatSheet.new()
	var health_base := StatBlock.new()
	health_base.max_health = 100.0
	health.set_base(health_base)
	health.add_modifier(_mod(StatModifier.Kind.PERCENT, StatModifier.Scope.ONE_STAT, StatBlock.Stat.MAX_HEALTH, 0.20))
	_near(health.final_value(StatBlock.Stat.MAX_HEALTH), 120.0, "+20% of 100 is 120")
	health.add_modifier(_mod(StatModifier.Kind.PERCENT, StatModifier.Scope.ONE_STAT, StatBlock.Stat.MAX_HEALTH, -0.20))
	_near(health.final_value(StatBlock.Stat.MAX_HEALTH), 100.0, "percentage modifiers sum before they are applied")
	sheet.add_modifier(_mod(StatModifier.Kind.FLAT, StatModifier.Scope.ONE_STAT, StatBlock.Stat.MELEE_DAMAGE, 5.0))
	sheet.add_modifier(_mod(StatModifier.Kind.PERCENT, StatModifier.Scope.ONE_STAT, StatBlock.Stat.MELEE_DAMAGE, 0.50))
	_near(sheet.final_value(StatBlock.Stat.MELEE_DAMAGE), 22.5, "flat is added before the percentage")


func _test_documented_damage_example() -> void:
	var sheet := _sheet(10.0)
	sheet.add_modifier(_mod(StatModifier.Kind.FLAT, StatModifier.Scope.ONE_STAT, StatBlock.Stat.MELEE_DAMAGE, 5.0))
	sheet.add_modifier(_mod(StatModifier.Kind.PERCENT, StatModifier.Scope.ONE_STAT, StatBlock.Stat.MELEE_DAMAGE, 0.20))
	sheet.add_modifier(_mod(StatModifier.Kind.PERCENT, StatModifier.Scope.ALL_DAMAGE, StatBlock.Stat.MELEE_DAMAGE, 0.10))
	_near(sheet.final_value(StatBlock.Stat.MELEE_DAMAGE), 19.5, "sword, berserker perk, and all-damage ring make 19.5 melee damage")
	_near(sheet.final_value(StatBlock.Stat.RANGED_DAMAGE), 11.0, "all-damage percent also applies to ranged damage")
	_near(sheet.final_value(StatBlock.Stat.MAGIC_DAMAGE), 11.0, "all-damage percent also applies to magic damage")
	_near(sheet.final_value(StatBlock.Stat.DEFENSE), 20.0, "all-damage does not change defense")


func _test_constraints() -> void:
	var sheet := _sheet(0.0)
	sheet.add_modifier(_mod(StatModifier.Kind.FLAT, StatModifier.Scope.ONE_STAT, StatBlock.Stat.CRITICAL_CHANCE, 2.0))
	_near(sheet.final_value(StatBlock.Stat.CRITICAL_CHANCE), 1.0, "critical chance clamps to 1")
	sheet.clear_modifiers()
	sheet.add_modifier(_mod(StatModifier.Kind.FLAT, StatModifier.Scope.ONE_STAT, StatBlock.Stat.LUCK, 2.0))
	_near(sheet.final_value(StatBlock.Stat.LUCK), 1.0, "Luck clamps to 1")
	sheet.clear_modifiers()
	sheet.add_modifier(_mod(StatModifier.Kind.FLAT, StatModifier.Scope.ONE_STAT, StatBlock.Stat.LIFESTEAL_CHANCE, -1.0))
	_near(sheet.final_value(StatBlock.Stat.LIFESTEAL_CHANCE), 0.0, "lifesteal chance clamps to 0")
	sheet.clear_modifiers()
	sheet.add_modifier(_mod(StatModifier.Kind.FLAT, StatModifier.Scope.ONE_STAT, StatBlock.Stat.MAX_HEALTH, -1000.0))
	_near(sheet.final_value(StatBlock.Stat.MAX_HEALTH), 0.0, "max health cannot fall below 0")
	sheet.clear_modifiers()
	sheet.add_modifier(_mod(StatModifier.Kind.FLAT, StatModifier.Scope.ONE_STAT, StatBlock.Stat.MOVEMENT_SPEED, -100.0))
	_near(sheet.final_value(StatBlock.Stat.MOVEMENT_SPEED), 0.0, "movement speed cannot fall below 0")
	sheet.clear_modifiers()
	sheet.add_modifier(_mod(StatModifier.Kind.FLAT, StatModifier.Scope.ONE_STAT, StatBlock.Stat.CRITICAL_DAMAGE_MULTIPLIER, -10.0))
	_near(sheet.final_value(StatBlock.Stat.CRITICAL_DAMAGE_MULTIPLIER), 0.0, "critical damage multiplier cannot fall below 0")


func _test_hud_display_format() -> void:
	var sheet := _sheet(10.0)
	_near(sheet.base_value(StatBlock.Stat.MELEE_DAMAGE), 10.0, "base_value exposes the unmodded base")
	_near(sheet.modifier_delta(StatBlock.Stat.MELEE_DAMAGE), 0.0, "no modifiers means zero delta")
	if StatIcons.format_value(sheet, StatBlock.Stat.MELEE_DAMAGE) != "10":
		_failures.append("plain base displays without parentheses")
	sheet.add_modifier(_mod(StatModifier.Kind.FLAT, StatModifier.Scope.ONE_STAT, StatBlock.Stat.MELEE_DAMAGE, 5.0))
	sheet.add_modifier(_mod(StatModifier.Kind.PERCENT, StatModifier.Scope.ONE_STAT, StatBlock.Stat.MELEE_DAMAGE, 0.20))
	sheet.add_modifier(_mod(StatModifier.Kind.PERCENT, StatModifier.Scope.ALL_DAMAGE, StatBlock.Stat.MELEE_DAMAGE, 0.10))
	_near(sheet.modifier_delta(StatBlock.Stat.MELEE_DAMAGE), 9.5, "delta is final minus base")
	## Final 19.5 vs base 10 → green final value (no parenthetical delta).
	var shown := StatIcons.format_value(sheet, StatBlock.Stat.MELEE_DAMAGE)
	if shown != "[color=#6fdf8a]19.5[/color]":
		_failures.append("positive final HUD format (got %s)" % shown)
	var lower := StatSheet.new()
	var block := StatBlock.new()
	block.melee_damage = 10.0
	lower.set_base(block)
	lower.add_modifier(_mod(StatModifier.Kind.FLAT, StatModifier.Scope.ONE_STAT, StatBlock.Stat.MELEE_DAMAGE, -4.0))
	var negative := StatIcons.format_value(lower, StatBlock.Stat.MELEE_DAMAGE)
	if negative != "[color=#f07178]6[/color]":
		_failures.append("negative final HUD format (got %s)" % negative)


func _test_hunter_survivability_balance() -> void:
	_near(
		HUNTER_CONFIG.base_stats.health_regeneration,
		6.0,
		"Hunter regenerates 6 HP per second (doubled in WP-39)"
	)
	_near(
		HUNTER_CONFIG.regen_delay_after_damage,
		3.0,
		"Hunter regeneration resumes 3 seconds after damage"
	)
	## WP-32 H-4 / R-5: 160 HP base, fixed growth per level instead of random cards.
	_near(HUNTER_CONFIG.base_stats.max_health, 160.0, "Hunter starts with 160 HP")
	_near(HUNTER_CONFIG.health_per_level, 22.0, "Hunter gains 22 HP per level")
	_near(HUNTER_CONFIG.melee_damage_per_level, 1.8, "Hunter gains 1.8 damage per level")
	_near(HUNTER_CONFIG.regen_per_level, 0.5, "Hunter gains 0.5 regeneration per level")
	_near(HUNTER_CONFIG.sanctuary_regen_multiplier, 10.0, "Hunter regenerates 10x in the shop sanctuary")
	_near(HUNTER_CONFIG.base_stats.luck, 0.0, "Luck is no longer granted (no random cards)")


## Every Hunter skill in the pool has an icon for its card and skill slot.
func _test_hunter_reward_icons() -> void:
	for index in HunterSkills.count():
		var skill := HunterSkills.def(index)
		if SkillIcons.icon_for(skill.id) == null:
			_failures.append("Hunter skill %s has an icon" % skill.display_name)


## WP-32 H-15 / H-23: items have levels priced by their level_costs table; refund = price of the last level.
## The formula fallback (round(cost * cost_growth^level), WP-23) stays for items without a table.
func _test_shop_price_scaling() -> void:
	var entry := ShopCatalog.item_by_id("shop_armor")
	var table: PackedFloat64Array = entry.get("level_costs", PackedFloat64Array())
	var top := ShopCatalog.max_level_of(entry)
	_check_true(table.size() == top, "Armor has a price for every level")
	for level in table.size():
		_near(ShopCatalog.cost_for(entry, level), table[level], "level %d costs its table price" % (level + 1))
	_near(ShopCatalog.cost_for(entry, 99), table[table.size() - 1], "a level past the table keeps the top price")
	_check_true(not ShopCatalog.is_max_level(entry, top - 1), "the level before the top can still be raised")
	_check_true(ShopCatalog.is_max_level(entry, top), "the last level is the top")
	var legacy := {"id": "legacy", "cost": 35.0, "cost_growth": 1.35}
	_near(ShopCatalog.cost_for(legacy, 2), 64.0, "an item without a table keeps round(35 * 1.35^2)")
	_check_true(not ShopCatalog.is_max_level(legacy, 99), "an item without max_level has no top")
	var inventory := PackedStringArray(["shop_armor", "shop_blade", "shop_armor"])
	if ShopCatalog.level_of(inventory, "shop_armor") != 2:
		_failures.append("level_of counts owned copies of an item")
	if ShopCatalog.level_of(inventory, "shop_boots") != 0:
		_failures.append("level_of is 0 for an item not owned")
	var paid := ShopCatalog.cost_for(entry, ShopCatalog.level_of(inventory, "shop_armor"))
	inventory.append("shop_armor")
	_near(
		ShopCatalog.refund_for(entry, ShopCatalog.level_of(inventory, "shop_armor")),
		paid,
		"selling refunds exactly the price paid for the last level"
	)
	_near(ShopCatalog.refund_for(entry, 0), 0.0, "nothing to refund at level 0")
	## Two-stat items give one modifier per bonus.
	var blood := ShopCatalog.make_modifiers(ShopCatalog.item_by_id("shop_bloodthirst"))
	_check_true(blood.size() == 2, "Bloodthirst adds two modifiers per level")
	if blood.size() == 2:
		_check_true(blood[0].stat == StatBlock.Stat.LIFESTEAL_CHANCE and blood[0].value > 0.0,
			"Bloodthirst: lifesteal chance")
		_check_true(blood[1].stat == StatBlock.Stat.LIFESTEAL_AMOUNT and blood[1].value > 0.0,
			"Bloodthirst: lifesteal amount")
	_check_text(ShopCatalog.format_total(ShopCatalog.item_by_id("shop_siege_hammer"), 2),
		"+%d%% Damage vs Structures" % roundi(100.0 * float(ShopCatalog.total_bonuses(ShopCatalog.item_by_id("shop_siege_hammer"), 2)[0].value)), "two Siege Hammer levels add up")


func _check_true(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


## WP-22: one formatter shared by every card (shop items and, formerly, level-up rewards).
func _test_shared_bonus_format() -> void:
	_check_text(StatIcons.format_bonus(StatBlock.Stat.DEFENSE, 12.0, false), "+12 Defense", "flat bonus")
	_check_text(StatIcons.format_bonus(StatBlock.Stat.MELEE_DAMAGE, 0.08, true), "+8% Damage", "percent bonus")
	_check_text(StatIcons.format_amount(StatBlock.Stat.CRITICAL_CHANCE, 0.03, false), "+3%", "chance amount")
	_check_text(
		StatIcons.format_range(StatBlock.Stat.DEFENSE, Vector2(2.0, 5.0), false), "(2 – 5)", "flat range"
	)
	_check_text(
		ShopCatalog.format_bonus(ShopCatalog.item_by_id("shop_blade")),
		StatIcons.format_bonus(StatBlock.Stat.MELEE_DAMAGE, float(ShopCatalog.item_by_id("shop_blade").value), true),
		"shop items use the shared bonus format"
	)


func _check_text(actual: String, expected: String, message: String) -> void:
	if actual != expected:
		_failures.append("%s (got %s, expected %s)" % [message, actual, expected])


func _sheet(melee_damage: float) -> StatSheet:
	var block := StatBlock.new()
	block.melee_damage = melee_damage
	var sheet := StatSheet.new()
	sheet.set_base(block)
	return sheet


func _mod(kind: StatModifier.Kind, scope: StatModifier.Scope, stat: StatBlock.Stat, value: float) -> StatModifier:
	var modifier := StatModifier.new()
	modifier.kind = kind
	modifier.scope = scope
	modifier.stat = stat
	modifier.value = value
	return modifier


func _near(actual: float, expected: float, message: String) -> void:
	if not is_equal_approx(actual, expected):
		_failures.append("%s (got %s, expected %s)" % [message, actual, expected])
		print("failed: %s" % _failures[_failures.size() - 1])

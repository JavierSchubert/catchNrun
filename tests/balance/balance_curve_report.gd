extends Node
## Balance REPORT, not a gate: WP-33 design goals checked on the real balance data
## (docs/progression_rework.README.md §8). Balance is tuned in the sandbox, so a missed goal is
## information for the designer, never a failed test: the scene always exits 0 and is not
## named *_test.tscn, so the test runners skip it. Run it by hand after a balance change:
##   A-1  Crystal Mine payback rises with every level.
##   E-1  (2026-12-02) a Runner who puts ~30 % of his income into other buildings maxes the
##        Mine after 15–20 min; spending everything on the Mine still takes >= 12 min.
##   E-2  (2026-12-02) Wall / Tower / Heal Tower stop at Lv 12, cost x1.35 per level, and
##        Lv 12 is reachable: its total cost is at most two minutes of a max-level Mine.
##   M-1  A Runner who splits his income between Mine and the rest can dig Minerals after 5–10 min,
##        and the Minerals for one Tower at Lv 12 take at most two minutes of digging.
##   A-3  A fresh Hunter under one Lv 1 Tower lives >= 12 s; a fresh Hunter who keeps
##        attacking a Lv 1 Wall covered by a Lv 1 Tower dies before he has broken through
##        and destroyed the Tower.
##   X-1  (2026-12-26) every Extractor tier earns its price back later than the tier before, and
##        never in less than four minutes: the Mine comes first.
##   H-1  (2026-12-27) a Hunter who hits something a third of the time buys his first shop level
##        within 3 min, has filled every slot after 10 min, and not everything after 30 min.
##   H-2  (2026-12-27) Swift Claws alone give 5x attack speed at their top level, about 10x with
##        Frenzy.
## A-3 is a deterministic time step simulation (no crits, no randomness) fed from
## balance/units/hunter.tres and balance/buildings/{wall,tower}.tres. The numbers are printed so
## a balance change is visible in the log.
##   godot --headless --path . res://tests/balance/balance_curve_report.tscn

const HUNTER_CONFIG: RoleConfig = preload("res://balance/units/hunter.tres")
const MINE_DEF: BuildingDef = preload("res://balance/buildings/crystal_mine.tres")
const WALL_DEF: BuildingDef = preload("res://balance/buildings/wall.tres")
const TOWER_DEF: BuildingDef = preload("res://balance/buildings/tower.tres")
const HEAL_DEF: BuildingDef = preload("res://balance/buildings/heal_tower.tres")
const EXTRACTOR_DEF: BuildingDef = preload("res://balance/buildings/crystal_extractor.tres")
const ECONOMY: EconomyConfig = preload("res://balance/rules/economy.tres")
const STEP := 0.01
const MAX_SECONDS := 120.0
## Share of what the Runner puts into defences that the Hunter destroys over a match (H-1).
const LOST_SHARE := 0.6
const MIN_SURVIVAL := 12.0

var _failures: PackedStringArray = PackedStringArray()


func _ready() -> void:
	_test_mine_payback_rises()
	_test_curves_follow_the_spec()
	_test_mine_takes_15_to_20_minutes()
	_test_structures_stop_at_12()
	_test_minerals_arrive_in_midgame()
	_test_early_tower_vs_hunter()
	_test_extractors()
	_test_hunter_income_vs_shop()
	_test_late_attack_speed()
	if _failures.is_empty():
		print("REPORT: balance curve meets every design goal")
	else:
		print("REPORT: %d design goal(s) missed by the current balance" % _failures.size())
		for failure in _failures:
			print(" ~ %s" % failure)
	get_tree().quit(0)


## A-1: every Mine level earns back its own cost more slowly than the one before.
func _test_mine_payback_rises() -> void:
	var previous := 0.0
	var line: PackedStringArray = []
	for level in range(2, MINE_DEF.max_level + 1):
		var payback := MINE_DEF.mine_payback_seconds(level)
		line.append("Lv%d %.0fs" % [level, payback])
		_check(payback > previous, "A-1: mine payback rises into Lv %d (%.1f s after %.1f s)" % [level, payback, previous])
		previous = payback
	print("[balance] mine payback: %s" % ", ".join(line))
	_check(MINE_DEF.mine_payback_seconds(2) >= 55.0, "Lv 2 pays back in about a minute")
	_check(MINE_DEF.mine_payback_seconds(MINE_DEF.max_level) <= 420.0, "the last level still pays back within 7 min")


## R-1 … R-4 growth factors the curves were built from.
func _test_curves_follow_the_spec() -> void:
	## Crystal numbers x10 since 2026-12-02 (bigger numbers for both sides).
	_near(MINE_DEF.mine_output_for_level(MINE_DEF.max_level) / MINE_DEF.mine_interval, 270.0,
		"R-1: a max-level Mine yields 270 Crystals per second")
	for level in range(2, WALL_DEF.max_level + 1):
		## The toughness on top of it follows the Hunter's shop (2026-12-27), see H-1.
		_near(_worth(WALL_DEF, level) / _worth(WALL_DEF, level - 1), 1.25,
			"R-2: what a Wall is worth in HP grows x1.25 into Lv %d" % level, 0.06)
	_near(TOWER_DEF.tower_damage_multiplier(2), 1.3, "R-3: tower damage +30 % per level")


func _worth(def: BuildingDef, level: int) -> float:
	return def.hp_for_level(level) / def.toughness_for_level(level)


## E-1: greedy timeline. The Runner starts with runner_starting_crystals, builds a Lv 1 Mine and
## upgrades it as soon as the share of income left for the Mine covers the next level (build
## times ignored, so the real game is a bit slower).
func _test_mine_takes_15_to_20_minutes() -> void:
	var all_in := _mine_max_minutes(0.0)
	var mixed := _mine_max_minutes(0.3)
	print("[balance] E-1 Mine Lv %d after %.1f min (all income) / %.1f min (30 %% elsewhere)" % [
		MINE_DEF.max_level, all_in, mixed
	])
	_check(all_in >= 12.0, "E-1: even all-in the Mine is not maxed before 12 min (%.1f)" % all_in)
	_check(mixed >= 15.0 and mixed <= 20.0, "E-1: with 30 %% spent elsewhere the Mine maxes after 15–20 min (%.1f)" % mixed)


func _mine_max_minutes(share_elsewhere: float) -> float:
	var crystals := ECONOMY.runner_starting_crystals - MINE_DEF.cost_for_level(1)
	var level := 1
	var seconds := 0.0
	while level < MINE_DEF.max_level:
		var rate := MINE_DEF.mine_output_for_level(level) / MINE_DEF.mine_interval * (1.0 - share_elsewhere)
		var need := MINE_DEF.cost_for_level(level + 1) - crystals
		var wait := maxf(need / rate, 0.0)
		seconds += wait
		crystals += rate * wait - MINE_DEF.cost_for_level(level + 1)
		level += 1
	return seconds / 60.0


## E-2: flatter structure curves with a reachable top level.
func _test_structures_stop_at_12() -> void:
	var top_income := MINE_DEF.mine_output_for_level(MINE_DEF.max_level) / MINE_DEF.mine_interval
	for def in [WALL_DEF, TOWER_DEF, HEAL_DEF]:
		var building := def as BuildingDef
		_eq(building.max_level, 12, "E-2: %s stops at Lv 12" % building.id)
		var total := 0.0
		for level in range(1, building.max_level + 1):
			total += building.cost_for_level(level)
			if level >= 2:
				_near(building.cost_for_level(level) / building.cost_for_level(level - 1), 1.35,
					"E-2: %s cost x1.35 into Lv %d" % [building.id, level], 0.05)
		print("[balance] E-2 %s Lv 1 → %d costs %.0f in total (%.0f s of a max Mine)" % [
			building.id, building.max_level, total, total / top_income
		])
		_check(total <= top_income * 120.0, "E-2: %s Lv 12 costs at most two minutes of a max Mine" % building.id)


## M-1: half the income goes to the Mine (as in E-1), half is saved for the Research Center and the
## cheapest research up to Mineral Mining. Walls and Towers come on top, so the real game is later.
func _test_minerals_arrive_in_midgame() -> void:
	var mining := ResearchCatalog.get_def(ResearchCatalog.MINERAL_MINING)
	var center := load("res://balance/buildings/research_center.tres") as BuildingDef
	var first_levels: Array[float] = []
	for def in ResearchCatalog.all():
		if def.tier == 1 and def.id != mining.id:
			first_levels.append(def.cost_for_level(1))
	first_levels.sort()
	var price := center.cost_for_level(1) + mining.cost_for_level(1)
	for i in mining.requires_total:
		price += first_levels[i]
	var level := 1
	var mine_share := ECONOMY.runner_starting_crystals - MINE_DEF.cost_for_level(1)
	var saved := 0.0
	var seconds := 0.0
	while saved < price:
		var income := MINE_DEF.mine_output_for_level(level) / MINE_DEF.mine_interval * 0.5
		seconds += 1.0
		saved += income
		mine_share += income
		if level < MINE_DEF.max_level and mine_share >= MINE_DEF.cost_for_level(level + 1):
			mine_share -= MINE_DEF.cost_for_level(level + 1)
			level += 1
	## The last payment starts Mineral Mining itself; digging waits for it to finish.
	var minutes := (seconds + mining.seconds_for_level(1)) / 60.0
	var minerals := 0.0
	for next in range(2, TOWER_DEF.max_level + 1):
		minerals += TOWER_DEF.minerals_for_level(next)
	var digging := ceilf(minerals / mining.value(1)) * ECONOMY.mineral_dig_seconds
	print("[balance] M-1 Mineral Mining after %.1f min (Mine Lv %d); a Lv %d Tower needs %.0f Minerals = %.0f s of digging" % [
		minutes, level, TOWER_DEF.max_level, minerals, digging
	])
	_check(minutes >= 5.0 and minutes <= 10.0, "M-1: digging starts after 5–10 min (%.1f)" % minutes)
	_check(digging <= 120.0, "M-1: one Lv 12 Tower takes at most 2 min of digging (%.0f s)" % digging)


## X-1, and when a Runner who puts 70 % of his income into the best payback owns which Extractor.
func _test_extractors() -> void:
	var previous := 240.0
	for tier in range(1, EXTRACTOR_DEF.max_level + 1):
		var payback := EXTRACTOR_DEF.extractor_payback_seconds(tier)
		print("[balance] X-1 Extractor tier %d: +%.0f / %.0f s for %.0f, back after %.0f s" % [
			tier, EXTRACTOR_DEF.income_for_level(tier), EXTRACTOR_DEF.extractor_interval, EXTRACTOR_DEF.cost_for_level(tier), payback
		])
		_check(payback > previous, "X-1: tier %d pays back later than the one before (%.0f s)" % [tier, payback])
		previous = payback
	var research := ResearchCatalog.get_def(ResearchCatalog.CRYSTAL_EXTRACTORS)
	var bank := ECONOMY.runner_starting_crystals - MINE_DEF.cost_for_level(1)
	var mine := 1
	var tiers: Array[int] = []
	var line: PackedStringArray = []
	for second in range(1, 40 * 60 + 1):
		var income := MINE_DEF.income_for_level(mine) / MINE_DEF.mine_interval
		for tier in tiers:
			income += EXTRACTOR_DEF.income_for_level(tier) / EXTRACTOR_DEF.extractor_interval
		bank += income * 0.7
		var best := tiers.max() as int if not tiers.is_empty() else 0
		if mine < MINE_DEF.max_level and (mine < 8 or MINE_DEF.mine_payback_seconds(mine + 1) < 330.0 or best >= 2):
			if bank >= MINE_DEF.cost_for_level(mine + 1):
				bank -= MINE_DEF.cost_for_level(mine + 1)
				mine += 1
		elif best < EXTRACTOR_DEF.max_level:
			if bank >= EXTRACTOR_DEF.cost_for_level(best + 1) + research.cost_for_level(best + 1):
				bank -= EXTRACTOR_DEF.cost_for_level(best + 1) + research.cost_for_level(best + 1)
				if tiers.size() >= EXTRACTOR_DEF.extractor_limit:
					tiers.erase(tiers.min())
				tiers.append(best + 1)
				line.append("tier %d %.0f min" % [best + 1, second / 60.0])
		if second % 600 == 0:
			line.append("[%d min: %.0f/s]" % [second / 60, income])
	print("[balance] X-1 first Extractor of each tier (greedy, 30 %% spent elsewhere): %s" % ", ".join(line))


## H-1: a Hunter against one Runner who spends 30 % of his income on eight Walls and three Towers.
## He starts after a minute, hits `uptime` of the time, destroys what he hits (every fourth a
## Tower), and always buys the cheapest next shop level.
func _test_hunter_income_vs_shop() -> void:
	var slots := ShopCatalog.slots_for_role(RoleConfig.Role.HUNTER)
	for uptime in [0.35, 0.5]:
		var run := _hunter_run(uptime)
		for minute in [5, 10, 15, 20, 25, 30]:
			print("[balance] H-1 Hunter, %d %% hitting, %d min: %.0f earned, %d/%d levels in %d slots, %.1f swings/s, own Wall level falls in %.1f s" % [
				int(uptime * 100.0), minute, run.earned[minute], run.levels[minute], _full_inventory_levels(),
				run.slots[minute], run.swings[minute], run.wall_seconds[minute]])
		print("[balance] H-1 %.0f %% of it bounty" % (run.bounty_share * 100.0))
		if uptime > 0.4:
			continue
		_check(run.levels[3] >= 1, "H-1: the first shop level within 3 min")
		_check(run.slots[10] == slots, "H-1: every slot holds an item after 10 min (%d)" % run.slots[10])
		_check(run.levels[30] < _full_inventory_levels(), "H-1: something is left to buy after 30 min")


## H-2: how fast the late Hunter swings: Swift Claws at the top, and with Frenzy on top of it.
func _test_late_attack_speed() -> void:
	var claws := ShopCatalog.item_by_id("shop_attack_speed")
	var inventory: PackedStringArray = []
	for level in ShopCatalog.max_level_of(claws):
		inventory.append("shop_attack_speed")
	var sheet := _hunter_sheet(inventory, XpProgress.max_level())
	var bought := sheet.final_value(StatBlock.Stat.ATTACK_SPEED) / HUNTER_CONFIG.base_stats.attack_speed
	var frenzy := HunterSkills.def(HunterSkills.Index.FRENZY)
	var frenzied := bought + frenzy.value_at(frenzy.max_rank)
	print("[balance] H-2 attack speed at the end: x%.1f bought, x%.1f with Frenzy" % [bought, frenzied])
	_check(bought >= 5.0 and frenzied <= 12.0, "H-2: 5x to 10x attack speed at the end (x%.1f, x%.1f)" % [bought, frenzied])


## Levels a full inventory can hold.
func _full_inventory_levels() -> int:
	var tops: Array[int] = []
	for item in ShopCatalog.items_for_role(RoleConfig.Role.HUNTER):
		tops.append(ShopCatalog.max_level_of(item))
	tops.sort()
	tops.reverse()
	return tops.slice(0, ShopCatalog.slots_for_role(RoleConfig.Role.HUNTER)).reduce(func(a: int, b: int) -> int: return a + b, 0)


func _hunter_run(uptime: float) -> Dictionary:
	var items := ShopCatalog.items_for_role(RoleConfig.Role.HUNTER)
	var inventory: PackedStringArray = []
	var run := {"earned": {}, "levels": {}, "slots": {}, "wall_seconds": {}, "swings": {}, "bounty_share": 0.0}
	var bank := 0.0
	var mine_level := 1
	var elsewhere := 0.0
	var purse := 0.0
	var earned := 0.0
	var bounty := 0.0
	var kills := 0
	var lost := 0.0
	var hp := 0.0
	var target: BuildingDef
	var level := 1
	var hunter_level := 1
	var xp := 0.0
	for second in range(1, 30 * 60 + 1):
		var income := MINE_DEF.income_for_level(mine_level) / MINE_DEF.mine_interval
		bank += income * 0.7
		elsewhere += income * 0.3
		if mine_level < MINE_DEF.max_level and bank >= MINE_DEF.cost_for_level(mine_level + 1):
			bank -= MINE_DEF.cost_for_level(mine_level + 1)
			mine_level += 1
		while level < WALL_DEF.max_level and 8.0 * _total_cost(WALL_DEF, level + 1) + 3.0 * _total_cost(TOWER_DEF, level + 1) < elsewhere + 1200.0:
			level += 1
		var sheet := _hunter_sheet(inventory, hunter_level)
		var dps := _structure_dps(sheet)
		var reward := 0.0
		if second > 60:
			## The Runner can only lose what he built: with nothing left to destroy the Hunter hits
			## something that is being repaired as fast as he hits it.
			var left := dps * uptime
			var worth := 0.0
			while left > 0.0:
				if hp <= 0.0:
					target = TOWER_DEF if (kills + 1) % 4 == 0 else WALL_DEF
					if lost + _total_cost(target, level) > LOST_SHARE * (elsewhere + 1200.0):
						worth += minf(left / target.toughness_for_level(level), RepairSkill.DEF.value_per_second * uptime)
						break
					kills += 1
					hp = target.hp_for_level(level)
				var dealt := minf(left, hp)
				hp -= dealt
				left -= dealt
				worth += dealt / target.toughness_for_level(level)
				if hp <= 0.0:
					lost += _total_cost(target, level)
					reward += ECONOMY.hunter_structure_bounty_base + ECONOMY.hunter_structure_bounty_share * _total_cost(target, level)
			var paid := worth * ECONOMY.hunter_crystals_per_damage + reward
			bounty += reward
			var gained := XpProgress.apply_gain(hunter_level, xp, XpProgress.xp_for_damage(worth, true))
			hunter_level = gained.level
			xp = gained.xp
			purse += paid
			earned += paid
		var pick := HunterBotBrain.next_purchase(items, inventory, purse)
		if not pick.is_empty():
			purse -= ShopCatalog.cost_for(ShopCatalog.item_by_id(pick), ShopCatalog.level_of(inventory, pick))
			inventory.append(pick)
		if second % 60 == 0:
			run.earned[second / 60] = earned
			run.levels[second / 60] = inventory.size()
			run.slots[second / 60] = ShopCatalog.slot_items(inventory).size()
			run.wall_seconds[second / 60] = WALL_DEF.hp_for_level(level) / dps
			run.swings[second / 60] = sheet.final_value(StatBlock.Stat.ATTACK_SPEED)
	run.bounty_share = bounty / maxf(earned, 1.0)
	return run


func _hunter_sheet(inventory: PackedStringArray, hunter_level: int) -> StatSheet:
	var sheet := StatSheet.new()
	sheet.set_base(HUNTER_CONFIG.base_stats)
	var growth := StatModifier.new()
	growth.kind = StatModifier.Kind.FLAT
	growth.stat = StatBlock.Stat.MELEE_DAMAGE
	growth.value = HUNTER_CONFIG.melee_damage_per_level * (hunter_level - 1)
	sheet.add_modifier(growth)
	for id in ShopCatalog.slot_items(inventory):
		for owned in ShopCatalog.level_of(inventory, id):
			for modifier in ShopCatalog.make_modifiers(ShopCatalog.item_by_id(id), owned):
				sheet.add_modifier(modifier)
	return sheet


## Average damage per second against a structure, crits included.
func _structure_dps(sheet: StatSheet) -> float:
	var crit := clampf(sheet.final_value(StatBlock.Stat.CRITICAL_CHANCE), 0.0, 1.0)
	return sheet.final_value(StatBlock.Stat.MELEE_DAMAGE) * sheet.final_value(StatBlock.Stat.ATTACK_SPEED) \
		* (1.0 + sheet.final_value(StatBlock.Stat.STRUCTURE_DAMAGE)) \
		* (1.0 + crit * (sheet.final_value(StatBlock.Stat.CRITICAL_DAMAGE_MULTIPLIER) - 1.0))


func _total_cost(def: BuildingDef, level: int) -> float:
	var total := 0.0
	for i in range(1, level + 1):
		total += def.cost_for_level(i)
	return total


## A-3: deterministic duel. The Tower fires the moment the Hunter is in range, then every
## 1 / attack_speed; the Hunter swings at the Wall, then at the Tower, every 1 / attack_speed.
func _test_early_tower_vs_hunter() -> void:
	var hunter_hp := HUNTER_CONFIG.base_stats.max_health
	var hunter_damage := HUNTER_CONFIG.base_stats.melee_damage
	var hunter_interval := 1.0 / HUNTER_CONFIG.base_stats.attack_speed
	var hunter_defense := HUNTER_CONFIG.base_stats.defense
	var tower_base := TOWER_DEF.tower_base_stats
	var shot := CombatDamage.apply_defense(
		tower_base.ranged_damage * TOWER_DEF.tower_damage_multiplier(1), hunter_defense
	)
	var tower_interval := 1.0 / tower_base.attack_speed

	## Scenario 1: the Hunter only stands under the Tower.
	var survival := _time_to_kill(hunter_hp, shot, tower_interval)
	print("[balance] A-3 fresh Hunter (%.0f HP) under a Lv 1 Tower (%.1f per shot): dies after %.1f s" % [
		hunter_hp, shot, survival
	])
	_check(survival >= MIN_SURVIVAL, "A-3: a fresh Hunter lives >= %.0f s under one Lv 1 Tower (%.1f s)" % [
		MIN_SURVIVAL, survival
	])

	## Scenario 2: he keeps attacking the Lv 1 Wall, then the Tower behind it.
	var wall_hp := WALL_DEF.hp_for_level(1)
	var tower_hp := TOWER_DEF.hp_for_level(1)
	var break_through := _time_to_destroy(wall_hp, hunter_damage, hunter_interval)
	var finish := _time_to_destroy(wall_hp + tower_hp, hunter_damage, hunter_interval)
	print("[balance] A-3 Hunter breaks the Lv 1 Wall after %.1f s, would destroy the Tower after %.1f s" % [
		break_through, finish
	])
	_check(survival < finish,
		"A-3: the Hunter dies (%.1f s) before he has broken through and destroyed the Tower (%.1f s)" % [
			survival, finish
		])


## Seconds until `hp` drops to 0 under `damage` every `interval`, first hit at t = 0.
## Regeneration needs regen_delay_after_damage seconds without a hit, which a Tower that fires
## at least that often never allows — it is still simulated for slower towers.
func _time_to_kill(hp: float, damage: float, interval: float) -> float:
	var regen := HUNTER_CONFIG.base_stats.health_regeneration
	var delay := HUNTER_CONFIG.regen_delay_after_damage
	var t := 0.0
	var next_shot := 0.0
	var since_hit := 0.0
	while t <= MAX_SECONDS:
		if t >= next_shot - 0.0001:
			hp -= damage
			since_hit = 0.0
			next_shot += interval
			if hp <= 0.0:
				return t
		if since_hit >= delay:
			hp = minf(hp + regen * STEP, HUNTER_CONFIG.base_stats.max_health)
		since_hit += STEP
		t += STEP
	return INF


## Seconds of swinging until `hp` of structure is gone, first swing at t = 0 (no regen).
func _time_to_destroy(hp: float, damage: float, interval: float) -> float:
	if damage <= 0.0:
		return INF
	var swings := ceili(hp / damage)
	return float(swings - 1) * interval


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _eq(actual: Variant, expected: Variant, message: String) -> void:
	if actual != expected:
		_failures.append("%s (got %s expected %s)" % [message, actual, expected])


func _near(actual: float, expected: float, message: String, eps := 0.01) -> void:
	if absf(actual - expected) > eps:
		_failures.append("%s (got %s expected %s)" % [message, actual, expected])

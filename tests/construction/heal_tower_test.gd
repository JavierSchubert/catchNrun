extends Node2D
## Headless checks for WP-24: the Heal Tower kind / def / scene wiring, the host pulse
## `_tick_heal` (every heal interval, heals own, finished, damaged Walls in range by the heal
## amount through Building.repair()) and the HealPath picks (AMOUNT / FREQUENCY), which are
## the only thing that changes the heal — a level-up alone does not.
##   godot --headless --path . res://tests/construction/heal_tower_test.tscn

const BUILDING_SCENE := preload("res://src/buildings/building.tscn")
const WALL_SCENE := preload("res://src/buildings/wall.tscn")
const TOWER_SCENE := preload("res://src/buildings/tower.tscn")
const HEAL_TOWER_SCENE := preload("res://src/buildings/heal_tower.tscn")
const MINE_SCENE := preload("res://src/buildings/crystal_mine.tscn")

const OWNER_PEER_ID := 1
const OTHER_PEER_ID := 2

var _failures: PackedStringArray = PackedStringArray()


func _ready() -> void:
	GameManager.prepare_game_test()
	_test_kind_is_appended()
	_test_def_and_wiring()
	_test_heals_damaged_own_wall_in_range()
	_test_ignores_foreign_wall()
	_test_ignores_out_of_range_wall()
	_test_ignores_wall_under_construction()
	_test_ignores_full_wall_and_other_kinds()
	_test_never_restores_the_shield()
	_test_unfinished_heal_tower_does_not_heal()
	_test_upgrading_heal_tower_keeps_healing()
	_test_pulse_timing()
	_test_level_alone_does_not_change_heal()
	_test_amount_pick()
	_test_frequency_pick()
	_test_picks_sum_not_compound()
	_test_upgrade_requires_a_heal_pick()
	_test_heal_towers_stack()
	_test_legacy_building_in_range_is_ignored()
	_test_heals_one_wall_per_pulse()
	_test_extra_targets_unlock_by_level()
	_test_heal_radius_ring()
	_test_heal_focus()
	_test_heal_focus_host_validation()
	if _failures.is_empty():
		print("PASS: heal tower")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _test_kind_is_appended() -> void:
	## Append-only: the stored ints of the old kinds must never move.
	_check(int(BuildingDef.Kind.WALL) == 0, "WALL stays 0")
	_check(int(BuildingDef.Kind.TOWER) == 1, "TOWER stays 1")
	_check(int(BuildingDef.Kind.CRYSTAL_MINE) == 2, "CRYSTAL_MINE stays 2")
	_check(int(BuildingDef.Kind.HEAL_TOWER) == 3, "HEAL_TOWER is appended as 3")


func _test_def_and_wiring() -> void:
	var def := ConstructionManager.def_for("heal_tower")
	_check(def != null, "heal_tower has a def")
	if def == null:
		return
	_check(def == ConstructionManager.HEAL_TOWER_DEF, "def_for returns the preloaded def")
	_check(ConstructionManager.scene_for("heal_tower") == ConstructionManager.HEAL_TOWER_SCENE, "heal_tower has a scene")
	_check(def.kind == BuildingDef.Kind.HEAL_TOWER, "heal tower def is kind HEAL_TOWER")
	_check(def.footprint == Vector2i(2, 2), "heal tower footprint is 2x2")
	_near(def.cost_for_level(1), 30.0, "heal tower costs 30 at level 1")
	_near(def.cost_growth, 1.8, "heal tower cost grows x1.8 like the others")
	_check(def.max_level == 20, "heal tower max level is 20")
	_near(def.heal_radius, 220.0, "heal tower radius is 220")
	_near(def.heal_amount, 6.0, "heal tower heals 6 HP per pulse")
	_near(def.heal_interval, 1.0, "heal tower pulses once per second (6 HP/s at Lv 1)")
	_near(def.heal_amount_per_pick, 0.2, "an Amount pick adds 20% of the base")
	_near(def.heal_frequency_per_pick, 0.2, "a Frequency pick adds 20% pulse rate")
	_near(def.heal_amount_for_picks(0), def.heal_amount, "no picks heal the base amount")
	_near(def.heal_interval_for_picks(0), def.heal_interval, "no picks keep the base interval")
	_check(int(BuildingDef.HealPath.AMOUNT) == 0 and int(BuildingDef.HealPath.FREQUENCY) == 1, "HealPath is AMOUNT, FREQUENCY")
	_check(BuildingDef.TowerPath.size() == 4, "TowerPath is untouched by the heal picks")
	_check(BuildingIcons.key_for_kind(BuildingDef.Kind.HEAL_TOWER) == "heal_tower", "icon key for HEAL_TOWER")
	_check(BuildingIcons.icon_for("heal_tower") != null, "heal tower has an icon")
	_check(BuildingIcons.icon_for_def(def, 20) != null, "heal tower has a max-level icon")
	var tower := _building(HEAL_TOWER_SCENE, "WiringHealTower", OWNER_PEER_ID, Vector2.ZERO)
	_check(not tower.is_tower(), "a heal tower is not a combat tower")
	_check(tower.is_heal_tower(), "is_heal_tower() is true for the heal tower")
	_check(tower.upgrade_requires_pick(), "a heal tower upgrade requires a pick")
	_check(tower.heal_picks.size() == BuildingDef.HealPath.size(), "one heal counter per HealPath")
	_near(tower.max_shield, 0.0, "a heal tower has no shield")
	tower.queue_free()


func _test_heals_damaged_own_wall_in_range() -> void:
	var tower := _heal_tower("HealA", OWNER_PEER_ID, Vector2.ZERO)
	var wall := _wall("WallA", OWNER_PEER_ID, Vector2(120, 0))
	wall.apply_damage(100.0)
	var before := wall.health.current
	_check(tower.heal_targets().has(wall), "a damaged own wall in range is a heal target")
	tower.server_tick(1.0)
	_near(wall.health.current, before + tower.def.heal_amount, "one pulse heals heal_amount")
	_near(wall.sync_current_health, wall.health.current, "the heal keeps the health shadow in sync")
	tower.server_tick(100.0)
	_near(wall.health.current, wall.max_health, "healing stops at max health")
	_check(not tower.heal_targets().has(wall), "a full wall is no longer a target")
	_free([tower, wall])


func _test_ignores_foreign_wall() -> void:
	var tower := _heal_tower("HealForeign", OWNER_PEER_ID, Vector2.ZERO)
	var wall := _wall("WallForeign", OTHER_PEER_ID, Vector2(60, 0))
	wall.apply_damage(100.0)
	var before := wall.health.current
	tower.server_tick(1.0)
	_near(wall.health.current, before, "another player's wall is not healed")
	_free([tower, wall])


func _test_ignores_out_of_range_wall() -> void:
	var tower := _heal_tower("HealFar", OWNER_PEER_ID, Vector2.ZERO)
	var wall := _wall("WallFar", OWNER_PEER_ID, Vector2(tower.def.heal_radius + 40.0, 0))
	wall.apply_damage(100.0)
	var before := wall.health.current
	tower.server_tick(1.0)
	_near(wall.health.current, before, "a wall outside heal_radius is not healed")
	_free([tower, wall])


func _test_ignores_wall_under_construction() -> void:
	var tower := _heal_tower("HealBuild", OWNER_PEER_ID, Vector2.ZERO)
	var wall := _wall("WallBuild", OWNER_PEER_ID, Vector2(60, 0))
	wall.apply_damage(100.0)
	wall.state = Building.State.UNDER_CONSTRUCTION
	var before := wall.health.current
	tower.server_tick(1.0)
	_near(wall.health.current, before, "a wall under its first construction is not healed")
	_free([tower, wall])


func _test_ignores_full_wall_and_other_kinds() -> void:
	var tower := _heal_tower("HealKinds", OWNER_PEER_ID, Vector2.ZERO)
	var full := _wall("WallFull", OWNER_PEER_ID, Vector2(60, 0))
	var combat := _building(TOWER_SCENE, "CombatTower", OWNER_PEER_ID, Vector2(-80, 0))
	combat.apply_damage(100.0)
	var combat_before := combat.health.current
	var other_heal := _heal_tower("HealOther", OWNER_PEER_ID, Vector2(0, 80))
	other_heal.apply_damage(100.0)
	var other_before := other_heal.health.current
	var mine := _building(MINE_SCENE, "HealedMine", OWNER_PEER_ID, Vector2(0, -90))
	mine.apply_damage(50.0)
	tower.apply_damage(100.0)
	var self_before := tower.health.current
	_check(not tower.heal_targets().has(full), "a full wall is not a target")
	_check(tower.heal_targets().has(combat), "a damaged own combat Tower is a heal target")
	_check(tower.heal_targets().has(other_heal), "a damaged own Heal Tower is a heal target")
	_check(tower.heal_targets().has(mine), "a damaged own Crystal Mine is a heal target")
	_check(not tower.heal_targets().has(tower), "a Heal Tower never heals itself")
	tower.level = 18 ## 3 targets per pulse: Tower, Heal Tower and Mine all get healed
	tower.server_tick(tower.current_heal_interval())
	_near(full.health.current, full.max_health, "a full wall stays at max health")
	_check(combat.health.current > combat_before, "the damaged combat Tower is healed")
	_check(other_heal.health.current > other_before, "the damaged other Heal Tower is healed")
	_check(mine.health.current > mine.max_health - 50.0, "the damaged Crystal Mine is healed")
	_near(tower.health.current, self_before, "the Heal Tower does not heal itself")
	_free([tower, full, combat, other_heal, mine])


func _test_never_restores_the_shield() -> void:
	var tower := _heal_tower("HealShield", OWNER_PEER_ID, Vector2.ZERO)
	var wall := _wall("WallShield", OWNER_PEER_ID, Vector2(60, 0))
	_level_to(wall, wall.def.shield_unlock_level)
	var shield_max := wall.max_shield
	_check(shield_max > 0.0, "a wall at the unlock level has a shield")
	wall.apply_damage(shield_max + 100.0)
	_near(wall.shield.current, 0.0, "the hit emptied the shield")
	var before := wall.health.current
	tower.server_tick(1.0)
	_near(wall.shield.current, 0.0, "the heal tower never restores the shield")
	_near(wall.health.current, before + tower.def.heal_amount, "the heal goes to HP only")
	_free([tower, wall])


func _test_unfinished_heal_tower_does_not_heal() -> void:
	var tower := _heal_tower("HealUnfinished", OWNER_PEER_ID, Vector2.ZERO)
	tower.state = Building.State.UNDER_CONSTRUCTION
	var wall := _wall("WallUnfinished", OWNER_PEER_ID, Vector2(60, 0))
	wall.apply_damage(100.0)
	var before := wall.health.current
	tower.server_tick(2.0)
	_near(wall.health.current, before, "a heal tower under construction does not heal")
	_free([tower, wall])


func _test_upgrading_heal_tower_keeps_healing() -> void:
	var tower := _heal_tower("HealUpgrading", OWNER_PEER_ID, Vector2.ZERO)
	tower.begin_upgrade()
	_check(tower.state == Building.State.UPGRADING, "begin_upgrade puts the heal tower into UPGRADING")
	var wall := _wall("WallUpgrading", OWNER_PEER_ID, Vector2(60, 0))
	wall.apply_damage(100.0)
	var before := wall.health.current
	tower.server_tick(1.0)
	_near(
		wall.health.current,
		before + tower.def.heal_amount,
		"an upgrading heal tower keeps pulsing with its current picks"
	)
	_free([tower, wall])


func _test_pulse_timing() -> void:
	var tower := _heal_tower("HealPulse", OWNER_PEER_ID, Vector2.ZERO)
	var wall := _wall("WallPulse", OWNER_PEER_ID, Vector2(60, 0))
	wall.apply_damage(200.0)
	var before := wall.health.current
	tower.server_tick(0.5)
	_near(wall.health.current, before, "no heal before the first pulse (half an interval)")
	tower.server_tick(0.49)
	_near(wall.health.current, before, "still no heal just before the interval")
	tower.server_tick(0.02)
	_near(wall.health.current, before + 6.0, "the first pulse heals 6 HP after one interval")
	tower.server_tick(0.9)
	_near(wall.health.current, before + 6.0, "no second pulse before the next interval")
	tower.server_tick(0.1)
	_near(wall.health.current, before + 12.0, "the second pulse lands one interval later")
	## Many frames add up to the same number of pulses as one big step.
	for i in 300:
		tower.server_tick(1.0 / 60.0)
	_near(wall.health.current, before + 42.0, "5 s of 60 fps frames give 5 more pulses", 0.05)
	_free([tower, wall])


func _test_level_alone_does_not_change_heal() -> void:
	var tower := _heal_tower("HealLevel", OWNER_PEER_ID, Vector2.ZERO)
	var hp_before := tower.max_health
	_level_to(tower, 3)
	_check(tower.level == 3, "the heal tower reached level 3")
	_check(tower.max_health > hp_before, "a level-up still raises heal tower HP")
	_near(tower.current_heal_amount(), tower.def.heal_amount, "a level-up without picks keeps the heal amount")
	_near(tower.current_heal_interval(), tower.def.heal_interval, "a level-up without picks keeps the interval")
	_free([tower])


func _test_amount_pick() -> void:
	var tower := _heal_tower("HealAmount", OWNER_PEER_ID, Vector2.ZERO)
	tower.begin_upgrade()
	tower.queue_heal_pick(BuildingDef.HealPath.AMOUNT)
	_check(tower.pending_heal_pick() == BuildingDef.HealPath.AMOUNT, "the Amount pick is queued")
	_near(tower.current_heal_amount(), 6.0, "a queued pick changes nothing mid-upgrade")
	tower._complete_construction()
	_check(tower.level == 2, "the pick upgrade completes to level 2")
	_check(tower.heal_pick_count(BuildingDef.HealPath.AMOUNT) == 1, "the Amount pick is recorded on completion")
	_check(tower.pending_heal_pick() == -1, "completion clears the queued heal pick")
	_near(tower.current_heal_amount(), 7.2, "one Amount pick heals 6 * 1.2 = 7.2 per pulse")
	_near(tower.current_heal_interval(), 1.0, "an Amount pick leaves the interval alone")
	var wall := _wall("WallAmount", OWNER_PEER_ID, Vector2(60, 0))
	wall.apply_damage(200.0)
	var before := wall.health.current
	tower.server_tick(1.0)
	_near(wall.health.current, before + 7.2, "the pulse heals the picked amount")
	_free([tower, wall])


func _test_frequency_pick() -> void:
	var tower := _heal_tower("HealFrequency", OWNER_PEER_ID, Vector2.ZERO)
	tower.begin_upgrade()
	tower.queue_heal_pick(BuildingDef.HealPath.FREQUENCY)
	tower._complete_construction()
	_check(tower.heal_pick_count(BuildingDef.HealPath.FREQUENCY) == 1, "the Frequency pick is recorded")
	_near(tower.current_heal_interval(), 1.0 / 1.2, "one Frequency pick pulses every 1 / 1.2 s", 0.0001)
	_near(tower.current_heal_amount(), 6.0, "a Frequency pick leaves the amount alone")
	var wall := _wall("WallFrequency", OWNER_PEER_ID, Vector2(60, 0))
	wall.apply_damage(200.0)
	var before := wall.health.current
	tower.server_tick(0.8)
	_near(wall.health.current, before, "no pulse at 0.8 s (< 0.833 s)")
	tower.server_tick(0.05)
	_near(wall.health.current, before + 6.0, "the faster pulse lands at 0.85 s")
	tower.server_tick(4.2)
	## 5.05 s total at 1.2 pulses / s = 6 pulses.
	_near(wall.health.current, before + 36.0, "~5 s give 6 pulses with one Frequency pick")
	_free([tower, wall])


func _test_picks_sum_not_compound() -> void:
	var def := ConstructionManager.HEAL_TOWER_DEF
	_near(def.heal_amount_for_picks(3), 6.0 * 1.6, "three Amount picks sum to +60%")
	_near(def.heal_interval_for_picks(5), 1.0 / 2.0, "five Frequency picks double the pulse rate", 0.0001)
	var tower := _heal_tower("HealApply", OWNER_PEER_ID, Vector2.ZERO)
	tower.apply_heal_pick(BuildingDef.HealPath.AMOUNT)
	tower.apply_heal_pick(BuildingDef.HealPath.FREQUENCY)
	tower.apply_heal_pick(BuildingDef.HealPath.FREQUENCY)
	_near(tower.current_heal_amount(), 7.2, "apply_heal_pick adds one Amount pick")
	_near(tower.current_heal_interval(), 1.0 / 1.4, "two Frequency picks: interval / 1.4", 0.0001)
	tower.apply_heal_pick(BuildingDef.HealPath.size())
	tower.apply_heal_pick(-1)
	_check(tower.heal_picks == PackedInt32Array([1, 2]), "out-of-range heal picks are ignored")
	var combat := _building(TOWER_SCENE, "HealPickOnTower", OWNER_PEER_ID, Vector2(400, 400))
	combat.queue_heal_pick(BuildingDef.HealPath.AMOUNT)
	_check(combat.pending_heal_pick() == -1 and combat.pending_tower_pick() == -1, "a combat tower never queues a heal pick")
	_free([tower, combat])


func _test_upgrade_requires_a_heal_pick() -> void:
	GameManager.prepare_game_test()
	GameManager.grant_crystals(OWNER_PEER_ID, 1000.0)
	var manager := get_tree().get_first_node_in_group("construction_manager") as ConstructionManager
	_check(manager != null, "the test scene provides a ConstructionManager")
	if manager == null:
		return
	var tower := HEAL_TOWER_SCENE.instantiate() as Building
	tower.name = "UpHeal"
	tower.owner_peer_id = OWNER_PEER_ID
	manager.buildings_root.add_child(tower)
	tower.state = Building.State.IDLE
	var cost := tower.next_upgrade_cost()
	var before := GameManager.crystals_for(OWNER_PEER_ID)

	manager._server_upgrade(OWNER_PEER_ID, "UpHeal", -1)
	_near(GameManager.crystals_for(OWNER_PEER_ID), before, "a heal upgrade with no pick spends no Crystals")
	_check(tower.state == Building.State.IDLE, "a heal upgrade with no pick does not start")
	manager.request_upgrade("UpHeal")
	_check(tower.state == Building.State.IDLE, "the single-argument request_upgrade is rejected for a heal tower")
	manager._server_upgrade(OWNER_PEER_ID, "UpHeal", BuildingDef.HealPath.size())
	_check(tower.state == Building.State.IDLE, "an out-of-range heal pick does not start an upgrade")
	_near(GameManager.crystals_for(OWNER_PEER_ID), before, "rejected heal upgrades spend nothing")

	manager._server_upgrade(OTHER_PEER_ID, "UpHeal", BuildingDef.HealPath.AMOUNT)
	_check(tower.state == Building.State.IDLE, "another peer cannot upgrade someone else's heal tower")
	_check(tower.pending_heal_pick() == -1, "another peer cannot queue a heal pick")

	manager.request_upgrade("UpHeal", BuildingDef.HealPath.FREQUENCY)
	_near(GameManager.crystals_for(OWNER_PEER_ID), before - cost, "a valid heal pick upgrade spends the cost")
	_check(tower.state == Building.State.UPGRADING, "a valid heal pick upgrade starts building")
	_check(tower.pending_heal_pick() == BuildingDef.HealPath.FREQUENCY, "the chosen heal path is queued")
	_check(tower.heal_pick_count(BuildingDef.HealPath.FREQUENCY) == 0, "a queued heal pick is not counted mid-upgrade")
	tower._complete_construction()
	_check(tower.level == 2, "the heal upgrade completes to level 2")
	_check(tower.heal_picks == PackedInt32Array([0, 1]), "completion records exactly the chosen heal pick")
	_check(tower.tower_picks == PackedInt32Array([0, 0, 0, 0]), "a heal pick never touches tower_picks")
	_free([tower])


func _test_heal_towers_stack() -> void:
	var first := _heal_tower("HealStackA", OWNER_PEER_ID, Vector2.ZERO)
	var second := _heal_tower("HealStackB", OWNER_PEER_ID, Vector2(0, 120))
	var wall := _wall("WallStack", OWNER_PEER_ID, Vector2(60, 60))
	wall.apply_damage(200.0)
	var before := wall.health.current
	first.server_tick(1.0)
	second.server_tick(1.0)
	_near(wall.health.current, before + first.def.heal_amount * 2.0, "two heal towers stack on one wall")
	_free([first, second, wall])


func _test_legacy_building_in_range_is_ignored() -> void:
	var tower := _heal_tower("HealLegacy", OWNER_PEER_ID, Vector2.ZERO)
	var legacy := BUILDING_SCENE.instantiate() as Building
	legacy.name = "LegacyBuilding"
	legacy.owner_peer_id = OWNER_PEER_ID
	add_child(legacy)
	legacy.global_position = Vector2(40, 0)
	_check(legacy.def == null, "the legacy building has no def")
	_check(not tower.heal_targets().has(legacy), "a def == null building is never a heal target")
	tower.server_tick(1.0)
	_check(legacy.repair(10.0) == 0.0, "a legacy building still cannot be repaired")
	_free([tower, legacy])


## One Heal Tower heals a single wall per pulse: by default the nearest damaged one.
func _test_heals_one_wall_per_pulse() -> void:
	var tower := _heal_tower("HealSingle", OWNER_PEER_ID, Vector2.ZERO)
	var near := _wall("WallNear", OWNER_PEER_ID, Vector2(60, 0))
	var far := _wall("WallFarAway", OWNER_PEER_ID, Vector2(-160, 0))
	near.apply_damage(30.0)
	far.apply_damage(150.0)
	_check(tower.heal_targets().size() == 2, "both damaged walls are in range")
	_check(tower.heal_target_count() == 1, "a level 1 Heal Tower heals one wall per pulse")
	var near_before := near.health.current
	var far_before := far.health.current
	tower.server_tick(tower.current_heal_interval())
	_near(near.health.current, near_before + tower.current_heal_amount(), "the nearest damaged wall is healed")
	_near(far.health.current, far_before, "the other (even if more damaged) waits")
	near.health.current = near.max_health
	_check(tower.heal_pulse_targets() == [far], "once the nearest is full the next damaged wall is healed")
	_free([tower, near, far])


## heal_extra_target_levels (heal_tower.tres): 2 walls from Lv 10, 3 from Lv 18.
func _test_extra_targets_unlock_by_level() -> void:
	var def := ConstructionManager.HEAL_TOWER_DEF
	_check(def.heal_extra_target_levels == PackedInt32Array([10, 18]),
		"heal_tower.tres unlocks extra targets at levels 10 and 18")
	_check(def.heal_target_count_for_level(9) == 1, "1 target below level 10")
	_check(def.heal_target_count_for_level(10) == 2, "2 targets from level 10")
	_check(def.heal_target_count_for_level(18) == 3, "3 targets from level 18")
	_check(def.next_heal_target_level(1) == 10 and def.next_heal_target_level(10) == 18
		and def.next_heal_target_level(18) == -1, "next unlock level is reported for the UI")
	var tower := _heal_tower("HealMulti", OWNER_PEER_ID, Vector2.ZERO)
	var walls: Array[Building] = []
	for i in 3:
		var wall := _wall("WallMulti%d" % i, OWNER_PEER_ID, Vector2(0, 50 + 50 * i))
		wall.apply_damage(100.0)
		walls.append(wall)
	tower.level = 10
	var befores := walls.map(func(w: Building) -> float: return w.health.current)
	tower.server_tick(tower.current_heal_interval())
	var healed := 0
	for i in 3:
		if walls[i].health.current > befores[i] + 0.5:
			healed += 1
	_check(healed == 2, "a level 10 Heal Tower heals two walls per pulse (healed %d)" % healed)
	_check(walls[2].health.current <= befores[2] + 0.01, "the farthest of the three waits")
	_check(HealTargetsText.radius_and_targets(tower).ends_with("2 targets"), "the panels show the target count")
	_check(HealTargetsText.tooltip(tower).contains("3 from Lv 18"), "the tooltip names the next unlock")
	_free([tower] + walls)


## The heal radius circle shows while the Heal Tower is selected, never on other structures.
func _test_heal_radius_ring() -> void:
	var tower := _heal_tower("HealRing", OWNER_PEER_ID, Vector2.ZERO)
	var wall := _wall("WallRing", OWNER_PEER_ID, Vector2(300, 0))
	_check(not tower.is_heal_range_visible(), "no radius circle while not selected")
	tower.set_selection_selected(true)
	_check(tower.is_heal_range_visible(), "selecting the Heal Tower shows its heal radius")
	var ring := tower.get_node_or_null("HealRangeRing") as RangeRing
	_check(ring != null and is_equal_approx(ring.radius, tower.def.heal_radius), "the circle has the heal_radius")
	tower.set_selection_selected(false)
	_check(not tower.is_heal_range_visible(), "deselecting hides the circle")
	wall.set_selection_selected(true)
	_check(not wall.is_heal_range_visible(), "a Wall never shows a heal radius")
	## Placement preview: the ghost draws the same radius.
	var ghost := BuildGhost.new()
	add_child(ghost)
	ghost.set_effect_radius(tower.def.heal_radius)
	_check(is_equal_approx(ghost.effect_radius, tower.def.heal_radius), "the build ghost carries the heal radius")
	ghost.free()
	_free([tower, wall])


## Right-click focus: the chosen Wall is healed first while damaged, even if another is nearer.
func _test_heal_focus() -> void:
	var tower := _heal_tower("HealFocus", OWNER_PEER_ID, Vector2.ZERO)
	var near := _wall("WallFocusNear", OWNER_PEER_ID, Vector2(50, 0))
	var chosen := _wall("WallFocusChosen", OWNER_PEER_ID, Vector2(-180, 0))
	var foreign := _wall("WallFocusForeign", OTHER_PEER_ID, Vector2(0, 60))
	var outside := _wall("WallFocusOutside", OWNER_PEER_ID, Vector2(tower.def.heal_radius + 50.0, 0))
	near.apply_damage(60.0)
	chosen.apply_damage(60.0)
	_check(tower.heal_pulse_targets() == [near], "without a focus the nearest damaged wall is healed")
	_check(tower.set_heal_focus(chosen), "an own wall in range can be the focus")
	_check(tower.heal_focus() == chosen and tower.heal_focus_name == str(chosen.name), "the focus is stored by name (replicated)")
	_check(tower.heal_pulse_targets() == [chosen], "the focus is healed first, even if another wall is nearer")
	var before := chosen.health.current
	tower.server_tick(tower.current_heal_interval())
	_check(chosen.health.current > before, "the pulse heals the focus")
	chosen.health.current = chosen.max_health
	_check(tower.heal_pulse_targets() == [near], "a full focus lets the tower heal the nearest damaged wall")
	_check(tower.heal_focus() == chosen, "the focus is kept while it is full")
	chosen.apply_damage(40.0)
	_check(tower.heal_pulse_targets() == [chosen], "once damaged again the focus has priority again")
	_check(not tower.set_heal_focus(foreign), "another player's wall cannot be the focus")
	var combat := _building(TOWER_SCENE, "FocusCombat", OWNER_PEER_ID, Vector2(0, -120))
	combat.apply_damage(80.0)
	_check(tower.set_heal_focus(combat) and tower.heal_pulse_targets() == [combat],
		"any own structure (here a combat Tower) can be the focus")
	_check(not tower.set_heal_focus(tower), "a Heal Tower cannot focus itself")
	tower.set_heal_focus(chosen)
	_check(not tower.set_heal_focus(outside), "a wall outside heal_radius cannot be the focus")
	_check(not tower.set_heal_focus(near) or tower.heal_focus() == near, "a valid new focus replaces the old one")
	_check(tower.set_heal_focus(null) and tower.heal_focus() == null, "null resets to the nearest damaged wall")
	_free([tower, near, chosen, foreign, outside, combat])


## Host path: only the owner (an active Runner) can focus its own Heal Tower.
func _test_heal_focus_host_validation() -> void:
	GameManager.prepare_game_test() ## peer 1 = active Runner
	var manager := get_tree().get_first_node_in_group("construction_manager") as ConstructionManager
	var root := get_node("%BuildingsRoot")
	var tower := _heal_tower("HealHost", OWNER_PEER_ID, Vector2.ZERO)
	var wall := _wall("WallHost", OWNER_PEER_ID, Vector2(80, 0))
	var other_tower := _heal_tower("HealHostOther", OTHER_PEER_ID, Vector2(0, 300))
	for node in [tower, wall, other_tower]:
		node.reparent(root)
	manager.request_heal_focus(str(tower.name), str(wall.name))
	_check(tower.heal_focus() == wall, "the owner sets the focus through the host")
	manager.request_heal_focus(str(other_tower.name), str(wall.name))
	_check(other_tower.heal_focus_name.is_empty(), "nobody can focus another player's Heal Tower")
	manager.request_heal_focus(str(tower.name), "")
	_check(tower.heal_focus() == null, "an empty wall name resets the focus")
	_free([tower, wall, other_tower])


func _level_to(building: Building, target_level: int) -> void:
	while building.level < target_level:
		building.state = Building.State.IDLE
		building.begin_upgrade()
		building._complete_construction()
	building.state = Building.State.IDLE


func _heal_tower(node_name: String, owner_id: int, at: Vector2) -> Building:
	return _building(HEAL_TOWER_SCENE, node_name, owner_id, at)


## A finished (IDLE) level 1 wall.
func _wall(node_name: String, owner_id: int, at: Vector2) -> Building:
	return _building(WALL_SCENE, node_name, owner_id, at)


func _building(scene: PackedScene, node_name: String, owner_id: int, at: Vector2) -> Building:
	var building := scene.instantiate() as Building
	building.name = node_name
	building.owner_peer_id = owner_id
	add_child(building)
	building.global_position = at
	building.state = Building.State.IDLE
	building.progress_ratio = 0.0
	return building


## Removes the nodes from the "buildings" group right away, so the next test never sees
## them as heal targets (queue_free alone keeps them in the tree until the frame ends).
func _free(nodes: Array) -> void:
	for node in nodes:
		var building := node as Node
		if building == null or not is_instance_valid(building):
			continue
		if building.get_parent() != null:
			building.get_parent().remove_child(building)
		building.queue_free()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _near(actual: float, expected: float, message: String, eps := 0.01) -> void:
	if absf(actual - expected) > eps:
		_failures.append("%s (got %s expected %s)" % [message, actual, expected])

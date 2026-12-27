extends Node
## Headless checks for the tower: projectile impact, damage growth per level (+15 %,
## compounding — WP-33 R-3, the stat picks are gone) and the plain host-side upgrade in
## ConstructionManager (docs/construction.README.md §5, §7).
##   godot --headless --path . res://tests/combat/tower_projectile_test.tscn

const PROJECTILE_SCENE := preload("res://src/combat/projectile.tscn")
const TOWER_SCENE := preload("res://src/buildings/tower.tscn")
const WALL_SCENE := preload("res://src/buildings/wall.tscn")
const MINE_SCENE := preload("res://src/buildings/crystal_mine.tscn")
const HEAL_TOWER_SCENE := preload("res://src/buildings/heal_tower.tscn")
const HUNTER_SCENE := preload("res://src/units/hunter/hunter.tscn")

var _failures: PackedStringArray = PackedStringArray()


func _ready() -> void:
	_test_projectile_hits_once()
	_test_projectile_skips_a_dead_target()
	_test_projectile_skips_a_freed_target()
	_test_projectile_expires()
	_test_tower_stats_come_from_the_stat_block()
	_test_level_raises_damage()
	_test_legacy_tower_fields_are_gone()
	_test_tower_def_numbers_are_pinned()
	_test_tower_shot_damages_a_hunter()
	_test_tower_attack_focus()
	_test_tower_plain_upgrade()
	_test_tower_attack_focus_host_validation()
	_test_every_kind_upgrades_plainly()
	if _failures.is_empty():
		print("PASS: tower projectile")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _test_projectile_hits_once() -> void:
	var target := _dummy_target(Vector2(200.0, 0.0))
	var health := HealthComponent.new()
	add_child(health)
	health.setup(100.0)
	## Boxed so the lambda can mutate it: GDScript lambdas capture locals by value.
	var hits := [0]
	var on_hit := func(_hit_target: Node2D) -> void:
		hits[0] += 1
		health.take_damage(25.0, 100.0)
	var projectile := _projectile(target, 400.0, on_hit)

	projectile.advance(0.3)
	_check(hits[0] == 0, "a projectile in flight has not hit yet")
	_check(projectile.global_position.distance_to(Vector2.ZERO) > 0.0, "a projectile moves toward its target")

	projectile.advance(0.3)
	_check(hits[0] == 1, "a projectile hits when it arrives")
	_near(health.current, 75.0, "the impact applies its damage")

	projectile.advance(0.3)
	projectile.advance(0.3)
	_check(hits[0] == 1, "a projectile applies its damage exactly once")
	_near(health.current, 75.0, "no further damage after the impact")


func _test_projectile_skips_a_dead_target() -> void:
	var target := _dummy_target(Vector2(200.0, 0.0))
	var hits := [0]
	var on_hit := func(_hit_target: Node2D) -> void:
		hits[0] += 1
	var projectile := _projectile(target, 400.0, on_hit)
	projectile.advance(0.3)
	target.alive = false
	projectile.advance(0.3)
	projectile.advance(0.3)
	_check(hits[0] == 0, "a projectile applies nothing when the target dies in flight")


func _test_projectile_skips_a_freed_target() -> void:
	var target := _dummy_target(Vector2(200.0, 0.0))
	var hits := [0]
	var on_hit := func(_hit_target: Node2D) -> void:
		hits[0] += 1
	var projectile := _projectile(target, 400.0, on_hit)
	projectile.advance(0.3)
	target.free()
	projectile.advance(0.3)
	_check(hits[0] == 0, "a projectile applies nothing when the target is freed in flight")


func _test_projectile_expires() -> void:
	## A target far outside any reachable distance: the sanity timeout must clean up.
	var target := _dummy_target(Vector2(1.0e9, 0.0))
	var hits := [0]
	var on_hit := func(_hit_target: Node2D) -> void:
		hits[0] += 1
	var projectile := _projectile(target, 10.0, on_hit)
	projectile.advance(Projectile.MAX_LIFETIME + 1.0)
	_check(hits[0] == 0, "an expired projectile applies nothing")
	_check(projectile.is_queued_for_deletion(), "an expired projectile frees itself")


func _test_tower_stats_come_from_the_stat_block() -> void:
	var tower := _building(TOWER_SCENE, "StatTower")
	var def := tower.def
	_check(def != null, "the tower scene carries a BuildingDef")
	if def == null:
		return
	_check(def.tower_base_stats != null, "the tower def carries a tower_base_stats StatBlock")
	_near(
		tower.stats.final_value(StatBlock.Stat.RANGED_DAMAGE),
		def.tower_base_stats.ranged_damage,
		"a fresh tower's ranged damage is the StatBlock base"
	)
	## The HP trap: tower_base_stats.max_health must never reach the HealthComponent.
	_near(tower.max_health, def.hp_for_level(1), "tower max HP comes from hp_for_level, not the StatBlock")
	_near(tower.health.current, def.hp_for_level(1), "a fresh tower starts at full HP")
	_check(tower.health.is_alive(), "a fresh tower is alive and targetable")
	## The attack controller is derived from the sheet, mirroring Unit._apply_derived_stats().
	_near(
		tower.attack.attack_range,
		def.tower_base_stats.attack_range,
		"the attack range is derived from ATTACK_RANGE"
	)
	_near(tower.attack.acquisition_range, tower.attack.attack_range, "acquisition range matches attack range")
	_near(
		tower.attack.attack_interval,
		1.0 / def.tower_base_stats.attack_speed,
		"the attack interval is 1 / ATTACK_SPEED"
	)
	tower.queue_free()


## WP-33 R-3: each level multiplies the ranged damage by tower_damage_growth, compounding; speed, range and crit stay at the StatBlock base.
func _test_level_raises_damage() -> void:
	var tower := _building(TOWER_SCENE, "LevelTower")
	var def := tower.def
	if def == null:
		return
	var base_damage := tower.stats.final_value(StatBlock.Stat.RANGED_DAMAGE)
	var base_speed := tower.stats.final_value(StatBlock.Stat.ATTACK_SPEED)
	var base_range := tower.stats.final_value(StatBlock.Stat.ATTACK_RANGE)
	var base_crit := tower.stats.final_value(StatBlock.Stat.CRITICAL_CHANCE)
	tower.state = Building.State.IDLE
	tower.begin_upgrade()
	_near(tower.stats.final_value(StatBlock.Stat.RANGED_DAMAGE), base_damage,
		"the damage waits for the upgrade to finish, like the HP")
	tower._complete_construction()
	_near(tower.stats.final_value(StatBlock.Stat.RANGED_DAMAGE), base_damage * def.tower_damage_growth, "Lv 2 deals one step more")
	tower.begin_upgrade()
	tower._complete_construction()
	_near(tower.stats.final_value(StatBlock.Stat.RANGED_DAMAGE), base_damage * pow(def.tower_damage_growth, 2),
		"the growth compounds into Lv 3")
	_near(tower.stats.final_value(StatBlock.Stat.ATTACK_SPEED), base_speed, "a level leaves attack speed alone")
	_near(tower.stats.final_value(StatBlock.Stat.ATTACK_RANGE), base_range, "a level leaves the range alone")
	_near(tower.stats.final_value(StatBlock.Stat.CRITICAL_CHANCE), base_crit, "a level leaves crit alone")
	_near(def.tower_damage_multiplier(12), pow(def.tower_damage_growth, 11), "and into Lv 12")
	tower.queue_free()


func _test_legacy_tower_fields_are_gone() -> void:
	var def := ConstructionManager.TOWER_DEF
	## The four stat picks (WP-16 C) were removed by WP-33 R-3; the damage grows per level.
	for legacy in [
		"tower_base_damage", "tower_range", "tower_attack_interval", "tower_damage_per_pick",
		"tower_attack_speed_per_pick", "tower_crit_chance_per_pick", "tower_crit_damage_per_pick",
		"tower_range_per_pick",
	]:
		_check(not _has_property(def, legacy), "the legacy field %s is removed from BuildingDef" % legacy)
	_check(_has_property(def, "tower_damage_growth"), "tower_damage_growth drives the damage per level")
	var tower := _building(TOWER_SCENE, "LegacyFieldTower")
	for legacy in ["tower_picks", "heal_picks"]:
		_check(not _has_property(tower, legacy), "Building.%s is gone with the picks" % legacy)
	_check(not tower.has_method("apply_tower_pick"), "Building.apply_tower_pick() is gone")
	tower.queue_free()


## The checks above compare against values read back from the def, so a bad edit to
## balance/buildings/tower.tres would still pass them. These pin the confirmed balance literally.
func _test_tower_def_numbers_are_pinned() -> void:
	var def := ConstructionManager.TOWER_DEF
	var base := def.tower_base_stats
	_check(base != null, "balance/buildings/tower.tres carries tower_base_stats")
	if base == null:
		return
	_near(base.ranged_damage, 12.0, "tower base ranged damage")
	_near(base.attack_speed, 1.0, "tower base attack speed")
	_near(base.attack_range, 280.0, "tower base attack range")
	_near(base.critical_chance, 0.0, "tower base crit chance")
	_near(base.critical_damage_multiplier, 1.5, "tower base crit multiplier")
	_check(def.tower_damage_growth > 1.0, "every level raises the tower damage")
	_near(def.cost_for_level(1), 240.0, "tower Lv 1 costs 240")
	for level in range(2, def.max_level + 1):
		var ratio := def.cost_for_level(level) / def.cost_for_level(level - 1)
		_near(ratio, 1.35, "tower cost x1.35 into Lv %d" % level, 0.05)
	_near(def.tower_projectile_speed, 650.0, "tower projectile speed")


## The real path end to end: _tick_tower picks the Hunter, the projectile lands, and the HP
## drop arrives through _on_projectile_hit with the replicated shadow updated.
func _test_tower_shot_damages_a_hunter() -> void:
	var tower := _building(TOWER_SCENE, "ShotTower")
	tower.state = Building.State.IDLE
	tower.global_position = Vector2.ZERO
	var holder := Node2D.new()
	holder.name = "ShotHunterHolder"
	add_child(holder)
	var hunter := HUNTER_SCENE.instantiate() as Unit
	## Unit takes its peer id from the node name.
	hunter.name = "7"
	holder.add_child(hunter)
	hunter.global_position = Vector2(100.0, 0.0)
	var max_hp := hunter.health.current
	## Give the Hunter 100 defense so the shot exercises the defense formula (-50 %).
	var armor := StatModifier.new()
	armor.stat = StatBlock.Stat.DEFENSE
	armor.kind = StatModifier.Kind.FLAT
	armor.value = 100.0
	hunter.stats.add_modifier(armor)
	## WP-23 diminishing returns: raw * K / (K + defense), K = 100.
	var defense := maxf(hunter.stats.final_value(StatBlock.Stat.DEFENSE), 0.0)
	var expected := tower.stats.final_value(StatBlock.Stat.RANGED_DAMAGE) * 100.0 / (100.0 + defense)
	_near(expected, 6.0, "a 12-damage shot into 100 defense lands for 6")

	tower.server_tick(0.1)
	var shot := _projectile_aimed_at(hunter)
	_check(shot != null, "a tower fires at a Hunter in range")
	_near(hunter.health.current, max_hp, "the Hunter loses nothing at the moment of firing")
	if shot != null:
		for _i in 10:
			shot.advance(0.1)
	_near(hunter.health.current, max_hp - expected, "the landed shot applies ranged damage reduced by defense")
	_near(hunter.sync_health, hunter.health.current, "the hit updates the Hunter's replicated health")

	tower.server_tick(0.1)
	_check(
		_projectile_aimed_at(hunter) == null,
		"the tower waits out its attack interval before the next shot"
	)
	holder.queue_free()
	tower.queue_free()


## RMB with the Tower selected (docs/controls.README.md §6): the focused Hunter is shot first
## while in range, out of range the nearest one; the cursor shows the sword (RmbIntent).
func _test_tower_attack_focus() -> void:
	var tower := _building(TOWER_SCENE, "FocusTower")
	tower.state = Building.State.IDLE
	tower.global_position = Vector2.ZERO
	var holder := Node2D.new()
	add_child(holder)
	var near := _hunter(holder, "8", Vector2(60.0, 0.0))
	var far := _hunter(holder, "9", Vector2(0.0, tower.attack.attack_range * 0.8))
	var away := _hunter(holder, "10", Vector2(tower.attack.attack_range * 3.0, 0.0))
	_check(tower._tower_target() == near, "without a focus the tower shoots the nearest Hunter")
	_check(tower.set_attack_focus(far) and tower.attack_focus() == far, "a Hunter in range can be focused")
	_check(tower._tower_target() == far, "the focused Hunter is shot instead of the nearest")
	_check(not tower.set_attack_focus(away), "a Hunter out of range cannot be focused")
	far.global_position = Vector2(0.0, tower.attack.attack_range * 3.0)
	_check(tower._tower_target() == near, "a focus that left the range yields to the nearest Hunter")
	_check(tower.attack_focus() == far, "the focus is kept while out of range")
	far.global_position = Vector2(0.0, tower.attack.attack_range * 0.8)
	_check(tower._tower_target() == far, "back in range the focus wins again")
	_check(tower.set_attack_focus(null) and tower.attack_focus() == null, "null resets to the nearest Hunter")
	var wall := _building(WALL_SCENE, "FocusWall")
	wall.state = Building.State.IDLE
	_check(not wall.set_attack_focus(near), "only Towers take an attack focus")

	## Cursor / RMB intent: sword where the click focuses, greyed out of range, arrow on the ground.
	const K := RmbIntent.Kind
	var towers: Array[Building] = [tower]
	_check(RmbIntent.performs(RmbIntent.tower_attack(towers, far), K.ATTACK), "a Hunter in range is the sword")
	var out := RmbIntent.tower_attack(towers, away)
	_check(out["kind"] == K.ATTACK and not out["enabled"], "a Hunter out of range is the greyed sword")
	_check(RmbIntent.tower_attack(towers, null)["kind"] == K.MOVE, "the ground (reset) is the normal cursor")
	var none: Array[Building] = []
	_check(RmbIntent.tower_attack(none, far)["kind"] == K.MOVE, "without own Towers there is no sword")
	_check(CursorManager.cursor_for(RmbIntent.tower_attack(towers, far)) == "sword", "the Tower attack cursor is the sword")
	holder.queue_free()
	wall.queue_free()
	tower.queue_free()


## Host path: only the owner (an active Runner) can focus its own Tower.
func _test_tower_attack_focus_host_validation() -> void:
	GameManager.prepare_game_test() ## peer 1 = active Runner
	var manager := _manager()
	if manager == null:
		return
	var tower := _owned_building(manager, TOWER_SCENE, "FocusHostTower")
	var holder := Node2D.new()
	add_child(holder)
	var hunter := _hunter(holder, "11", tower.global_position + Vector2(60.0, 0.0))
	manager.request_attack_focus(str(tower.name), "11")
	_check(tower.attack_focus() == hunter, "the owner sets the attack focus through the host")
	manager._server_attack_focus(2, str(tower.name), "")
	_check(tower.attack_focus() == hunter, "nobody else can reset another player's Tower")
	manager.request_attack_focus(str(tower.name), "")
	_check(tower.attack_focus() == null, "an empty name resets the focus")
	holder.queue_free()
	tower.queue_free()


func _hunter(holder: Node, peer_name: String, at: Vector2) -> Unit:
	var hunter := HUNTER_SCENE.instantiate() as Unit
	hunter.name = peer_name ## Unit takes its peer id from the node name.
	holder.add_child(hunter)
	hunter.global_position = at
	return hunter


func _projectile_aimed_at(target: Node2D) -> Projectile:
	var host := get_tree().current_scene
	if host == null:
		return null
	for child in host.get_children():
		var shot := child as Projectile
		if shot != null and shot.target == target and not shot._consumed:
			return shot
	return null


## WP-33 R-6: a plain host-checked upgrade — cost, ownership and affordability; the damage
## gain arrives with the level when the build finishes.
func _test_tower_plain_upgrade() -> void:
	GameManager.prepare_game_test()
	GameManager.grant_crystals(1, 1000.0)
	var manager := _manager()
	if manager == null:
		return
	var tower := _owned_building(manager, TOWER_SCENE, "UpTower")
	var cost := tower.next_upgrade_cost()
	var before := GameManager.crystals_for(1)
	var base_damage := tower.stats.final_value(StatBlock.Stat.RANGED_DAMAGE)

	manager._server_upgrade(1, "UpTower")
	_near(GameManager.crystals_for(1), before - cost, "a tower upgrade spends its cost")
	_check(tower.state == Building.State.UPGRADING, "a tower upgrade starts building")
	_near(tower.stats.final_value(StatBlock.Stat.RANGED_DAMAGE), base_damage,
		"no damage gain until the upgrade completes")
	tower._complete_construction()
	_check(tower.level == 2, "the upgrade completes to level 2")
	_near(tower.stats.final_value(StatBlock.Stat.RANGED_DAMAGE), base_damage * tower.def.tower_damage_growth,
		"the level's damage gain applies on completion")

	## Never half-applied: an unaffordable upgrade starts nothing.
	GameManager.try_spend_crystals(1, GameManager.crystals_for(1))
	manager._server_upgrade(1, "UpTower")
	_check(tower.state == Building.State.IDLE, "an unaffordable tower upgrade does not start")

	## Ownership wins. Peer 2 is not in the roster, so its own balance proves nothing —
	## assert on the tower instead.
	GameManager.grant_crystals(1, 1000.0)
	var owned_before := GameManager.crystals_for(1)
	manager._server_upgrade(2, "UpTower")
	_near(GameManager.crystals_for(1), owned_before, "another peer's upgrade spends nothing of the owner's")
	_check(tower.state == Building.State.IDLE, "another peer cannot start an upgrade on someone else's tower")
	_check(tower.level == 2, "another peer's upgrade leaves the level alone")


func _test_every_kind_upgrades_plainly() -> void:
	var manager := _manager()
	if manager == null:
		return
	GameManager.grant_crystals(1, 1000.0)
	_check_plain_upgrade(manager, WALL_SCENE, "UpWall")
	_check_plain_upgrade(manager, MINE_SCENE, "UpMine")
	_check_plain_upgrade(manager, HEAL_TOWER_SCENE, "UpHeal")


func _check_plain_upgrade(
	manager: ConstructionManager, scene: PackedScene, node_name: String
) -> void:
	var building := _owned_building(manager, scene, node_name)
	var label := building.def.display_name
	var cost := building.next_upgrade_cost()
	var before := GameManager.crystals_for(1)
	manager._server_upgrade(1, node_name)
	_near(GameManager.crystals_for(1), before - cost, "%s upgrades and spends its cost" % label)
	_check(building.state == Building.State.UPGRADING, "%s starts upgrading" % label)


func _manager() -> ConstructionManager:
	var manager := get_tree().get_first_node_in_group("construction_manager") as ConstructionManager
	_check(manager != null, "the test scene provides a ConstructionManager")
	return manager


## A Building outside the BuildingsRoot, used for pure stat checks.
func _building(scene: PackedScene, node_name: String) -> Building:
	var building := scene.instantiate() as Building
	building.name = node_name
	add_child(building)
	return building


## A Building owned by peer 1 and parked in the manager's BuildingsRoot, forced to IDLE so
## can_upgrade() passes without waiting for the construction timer.
func _owned_building(manager: ConstructionManager, scene: PackedScene, node_name: String) -> Building:
	var building := scene.instantiate() as Building
	building.name = node_name
	building.owner_peer_id = 1
	manager.buildings_root.add_child(building)
	building.state = Building.State.IDLE
	building.progress_ratio = 0.0
	return building


func _projectile(target: Node2D, speed: float, on_hit: Callable) -> Projectile:
	var projectile := PROJECTILE_SCENE.instantiate() as Projectile
	add_child(projectile)
	projectile.setup(Vector2.ZERO, target, speed, on_hit)
	return projectile


func _dummy_target(at: Vector2) -> DummyTarget:
	var target := DummyTarget.new()
	add_child(target)
	target.global_position = at
	return target


func _has_property(object: Object, property: String) -> bool:
	for entry in object.get_property_list():
		if str(entry.get("name", "")) == property:
			return true
	return false


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _near(actual: float, expected: float, message: String, eps := 0.01) -> void:
	if absf(actual - expected) > eps:
		_failures.append("%s (got %s expected %s)" % [message, actual, expected])


## Minimal stand-in for a Hunter: the projectile only needs a position and is_attackable().
class DummyTarget extends Node2D:
	var alive := true

	func is_attackable() -> bool:
		return alive

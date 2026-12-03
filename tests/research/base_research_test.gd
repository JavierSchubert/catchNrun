extends Node
## WP-27 Base-tab research (Lastenheft §5.2, docs/research.README.md): Wall Shield (incl. F-9,
## existing Walls get it at once), Emergency Heal, Shield Restore. Levels 1–3, nothing without
## research. Offline peer 1 = host = the structures' owner.
##   godot --headless --path . res://tests/research/base_research_test.tscn

const WALL_SCENE := preload("res://src/buildings/wall.tscn")
const HEAL_TOWER_SCENE := preload("res://src/buildings/heal_tower.tscn")
const OWNER := 1

var _failures: PackedStringArray = PackedStringArray()


func _ready() -> void:
	GameManager.prepare_game_test()
	GameManager._set_phase(GameManager.Phase.HUNTER_ACTIVE)
	_test_wall_shield()
	_test_emergency_heal()
	_test_shield_restore()
	if _failures.is_empty():
		print("PASS: base research")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _test_wall_shield() -> void:
	_reset_research()
	var wall := _spawn(WALL_SCENE, "ShieldWall", Vector2.ZERO)
	_near(wall.max_shield, 0.0, "no shield without Wall Shield research")
	var share := ResearchCatalog.get_def("wall_shield").value_per_level
	for lvl in [1, 2, 3]:
		GameManager.set_research_level(OWNER, "wall_shield", lvl)
		_near(wall.max_shield, wall.max_health * share[lvl - 1],
			"F-9: an existing Wall gets a %d %% shield at research level %d" % [int(share[lvl - 1] * 100.0), lvl])
		_near(wall.shield.current, wall.max_shield, "the new shield starts full (level %d)" % lvl)
	var absorbed := wall.apply_damage(10.0)
	_near(absorbed, 10.0, "the shield soaks damage first")
	_near(wall.health.current, wall.max_health, "health untouched while the shield holds")
	var fresh := _spawn(WALL_SCENE, "FreshWall", Vector2(200, 0))
	_near(fresh.max_shield, fresh.max_health * share[2], "a Wall built after the research has the shield")
	## Level-up keeps the share of the new max HP.
	fresh.begin_upgrade()
	fresh.server_tick(9999.0)
	_near(fresh.max_shield, fresh.def.hp_for_level(2) * share[2], "an upgraded Wall's shield follows its max HP")
	var other := WALL_SCENE.instantiate() as Building
	other.name = "ForeignWall"
	other.owner_peer_id = 2
	add_child(other)
	_near(other.max_shield, 0.0, "another player's Wall gets nothing from my research")
	for node in [wall, fresh, other]:
		node.free()


func _test_emergency_heal() -> void:
	_reset_research()
	var tower := _spawn(HEAL_TOWER_SCENE, "EmergencyTower", Vector2.ZERO)
	var wall := _spawn(WALL_SCENE, "LowWall", Vector2(60, 0))
	var threshold := ResearchCatalog.get_def("heal_emergency").threshold
	wall.apply_damage(wall.max_health * (1.0 - threshold + 0.05))
	var low := wall.health.current
	tower.server_tick(0.016)
	_near(wall.health.current, low, "no burst without Emergency Heal research")
	var share := ResearchCatalog.get_def("heal_emergency").value_per_level
	for lvl in [1, 2, 3]:
		GameManager.set_research_level(OWNER, "heal_emergency", lvl)
		tower._emergency_cooldown_left = 0.0
		wall.health.current = low
		tower.server_tick(0.016)
		_near(wall.health.current, low + wall.max_health * share[lvl - 1],
			"level %d bursts %d %% of max HP" % [lvl, int(share[lvl - 1] * 100.0)])
	## Cooldown: hurt again right away — no second burst until the cooldown is over.
	wall.health.current = low
	tower.server_tick(0.016)
	_near(wall.health.current, low, "no second burst during the cooldown")
	tower._heal_pulse_timer = -INF ## keep regular pulses out of this check
	tower.server_tick(ResearchCatalog.get_def("heal_emergency").cooldown)
	tower.server_tick(0.016)
	_check(wall.health.current > low + 1.0, "the burst is ready again after the cooldown")
	## Above the threshold nothing triggers.
	tower._emergency_cooldown_left = 0.0
	tower._heal_pulse_timer = 0.0
	wall.health.current = wall.max_health * (threshold + 0.1)
	var above := wall.health.current
	tower.server_tick(0.016)
	_near(wall.health.current, above, "no burst above the threshold")
	tower.free()
	wall.free()


func _test_shield_restore() -> void:
	_reset_research()
	GameManager.set_research_level(OWNER, "wall_shield", 1)
	var tower := _spawn(HEAL_TOWER_SCENE, "RestoreTower", Vector2.ZERO)
	var wall := _spawn(WALL_SCENE, "RestoreWall", Vector2(60, 0))
	wall.refresh_research_shield()
	var amount := tower.current_heal_amount()
	wall.apply_damage(wall.max_shield * 0.5)
	var shield_before := wall.shield.current
	_check(not tower.heal_targets().has(wall), "a Wall with full HP is no target without Shield Restore")
	tower.server_tick(tower.current_heal_interval())
	_near(wall.shield.current, shield_before, "no shield refill without Shield Restore")
	var share := ResearchCatalog.get_def("heal_shield").value_per_level
	for lvl in [1, 2]:
		GameManager.set_research_level(OWNER, "heal_shield", lvl)
		wall.shield.current = shield_before
		_check(tower.heal_targets().has(wall), "with Shield Restore a Wall with a dented shield is a target")
		tower._heal_pulse_timer = 0.0
		tower.server_tick(tower.current_heal_interval())
		_near(wall.shield.current, shield_before + amount * share[lvl - 1],
			"level %d refills %s x the pulse heal" % [lvl, share[lvl - 1]])
	## The requirement holds even if levels were set by hand.
	GameManager.set_research_level(OWNER, "wall_shield", 0)
	_near(BaseResearchEffects.shield_restore_share(OWNER), 0.0, "Shield Restore needs Wall Shield")
	tower.free()
	wall.free()


func _spawn(scene: PackedScene, node_name: String, at: Vector2) -> Building:
	var building := scene.instantiate() as Building
	building.name = node_name
	building.owner_peer_id = OWNER
	add_child(building)
	building.global_position = at
	building.state = Building.State.IDLE
	building.progress_ratio = 0.0
	return building


func _reset_research() -> void:
	for research_id in ["wall_shield", "heal_emergency", "heal_shield"]:
		GameManager.set_research_level(OWNER, research_id, 0)


func _near(actual: float, expected: float, message: String) -> void:
	if not is_equal_approx(actual, expected):
		_failures.append("%s (got %s, expected %s)" % [message, actual, expected])


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)

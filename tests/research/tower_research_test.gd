extends Node
## WP-27 Tower research effects (docs/progression_rework.README.md §5.2 Tower tab, F-7 / F-8 /
## F-9; docs/research.README.md "Effects — Tower"): Focus ramp + reset, Frost slow, Wound cut
## (incl. Frenzy lifesteal), Warden range, nothing without spec / research, the replicated
## status a client reads, and the Hunter tint. Offline peer 1 = host and Tower owner.
##   godot --headless --path . res://tests/research/tower_research_test.tscn

const TOWER_SCENE := preload("res://src/buildings/tower.tscn")
const HUNTER_SCENE := preload("res://src/units/hunter/hunter.tscn")
const UNIT_SCENE_PATH := "res://src/units/unit/unit.tscn"
const OWNER := 1

var _failures: PackedStringArray = PackedStringArray()
var _holder: Node2D


func _ready() -> void:
	GameManager.prepare_game_test()
	GameManager._set_phase(GameManager.Phase.HUNTER_ACTIVE)
	_holder = Node2D.new()
	add_child(_holder)
	_test_no_effect_without_spec_or_research()
	_test_warden_range()
	await _test_focus_ramp_and_reset()
	await _test_frost()
	await _test_wound_cuts_regen_and_frenzy_lifesteal()
	await _test_phase_blocks_status()
	await _test_client_reads_replicated_status()
	await _test_tint()
	if _failures.is_empty():
		print("PASS: tower research")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _test_no_effect_without_spec_or_research() -> void:
	_set_research({})
	var tower := _tower("PlainTower")
	var base_range := tower.attack.attack_range
	_check(tower.spec_level() == 0, "no spec: level 0")
	tower.tower_spec = BuildingDef.TowerSpec.WARDEN
	tower._refresh_spec_stats()
	_check(tower.spec_level() == 0, "a spec without its research has level 0")
	_near(tower.attack.attack_range, base_range, "Warden without research adds no range")
	_near(tower._spec_state.damage_multiplier(BuildingDef.TowerSpec.FOCUS, 0), 1.0, "Focus at level 0 adds nothing")
	tower.free()


## Warden: +25 / 40 / 60 % range; a research level-up reaches an existing Tower at once (F-9).
func _test_warden_range() -> void:
	var warden := ResearchCatalog.get_def(ResearchCatalog.TOWER_WARDEN)
	var tower := _tower("WardenTower")
	_set_research({})
	tower._refresh_spec_stats()
	var base_range := tower.attack.attack_range
	tower.tower_spec = BuildingDef.TowerSpec.WARDEN
	for level in range(1, 4):
		_set_research({ResearchCatalog.TOWER_WARDEN: level})
		tower.server_tick(0.016)
		_near(tower.attack.attack_range, base_range * (1.0 + warden.value(level)),
			"Warden Lv %d: range x%s" % [level, 1.0 + warden.value(level)])
		_near(tower.attack.acquisition_range, tower.attack.attack_range, "acquisition follows the range")
	tower.free()


## Focus: +secondary per second on the same Hunter, capped at +value; a switch or a lost target
## restarts the ramp (F-8). Driven through the real Tower tick.
func _test_focus_ramp_and_reset() -> void:
	var focus := ResearchCatalog.get_def(ResearchCatalog.TOWER_FOCUS)
	var tower := _tower("FocusTower")
	tower.tower_spec = BuildingDef.TowerSpec.FOCUS
	var hunter := await _hunter("71", Vector2(100.0, 0.0))
	for level in range(1, 4):
		_set_research({ResearchCatalog.TOWER_FOCUS: level})
		tower._spec_state.reset_focus()
		tower.server_tick(0.0) ## acquires the target: ramp starts at 0
		_near(tower._spec_state.damage_multiplier(tower.tower_spec, tower.spec_level()), 1.0,
			"Focus Lv %d: the first shot has no bonus" % level)
		tower.server_tick(2.0)
		_near(tower._spec_state.damage_multiplier(tower.tower_spec, tower.spec_level()),
			1.0 + minf(focus.secondary(level) * 2.0, focus.value(level)),
			"Focus Lv %d: +%s per second" % [level, focus.secondary(level)])
		for i in 20:
			tower.server_tick(1.0)
		_near(tower._spec_state.damage_multiplier(tower.tower_spec, tower.spec_level()),
			1.0 + focus.value(level), "Focus Lv %d: capped at +%s" % [level, focus.value(level)])
	## Lost target: out of range -> reset.
	hunter.global_position = Vector2(5000.0, 0.0)
	tower.server_tick(0.5)
	_near(tower._spec_state.focus_seconds(), 0.0, "losing the target resets Focus")
	## Switch: another Hunter -> reset.
	hunter.global_position = Vector2(100.0, 0.0)
	tower.server_tick(0.0)
	tower.server_tick(3.0)
	_check(tower._spec_state.focus_seconds() > 0.0, "Focus ramps again on a target")
	var other := Node2D.new()
	add_child(other)
	tower._spec_state.track_target(tower.tower_spec, other, 0.5)
	_near(tower._spec_state.focus_seconds(), 0.0, "switching the target resets Focus")
	other.free()
	## The ramp reaches the shot's damage.
	tower._spec_state.reset_focus()
	tower._spec_state.track_target(tower.tower_spec, hunter, 0.0)
	tower._spec_state.track_target(tower.tower_spec, hunter, 100.0)
	_near(tower._spec_state.damage_multiplier(tower.tower_spec, 3), 1.0 + focus.value(3), "Lv 3 cap reaches the shot")
	_free_shots()
	hunter.get_parent().free()
	tower.free()


## Frost: each hit slows movement and attacks by value for `duration`, refreshed by hits.
func _test_frost() -> void:
	var frost := ResearchCatalog.get_def(ResearchCatalog.TOWER_FROST)
	var tower := _tower("FrostTower")
	tower.tower_spec = BuildingDef.TowerSpec.FROST
	var hunter := await _hunter("72", Vector2(100.0, 0.0))
	var speed := hunter.stats.final_value(StatBlock.Stat.MOVEMENT_SPEED)
	var attack_speed := hunter.stats.final_value(StatBlock.Stat.ATTACK_SPEED)
	for level in range(1, 4):
		_set_research({ResearchCatalog.TOWER_FROST: level})
		tower._on_projectile_hit(hunter, 5.0, false)
		_near(hunter.status_frost_left, frost.duration, "Frost Lv %d lasts %s s" % [level, frost.duration])
		_near(hunter.stats.final_value(StatBlock.Stat.MOVEMENT_SPEED), speed * (1.0 - frost.value(level)),
			"Frost Lv %d: movement -%s" % [level, frost.value(level)])
		_near(hunter.stats.final_value(StatBlock.Stat.ATTACK_SPEED), attack_speed * (1.0 - frost.value(level)),
			"Frost Lv %d: attacks -%s" % [level, frost.value(level)])
		_near(hunter.movement.speed, speed * (1.0 - frost.value(level)), "the movement component follows")
		hunter._tick_tower_status(frost.duration * 0.6)
		tower._on_projectile_hit(hunter, 5.0, false)
		_near(hunter.status_frost_left, frost.duration, "a new hit refreshes Frost")
		hunter._tick_tower_status(frost.duration + 0.01)
		_near(hunter.status_frost_left, 0.0, "Frost runs out")
		_near(hunter.stats.final_value(StatBlock.Stat.MOVEMENT_SPEED), speed, "speed is back after Frost")
		_near(hunter.stats.final_value(StatBlock.Stat.ATTACK_SPEED), attack_speed, "attacks are back after Frost")
	## A weaker hit never shortens a stronger running Frost.
	_set_research({ResearchCatalog.TOWER_FROST: 3})
	tower._on_projectile_hit(hunter, 5.0, false)
	hunter.apply_tower_status(HunterStatus.Kind.FROST, frost.value(1), frost.duration)
	_near(hunter.status_frost_value, frost.value(3), "the stronger Frost wins")
	hunter._tick_tower_status(frost.duration + 0.01)
	hunter.get_parent().free()
	tower.free()


## Wound: regeneration and lifesteal chance cut by value — including Frenzy's flat lifesteal.
func _test_wound_cuts_regen_and_frenzy_lifesteal() -> void:
	var wound := ResearchCatalog.get_def(ResearchCatalog.TOWER_WOUND)
	var tower := _tower("WoundTower")
	tower.tower_spec = BuildingDef.TowerSpec.WOUND
	var hunter := await _hunter("1", Vector2(100.0, 0.0))
	## Frenzy (R) at Lv 6: +lifesteal chance as a FLAT modifier.
	hunter.debug_set_level(6)
	var frenzy_slot := hunter.slot_of(HunterSkills.Index.FRENZY)
	hunter._server_rank_up_skill(frenzy_slot)
	_check(hunter._server_cast_skill(frenzy_slot), "Frenzy casts for the Wound check")
	var regen := hunter.stats.final_value(StatBlock.Stat.HEALTH_REGENERATION)
	var lifesteal := hunter.stats.final_value(StatBlock.Stat.LIFESTEAL_CHANCE)
	_check(lifesteal > HunterSkills.def(HunterSkills.Index.FRENZY).secondary_at(1) - 0.001,
		"Frenzy lifesteal is on before the Wound")
	for level in range(1, 4):
		_set_research({ResearchCatalog.TOWER_WOUND: level})
		tower._on_projectile_hit(hunter, 5.0, false)
		_near(hunter.status_wound_left, wound.duration, "Wound Lv %d lasts %s s" % [level, wound.duration])
		_near(hunter.stats.final_value(StatBlock.Stat.HEALTH_REGENERATION), regen * (1.0 - wound.value(level)),
			"Wound Lv %d: regeneration -%s" % [level, wound.value(level)])
		_near(hunter.stats.final_value(StatBlock.Stat.LIFESTEAL_CHANCE), lifesteal * (1.0 - wound.value(level)),
			"Wound Lv %d: lifesteal chance incl. Frenzy -%s" % [level, wound.value(level)])
		hunter._tick_tower_status(wound.duration + 0.01)
		_near(hunter.stats.final_value(StatBlock.Stat.HEALTH_REGENERATION), regen, "regeneration is back")
	hunter.get_parent().free()
	tower.free()


## A shot Phase swallowed (0 damage) applies no status.
func _test_phase_blocks_status() -> void:
	_set_research({ResearchCatalog.TOWER_FROST: 2})
	var tower := _tower("PhaseTower")
	tower.tower_spec = BuildingDef.TowerSpec.FROST
	var hunter := await _hunter("73", Vector2(100.0, 0.0))
	hunter.health.invulnerable = true
	tower._on_projectile_hit(hunter, 5.0, false)
	_near(hunter.status_frost_left, 0.0, "a phased Hunter gets no Frost")
	hunter.health.invulnerable = false
	hunter.get_parent().free()
	tower.free()


## Clients get seconds left + strength through the unit's MultiplayerSynchronizer and build the
## same stat cuts from them (they never run apply_tower_status).
func _test_client_reads_replicated_status() -> void:
	var scene := load(UNIT_SCENE_PATH) as PackedScene
	var state := scene.get_state()
	var paths: Array[String] = []
	for i in state.get_node_count():
		for p in state.get_node_property_count(i):
			var value: Variant = state.get_node_property_value(i, p)
			if value is SceneReplicationConfig:
				for property in (value as SceneReplicationConfig).get_properties():
					paths.append(str(property))
	for field in ["status_frost_left", "status_frost_value", "status_wound_left", "status_wound_value"]:
		_check(paths.has(".:%s" % field), "unit.tscn replicates %s" % field)
	var frost := ResearchCatalog.get_def(ResearchCatalog.TOWER_FROST)
	var hunter := await _hunter("74", Vector2(100.0, 0.0))
	var speed := hunter.stats.final_value(StatBlock.Stat.MOVEMENT_SPEED)
	## As replication would set them on a client:
	hunter.status_frost_left = 1.5
	hunter.status_frost_value = frost.value(2)
	hunter._hunter_status.sync(hunter.stats, hunter.frost_strength(), hunter.wound_strength())
	_near(hunter.stats.final_value(StatBlock.Stat.MOVEMENT_SPEED), speed * (1.0 - frost.value(2)),
		"a client builds the Frost slow from the replicated values")
	hunter.status_frost_left = 0.0
	hunter._hunter_status.sync(hunter.stats, hunter.frost_strength(), hunter.wound_strength())
	_near(hunter.stats.final_value(StatBlock.Stat.MOVEMENT_SPEED), speed, "and drops it when the timer is 0")
	hunter.get_parent().free()


## F-7: every player sees the effect — the Hunter sprite is tinted; Phase alpha is kept.
func _test_tint() -> void:
	var hunter := await _hunter("75", Vector2(100.0, 0.0))
	hunter._apply_phase_look()
	_check(hunter.sprite.self_modulate.is_equal_approx(Color.WHITE), "no status: no tint")
	hunter.apply_tower_status(HunterStatus.Kind.FROST, 0.2, 2.0)
	hunter._apply_phase_look()
	_check(_rgb_equal(hunter.sprite.self_modulate, HunterStatus.FROST_TINT), "Frost tints bluish")
	hunter.apply_tower_status(HunterStatus.Kind.WOUND, 0.4, 3.0)
	hunter._apply_phase_look()
	_check(_rgb_equal(hunter.sprite.self_modulate, HunterStatus.FROST_TINT * HunterStatus.WOUND_TINT),
		"Frost + Wound mix")
	hunter.skill_active[HunterSkills.ULTIMATE_SLOT] = 2.0
	hunter.skill_loadout[HunterSkills.ULTIMATE_SLOT] = HunterSkills.Index.PHASE
	hunter._apply_phase_look()
	_near(hunter.sprite.self_modulate.a, Unit.PHASE_ALPHA, "Phase alpha survives the tint")
	hunter._tick_tower_status(5.0)
	hunter.skill_active[HunterSkills.ULTIMATE_SLOT] = 0.0
	hunter._apply_phase_look()
	_check(hunter.sprite.self_modulate.is_equal_approx(Color.WHITE), "tint and alpha clear when both end")
	_check(hunter.modulate.is_equal_approx(Color.WHITE), "the eliminated look on modulate is untouched")
	hunter.get_parent().free()


func _rgb_equal(a: Color, b: Color) -> bool:
	return is_equal_approx(a.r, b.r) and is_equal_approx(a.g, b.g) and is_equal_approx(a.b, b.b)


func _set_research(levels: Dictionary) -> void:
	var entry: Dictionary = GameManager.players[OWNER]
	entry["research"] = levels.duplicate()
	GameManager.players[OWNER] = entry


func _tower(node_name: String) -> Building:
	var tower := TOWER_SCENE.instantiate() as Building
	tower.name = node_name
	tower.owner_peer_id = OWNER
	_holder.add_child(tower)
	tower.global_position = Vector2.ZERO
	tower.state = Building.State.IDLE
	return tower


## A Hunter with physics off (explicit ticks); its own holder so freeing it is easy.
func _hunter(peer_name: String, at: Vector2) -> Unit:
	var holder := Node2D.new()
	add_child(holder)
	var hunter := HUNTER_SCENE.instantiate() as Unit
	hunter.name = peer_name ## Unit reads its peer id from the node name.
	holder.add_child(hunter)
	hunter.global_position = at
	hunter.set_physics_process(false)
	await get_tree().physics_frame
	return hunter


func _free_shots() -> void:
	var host := get_tree().current_scene
	if host == null:
		return
	for child in host.get_children():
		if child is Projectile:
			child.free()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _near(actual: float, expected: float, message: String, eps := 0.001) -> void:
	if absf(actual - expected) > eps:
		_failures.append("%s (got %s expected %s)" % [message, actual, expected])

extends Node
## WP-32: the Hunter's running skills are readable in the world (SkillEffects): Sprint
## afterimages, Breaker sword glow, Frenzy aura, Plunder sparks, Phase shimmer, and a status icon
## row — driven by the replicated skill state, slot-based (any loadout); nothing for Seek.
##   godot --headless --path . res://tests/skills/skill_effects_test.tscn

const HUNTER_SCENE := preload("res://src/units/hunter/hunter.tscn")
const RUNNER_SCENE := preload("res://src/units/runner/runner.tscn")
const EffectsScript := preload("res://src/skills/skill_effects.gd")
const HUNTER_PEER := 1
const RUNNER_PEER := 2

var _failures: PackedStringArray = PackedStringArray()
var _world: Node2D


func _ready() -> void:
	GameManager.prepare_game_test()
	var entry: Dictionary = GameManager.players[HUNTER_PEER]
	entry["role"] = RoleConfig.Role.HUNTER
	GameManager.players[HUNTER_PEER] = entry
	GameManager._set_phase(GameManager.Phase.HUNTER_ACTIVE)
	_world = Node2D.new()
	add_child(_world)

	await _test_default_loadout()
	await _test_other_loadout()
	await _test_dead_hunter_shows_nothing()
	await _test_runner_has_no_effects()
	if _failures.is_empty():
		print("PASS: skill effects")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _test_default_loadout() -> void:
	var hunter := await _spawn_hunter()
	var fx := _effects(hunter)
	if fx == null:
		hunter.free()
		return
	var I := HunterSkills.Index
	var weapon := hunter.get_node(Unit.WEAPON_NODE)
	fx.refresh(0.0)
	_check(_all_hidden(fx), "nothing shows while no skill runs")
	_eq(fx.running_skill_ids(), [], "no status icons at rest")
	hunter.debug_set_level(10)
	for slot in [0, 1, 1, 2, 2]:
		hunter._server_rank_up_skill(slot)

	## Seek: caster-only, no world effect and no icon.
	_check(hunter._server_cast_skill(hunter.slot_of(I.SEEK)), "Seek casts")
	fx.refresh(0.0)
	_check(_all_hidden(fx), "Seek shows nothing in the world")
	_eq(fx.running_skill_ids(), [], "Seek has no status icon")

	## Sprint: afterimages once the trail has a second sample, plus its icon.
	_check(hunter._server_cast_skill(hunter.slot_of(I.SPRINT)), "Sprint casts")
	fx.refresh(0.0)
	_eq(fx.running_skill_ids(), [I.SPRINT], "Sprint shows its icon")
	## The icon row sits above the name label, which the Hunter's bigger body lifts (it used to
	## be drawn inside his health bar): icon bottom (incl. 1.5 px backdrop) above the label top.
	var icons := fx.get_node("StatusIcons") as Node2D
	var icon_bottom := icons.position.y + EffectsScript.ICON_SIZE * 0.5 + 1.5
	_check(icon_bottom <= hunter.name_label.offset_top,
		"status icons sit above the name (icon bottom %.1f, name top %.1f)" % [icon_bottom, hunter.name_label.offset_top])
	_check(hunter.name_label.offset_bottom <= hunter.health_bar.offset_top + 0.01,
		"the name stays above the health bar, so the icons never reach it")
	hunter.global_position += Vector2(40.0, 0.0)
	fx.refresh(EffectsScript.TRAIL_STEP_SECONDS + 0.01)
	_check(fx.layer(EffectsScript.Kind.SPRINT).visible, "Sprint draws afterimages while moving")
	_check(fx.trail_count() >= 2, "the trail keeps samples")

	## Breaker: the sword glows until the strike is used.
	_check(hunter._server_cast_skill(hunter.slot_of(I.BREAKER)), "Breaker arms")
	fx.refresh(0.0)
	_check(fx.is_breaker_glowing(), "armed Breaker makes the sword glow")
	_check(weapon.is_glowing(), "HunterWeapon glows")
	_eq(fx.running_skill_ids(), [I.SPRINT, I.BREAKER], "icons follow the fixed order")
	hunter._consume_breaker(true)
	fx.refresh(0.0)
	_check(not weapon.is_glowing(), "the glow ends with the strike")

	## Frenzy at Lv 6+.
	hunter._server_rank_up_skill(hunter.slot_of(I.FRENZY))
	_check(hunter._server_cast_skill(hunter.slot_of(I.FRENZY)), "Frenzy casts")
	fx.refresh(0.0)
	_check(fx.layer(EffectsScript.Kind.FRENZY).visible, "Frenzy shows its aura")

	## Everything ends with the durations.
	hunter._server_tick_skills(20.0)
	fx.refresh(0.1)
	_check(not fx.layer(EffectsScript.Kind.SPRINT).visible, "afterimages stop with Sprint")
	_check(not fx.layer(EffectsScript.Kind.FRENZY).visible, "the aura stops with Frenzy")
	_check(not fx.running_skill_ids().has(I.SPRINT) and not fx.running_skill_ids().has(I.FRENZY),
		"their icons are gone")
	hunter.free()


func _test_other_loadout() -> void:
	var hunter := await _spawn_hunter()
	var fx := _effects(hunter)
	if fx == null:
		hunter.free()
		return
	var I := HunterSkills.Index
	_check(hunter.server_apply_loadout(PackedInt32Array([I.SPRINT, I.BREAKER, I.PLUNDER, I.PHASE])),
		"non-default loadout")
	hunter.debug_set_level(6)
	hunter._server_rank_up_skill(hunter.slot_of(I.PLUNDER))
	hunter._server_rank_up_skill(hunter.slot_of(I.PHASE))
	_check(hunter._server_cast_skill(hunter.slot_of(I.PLUNDER)), "Plunder casts from slot E")
	fx.refresh(0.0)
	_check(fx.layer(EffectsScript.Kind.PLUNDER).visible, "Plunder shows sparks")
	_check(not fx.layer(EffectsScript.Kind.PHASE).visible, "Phase not yet")
	_check(hunter._server_cast_skill(hunter.slot_of(I.PHASE)), "Phase casts from slot R")
	fx.refresh(0.0)
	_check(fx.layer(EffectsScript.Kind.PHASE).visible, "Phase shows its shimmer")
	_eq(fx.running_skill_ids(), [I.PLUNDER, I.PHASE], "icons for Plunder and Phase")
	hunter._server_tick_skills(20.0)
	fx.refresh(0.0)
	_check(_all_hidden(fx), "all effects end with their durations")
	_eq(fx.running_skill_ids(), [], "no icons left")
	hunter.free()


func _test_dead_hunter_shows_nothing() -> void:
	var hunter := await _spawn_hunter()
	var fx := _effects(hunter)
	if fx == null:
		hunter.free()
		return
	hunter.debug_set_level(6)
	hunter._server_rank_up_skill(HunterSkills.Index.FRENZY)
	hunter._server_cast_skill(HunterSkills.Index.FRENZY)
	fx.refresh(0.0)
	_check(fx.layer(EffectsScript.Kind.FRENZY).visible, "Frenzy aura before death")
	var max_health := hunter.stats.final_value(StatBlock.Stat.MAX_HEALTH)
	hunter.health.take_damage(max_health * 10.0, max_health)
	fx.refresh(0.0)
	_check(_all_hidden(fx), "a dead Hunter shows no effects")
	_eq(fx.running_skill_ids(), [], "and no icons")
	hunter.free()


func _test_runner_has_no_effects() -> void:
	var runner := RUNNER_SCENE.instantiate() as Unit
	runner.name = str(RUNNER_PEER)
	_world.add_child(runner)
	runner.set_physics_process(false)
	await get_tree().physics_frame
	_check(runner.get_node_or_null("SkillEffects") == null, "Runners get no skill effects node")
	runner.free()


func _all_hidden(fx: Node) -> bool:
	for kind in EffectsScript.Kind.values():
		if fx.layer(kind).visible:
			return false
	return not fx.is_breaker_glowing() and not (fx.get_node("StatusIcons") as Node2D).visible


func _effects(hunter: Unit) -> Node:
	var fx := hunter.get_node_or_null("SkillEffects")
	_check(fx != null, "the Hunter gets a SkillEffects node")
	return fx


func _spawn_hunter() -> Unit:
	var unit := HUNTER_SCENE.instantiate() as Unit
	unit.name = str(HUNTER_PEER) ## Unit reads its peer id from the node name.
	_world.add_child(unit)
	unit.set_physics_process(false)
	await get_tree().physics_frame
	return unit


func _eq(actual: Variant, expected: Variant, message: String) -> void:
	## Arrays compare element-wise, so a typed Array[int] equals a plain literal.
	if actual is Array and expected is Array:
		if (actual as Array).size() == (expected as Array).size():
			var same := true
			for i in (actual as Array).size():
				if (actual as Array)[i] != (expected as Array)[i]:
					same = false
			if same:
				return
		_failures.append("%s (got %s, expected %s)" % [message, actual, expected])
		return
	if actual != expected:
		_failures.append("%s (got %s, expected %s)" % [message, actual, expected])


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)

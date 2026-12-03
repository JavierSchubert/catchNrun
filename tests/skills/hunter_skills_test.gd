extends Node
## WP-32: Hunter skill points, ranked skills Q / W / E / R, per-level growth and the XP rules
## (docs/progression_rework.README.md §3). Rules are checked directly; the host flow runs on a
## real Hunter unit (offline peer = host), with physics off and explicit ticks.
##   godot --headless --path . res://tests/skills/hunter_skills_test.tscn

const HUNTER_SCENE := preload("res://src/units/hunter/hunter.tscn")
const WALL_SCENE := preload("res://src/buildings/wall.tscn")
const HUNTER_PEER := 1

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

	_test_point_rules()
	_test_xp_rules()
	await _test_level_growth_and_points()
	await _test_seek_needs_a_rank()
	await _test_seek_reveals_a_clicked_area()
	await _test_sprint()
	await _test_breaker()
	await _test_frenzy_unlocks_at_level_6()
	_test_loadout_rules()
	await _test_plunder()
	await _test_phase()
	await _test_sandbox_tools()
	await _test_instant_build()
	await _test_loadout_via_roster()
	if _failures.is_empty():
		print("PASS: hunter skills")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _test_point_rules() -> void:
	var seek := HunterSkills.Index.SEEK
	var frenzy := HunterSkills.Index.FRENZY
	_eq(HunterSkills.count(), 6, "six skills in the pool")
	_eq(HunterSkills.SLOT_COUNT, 4, "four slots Q / W / E / R")
	_eq(HunterSkills.points_for_level(1), 1, "level 1 already has one skill point")
	_eq(HunterSkills.points_for_level(18), 18, "one point per level")
	## Every possible loadout (3 of 4 basics + 1 of 2 ultimates) costs exactly 18 points.
	for left_out in HunterSkills.BASIC_POOL:
		for ultimate in HunterSkills.ULTIMATE_POOL:
			var basics := HunterSkills.BASIC_POOL.filter(func(id: int) -> bool: return id != left_out)
			var loadout := HunterSkills.loadout_from_choice(basics, ultimate)
			_check(HunterSkills.is_valid_loadout(loadout), "loadout without %d + %d is valid" % [left_out, ultimate])
			var total_ranks := 0
			for skill_id in loadout:
				total_ranks += HunterSkills.def(skill_id).max_rank
			_eq(total_ranks, XpProgress.max_level(), "loadout %s needs one point per level" % loadout)
	## Basic skills: at most ceil(level / 2) ranks.
	_eq(HunterSkills.rank_cap(seek, 1), 1, "basic skill: rank 1 at Lv 1")
	_eq(HunterSkills.rank_cap(seek, 2), 1, "basic skill: still rank 1 at Lv 2")
	_eq(HunterSkills.rank_cap(seek, 3), 2, "basic skill: rank 2 at Lv 3")
	_eq(HunterSkills.rank_cap(seek, 9), 5, "basic skill: rank 5 at Lv 9")
	_eq(HunterSkills.rank_cap(seek, 18), 5, "basic skill never above its max rank")
	## Ultimate: Lv 6 / 11 / 16.
	_eq(HunterSkills.rank_cap(frenzy, 5), 0, "ultimate locked before Lv 6")
	_eq(HunterSkills.rank_cap(frenzy, 6), 1, "ultimate rank 1 at Lv 6")
	_eq(HunterSkills.rank_cap(frenzy, 11), 2, "ultimate rank 2 at Lv 11")
	_eq(HunterSkills.rank_cap(frenzy, 16), 3, "ultimate rank 3 at Lv 16")
	var ranks := HunterSkills.empty_ranks()
	_eq(HunterSkills.unspent_points(ranks, 3), 3, "three unspent points at Lv 3")
	_check(HunterSkills.can_rank_up(ranks, 1, seek), "Lv 1 may learn a basic skill")
	_eq(HunterSkills.rank_up_status(ranks, 5, frenzy), HunterSkills.Status.LEVEL_TOO_LOW,
		"Lv 5 may not learn the ultimate")
	ranks[seek] = 1
	_eq(HunterSkills.rank_up_status(ranks, 1, seek), HunterSkills.Status.LEVEL_TOO_LOW,
		"Lv 1 cannot take Seek to rank 2")
	_eq(HunterSkills.rank_up_status(ranks, 1, HunterSkills.Index.SPRINT), HunterSkills.Status.NO_POINTS,
		"the only point of Lv 1 is spent")
	ranks[seek] = 5
	_eq(HunterSkills.rank_up_status(ranks, 18, seek), HunterSkills.Status.MAX_RANK, "rank 5 is the maximum")
	_check(not HunterSkills.status_text(seek, 1, HunterSkills.Status.LEVEL_TOO_LOW).is_empty(),
		"a locked card says why")


func _test_xp_rules() -> void:
	_near(XpProgress.xp_to_next(1), 200.0, "Lv 1 -> 2 needs 200 XP")
	_near(XpProgress.xp_to_next(2), 240.0, "XP to next grows x1.2 per level")
	_near(XpProgress.xp_for_damage(100.0, true), 15.0, "structures give 0.15 XP per damage")
	_near(XpProgress.xp_for_damage(100.0, false), 100.0, "Runners give 1 XP per damage")
	var capped := XpProgress.apply_gain(17, 0.0, 1.0e9)
	_eq(int(capped.level), XpProgress.max_level(), "XP stops at the max level")
	_near(float(capped.xp), 0.0, "no XP is kept at the max level")
	_near(XpProgress.fill_ratio(XpProgress.max_level(), 0.0), 1.0, "the ring is full at the max level")
	## 0.05 until the 2026-12-02 rebalance (Crystal numbers x10, Hunter income x2).
	_near(GameManager.economy_config.hunter_crystals_per_damage, 1.0, "1.0 Crystals per point of damage")


func _test_level_growth_and_points() -> void:
	var hunter := await _spawn()
	var config := hunter.config
	_near(hunter.stats.final_value(StatBlock.Stat.MAX_HEALTH), 160.0, "a fresh Hunter has 160 HP")
	hunter.grant_xp(XpProgress.xp_to_next(1) + XpProgress.xp_to_next(2) + 0.01)
	_eq(hunter.level, 3, "XP reaches level 3")
	_eq(hunter.unspent_skill_points(), 3, "three points to spend at Lv 3")
	_near(hunter.stats.final_value(StatBlock.Stat.MAX_HEALTH), 160.0 + config.health_per_level * 2.0,
		"+HP per level")
	_near(hunter.stats.final_value(StatBlock.Stat.MELEE_DAMAGE), 22.5 + config.melee_damage_per_level * 2.0,
		"+damage per level")
	_near(hunter.stats.final_value(StatBlock.Stat.HEALTH_REGENERATION), config.base_stats.health_regeneration + config.regen_per_level * 2.0,
		"+regeneration per level")
	_check(not hunter._server_rank_up_skill(HunterSkills.Index.FRENZY), "host rejects the ultimate at Lv 3")
	_check(hunter._server_rank_up_skill(HunterSkills.Index.SEEK), "host accepts Seek rank 1")
	_check(hunter._server_rank_up_skill(HunterSkills.Index.SEEK), "host accepts Seek rank 2 at Lv 3")
	_check(not hunter._server_rank_up_skill(HunterSkills.Index.SEEK), "host rejects Seek rank 3 at Lv 3")
	_check(hunter._server_rank_up_skill(HunterSkills.Index.SPRINT), "the last point goes to Sprint")
	_eq(hunter.unspent_skill_points(), 0, "no point left")
	_check(not hunter._server_rank_up_skill(HunterSkills.Index.BREAKER), "host rejects a rank without a point")
	hunter.free()


func _test_seek_needs_a_rank() -> void:
	var hunter := await _spawn()
	_check(not hunter.seek_is_ready(), "Seek is not ready before it is learned")
	_check(not hunter._server_cast_seek(Vector2.ZERO), "host rejects Seek at rank 0")
	hunter._server_rank_up_skill(HunterSkills.Index.SEEK)
	_check(hunter._server_cast_skill(HunterSkills.Index.SEEK), "Seek casts at rank 1")
	_near(hunter.skill_cooldowns[HunterSkills.Index.SEEK], HunterSkills.def(0).cooldown_at(1),
		"Seek cooldown comes from its rank")
	SeekPresentation.reset()
	hunter.free()


## WP-43: Seek is aimed. The key only arms it; a click casts at the spot; the host reveals an
## area of the rank's radius there for the caster only, ends it after the duration, and keeps
## the target on the map.
func _test_seek_reveals_a_clicked_area() -> void:
	SeekPresentation.reset()
	var hunter := await _spawn()
	var seek := hunter.slot_of(HunterSkills.Index.SEEK)
	hunter._server_rank_up_skill(HunterSkills.Index.SEEK)

	hunter.request_skill(seek)
	_check(SeekPresentation.aiming, "Q arms Seek instead of casting it")
	_near(SeekPresentation.aim_radius, SeekSkill.radius_at(1), "the aim preview shows the rank's radius")
	_near(hunter.skill_cooldowns[seek], 0.0, "arming does not start the cooldown")
	hunter.request_skill(seek)
	_check(not SeekPresentation.aiming, "pressing Q again cancels the aim")
	_check(not SeekPresentation.cast_at(get_tree(), Vector2.ZERO), "a click without aiming casts nothing")

	hunter.request_skill(seek)
	var spot := Vector2(700.0, -400.0)
	_check(SeekPresentation.cast_at(get_tree(), spot), "a click while aiming is consumed")
	_check(not SeekPresentation.aiming, "the cast ends the aim")
	_check(SeekPresentation.reveal_visible_for_local_peer(), "the caster has a reveal")
	_check(SeekPresentation.reveal_center.is_equal_approx(spot), "the reveal is where it was clicked")
	_near(SeekPresentation.reveal_radius, SeekSkill.radius_at(1), "rank 1 reveal radius")
	_near(hunter.skill_cooldowns[seek], SeekSkill.DEF.cooldown_at(1), "the cast starts the cooldown")
	_near(hunter.seek_active_left(), SeekSkill.DEF.duration_at(1), "the reveal runs for the rank's duration")

	hunter._server_tick_seek(SeekSkill.DEF.duration_at(1) + 0.1)
	_check(not SeekPresentation.reveal_visible_for_local_peer(), "the reveal ends after its duration")

	hunter.skill_cooldowns[seek] = 0.0
	SeekPresentation.cooldown_left = 0.0
	_check(hunter._server_cast_seek(Vector2(1.0e5, -1.0e5)), "a cast off the map is accepted")
	_check(Unit.MAP_BOUNDS.grow(0.5).has_point(SeekPresentation.reveal_center), "and clamped onto the map")
	hunter.skill_cooldowns[seek] = 0.0
	_check(not hunter._server_cast_seek(Vector2.INF), "a non-finite target is rejected")

	_check(hunter._bot_seek_target().is_finite(), "the bot always has a Seek target")
	SeekPresentation.reset()
	hunter.free()


func _test_sprint() -> void:
	var hunter := await _spawn()
	var sprint := HunterSkills.Index.SPRINT
	var base_speed := hunter.stats.final_value(StatBlock.Stat.MOVEMENT_SPEED)
	_check(not hunter._server_cast_skill(sprint), "Sprint cannot be cast before it is learned")
	hunter._server_rank_up_skill(sprint)
	_check(hunter._server_cast_skill(sprint), "Sprint casts at rank 1")
	var skill := HunterSkills.def(sprint)
	_near(hunter.stats.final_value(StatBlock.Stat.MOVEMENT_SPEED), base_speed * (1.0 + skill.value_at(1)),
		"Sprint raises movement speed by its rank value")
	_near(hunter.movement.speed, base_speed * (1.0 + skill.value_at(1)), "the movement component follows")
	_check(not hunter._server_cast_skill(sprint), "Sprint is on cooldown right after the cast")
	hunter._server_tick_skills(skill.duration_at(1) + 0.01)
	_near(hunter.stats.final_value(StatBlock.Stat.MOVEMENT_SPEED), base_speed, "the bonus ends with the duration")
	hunter._server_tick_skills(skill.cooldown_at(1))
	_check(hunter.can_cast_skill(sprint), "Sprint is ready again after its cooldown")
	hunter.free()


func _test_breaker() -> void:
	var hunter := await _spawn()
	var breaker := HunterSkills.Index.BREAKER
	var skill := HunterSkills.def(breaker)
	_near(hunter._consume_breaker(true), 1.0, "an unarmed hit has no multiplier")
	hunter._server_rank_up_skill(breaker)
	_check(hunter._server_cast_skill(breaker), "Breaker arms at rank 1")
	_near(hunter._consume_breaker(true), skill.value_at(1) * skill.secondary_at(1),
		"the armed hit on a structure gets both multipliers")
	_near(hunter._consume_breaker(true), 1.0, "the strike is used up after one hit")
	hunter.skill_cooldowns[breaker] = 0.0
	hunter._server_cast_skill(breaker)
	_near(hunter._consume_breaker(false), skill.value_at(1), "on a Runner only the main multiplier applies")
	hunter.skill_cooldowns[breaker] = 0.0
	hunter._server_cast_skill(breaker)
	hunter._server_tick_skills(skill.duration_at(1) + 0.01)
	_near(hunter._consume_breaker(true), 1.0, "an armed strike expires unused")
	hunter.free()


func _test_frenzy_unlocks_at_level_6() -> void:
	var hunter := await _spawn()
	var frenzy := HunterSkills.Index.FRENZY
	var needed := 0.0
	for level in range(1, 6):
		needed += XpProgress.xp_to_next(level)
	## A hair more than the exact sum: float rounding must not leave the last level 0.0001 short.
	hunter.grant_xp(needed + 0.01)
	_eq(hunter.level, 6, "XP reaches level 6")
	var base_attack_speed := hunter.stats.final_value(StatBlock.Stat.ATTACK_SPEED)
	_check(hunter._server_rank_up_skill(frenzy), "the ultimate opens at Lv 6")
	_check(not hunter._server_rank_up_skill(frenzy), "only one ultimate rank at Lv 6")
	_check(hunter._server_cast_skill(frenzy), "Frenzy casts")
	var skill := HunterSkills.def(frenzy)
	_near(hunter.stats.final_value(StatBlock.Stat.ATTACK_SPEED), base_attack_speed * (1.0 + skill.value_at(1)),
		"Frenzy raises attack speed")
	_near(hunter.stats.final_value(StatBlock.Stat.LIFESTEAL_CHANCE), skill.secondary_at(1),
		"Frenzy grants lifesteal chance")
	_near(hunter.stats.final_value(StatBlock.Stat.LIFESTEAL_AMOUNT), skill.extra_at(1),
		"Frenzy grants lifesteal amount")
	hunter._server_tick_skills(skill.duration_at(1) + 0.01)
	_near(hunter.stats.final_value(StatBlock.Stat.ATTACK_SPEED), base_attack_speed, "Frenzy ends")
	hunter.free()


## A loadout = three basics in pool order on Q / W / E + one ultimate on R.
func _test_loadout_rules() -> void:
	var I := HunterSkills.Index
	_check(HunterSkills.is_valid_loadout(HunterSkills.default_loadout()), "the default loadout is valid")
	_check(HunterSkills.is_valid_loadout([I.SPRINT, I.BREAKER, I.PLUNDER, I.PHASE]), "any 3 basics + 1 ultimate")
	_check(not HunterSkills.is_valid_loadout([I.SPRINT, I.SEEK, I.BREAKER, I.FRENZY]), "basics must be in pool order")
	_check(not HunterSkills.is_valid_loadout([I.SEEK, I.SEEK, I.BREAKER, I.FRENZY]), "no skill twice")
	_check(not HunterSkills.is_valid_loadout([I.SEEK, I.FRENZY, I.BREAKER, I.PHASE]), "no ultimate on Q / W / E")
	_check(not HunterSkills.is_valid_loadout([I.SEEK, I.SPRINT, I.BREAKER, I.PLUNDER]), "R must be an ultimate")
	_check(not HunterSkills.is_valid_loadout([I.SEEK, I.SPRINT, I.FRENZY]), "exactly four slots")
	_eq(HunterSkills.sanitize_loadout("nonsense"), HunterSkills.default_loadout(), "garbage falls back to the default")
	_eq(HunterSkills.loadout_from_choice([I.PLUNDER, I.SEEK, I.BREAKER], I.PHASE),
		PackedInt32Array([I.SEEK, I.BREAKER, I.PLUNDER, I.PHASE]), "picks are sorted into pool order")
	_eq(HunterSkills.loadout_from_choice([I.SEEK, I.BREAKER], I.PHASE), PackedInt32Array(),
		"two basics are not a loadout yet")


## Plunder multiplies the Crystals the Hunter earns from damage while it runs.
func _test_plunder() -> void:
	var hunter := await _spawn()
	var I := HunterSkills.Index
	_check(hunter.server_apply_loadout(PackedInt32Array([I.SPRINT, I.BREAKER, I.PLUNDER, I.PHASE])),
		"the host takes a valid loadout")
	var slot := hunter.slot_of(I.PLUNDER)
	_eq(slot, 2, "Plunder sits on E in this loadout")
	_eq(hunter.slot_of(I.SEEK), -1, "Seek is not equipped")
	_check(not hunter.seek_is_ready(), "no Seek without it in the loadout")
	_near(hunter.crystal_multiplier(), 1.0, "no bonus before Plunder runs")
	hunter._server_rank_up_skill(slot)
	_check(hunter._server_cast_skill(slot), "Plunder casts at rank 1")
	var plunder := HunterSkills.def(I.PLUNDER)
	_near(hunter.crystal_multiplier(), plunder.value_at(1), "Plunder multiplies Crystal income")
	var before := GameManager.crystals_for(HUNTER_PEER)
	hunter._award_hunter_crystals(100.0)
	_near(GameManager.crystals_for(HUNTER_PEER) - before,
		100.0 * GameManager.economy_config.hunter_crystals_per_damage * plunder.value_at(1),
		"100 damage pays the boosted Crystals")
	hunter._server_tick_skills(plunder.duration_at(1) + 0.01)
	_near(hunter.crystal_multiplier(), 1.0, "the bonus ends with the duration")
	hunter.free()
	await _test_farm_rate()


## The Hunter's farm rate for the resource bar: Crystals from his hits over the last
## FARM_RATE_WINDOW seconds, per second. No floating number in the world any more.
func _test_farm_rate() -> void:
	var hunter := await _spawn()
	var rate := GameManager.economy_config.hunter_crystals_per_damage
	var window := Unit.FARM_RATE_WINDOW
	_near(hunter.farm_rate, 0.0, "no farm rate before the first hit")
	hunter._award_hunter_crystals(40.0)
	_near(hunter.farm_rate, 40.0 * rate / window, "one hit counts over the whole window")
	hunter._server_tick_farm_rate(window - 0.1)
	_near(hunter.farm_rate, 40.0 * rate / window, "the hit still counts just inside the window")
	hunter._server_tick_farm_rate(0.2)
	_near(hunter.farm_rate, 0.0, "the rate falls to 0 once the hit leaves the window")
	## Steady farming: 22.5 damage every 0.8 s settles at 22.5 * rate / 0.8 per second.
	var interval := 0.8
	for i in 20:
		hunter._award_hunter_crystals(22.5)
		hunter._server_tick_farm_rate(interval)
	var steady := 22.5 * rate / interval
	_check(absf(hunter.farm_rate - steady) <= steady * 0.2,
		"steady farming reads about %s/s (got %s)" % [steady, hunter.farm_rate])
	## Selling in the shop is not income.
	hunter._server_tick_farm_rate(window + 0.1)
	GameManager.grant_crystals(HUNTER_PEER, 500.0)
	hunter._server_tick_farm_rate(0.1)
	_near(hunter.farm_rate, 0.0, "Crystals that are not from hits do not count")
	hunter.free()


## Phase (ultimate): no damage taken, no attacks, see-through, for its duration.
func _test_phase() -> void:
	var hunter := await _spawn()
	var I := HunterSkills.Index
	hunter.server_apply_loadout(PackedInt32Array([I.SEEK, I.SPRINT, I.BREAKER, I.PHASE]))
	hunter.debug_set_level(6)
	var slot := hunter.slot_of(I.PHASE)
	_eq(slot, HunterSkills.ULTIMATE_SLOT, "Phase sits on R")
	_check(hunter._server_rank_up_skill(slot), "Phase opens at Lv 6 like every ultimate")
	var max_health := hunter.stats.final_value(StatBlock.Stat.MAX_HEALTH)
	_check(hunter._server_cast_skill(slot), "Phase casts")
	_check(hunter.is_phased(), "the Hunter is phased")
	_near(hunter.health.take_damage(50.0, max_health), 0.0, "a phased Hunter takes no damage")
	hunter._apply_phase_look()
	_near(hunter.sprite.self_modulate.a, Unit.PHASE_ALPHA, "a phased Hunter is drawn see-through")
	var dummy := Node2D.new()
	hunter.attack.set_explicit_target(dummy)
	hunter._server_combat_tick(0.1)
	_check(hunter.attack.can_swing(), "no swing while phased")
	hunter._server_tick_skills(HunterSkills.def(I.PHASE).duration_at(1) + 0.01)
	_check(not hunter.is_phased(), "Phase ends with its duration")
	_check(hunter.health.take_damage(50.0, max_health) > 0.0, "damage applies again after Phase")
	hunter._apply_phase_look()
	_near(hunter.sprite.self_modulate.a, 1.0, "the Hunter is opaque again")
	hunter.attack.clear_target()
	dummy.free()
	hunter.free()


## Sandbox tools: set the level directly, reset the ranks, switch cooldowns off.
func _test_sandbox_tools() -> void:
	var hunter := await _spawn()
	hunter.debug_set_level(10)
	_eq(hunter.level, 10, "the sandbox sets the level directly")
	_near(hunter.xp, 0.0, "with 0 XP into it")
	_eq(hunter.unspent_skill_points(), 10, "and one point per level")
	_near(hunter.stats.final_value(StatBlock.Stat.MAX_HEALTH), 160.0 + hunter.config.health_per_level * 9.0,
		"the level growth follows")
	for i in 5:
		hunter._server_rank_up_skill(HunterSkills.Index.SPRINT)
	hunter.debug_set_level(3)
	_eq(hunter.skill_rank(HunterSkills.Index.SPRINT), 0, "going below the spent points resets the ranks")
	_eq(hunter.unspent_skill_points(), 3, "all points of Lv 3 are free again")
	hunter._server_rank_up_skill(HunterSkills.Index.SPRINT)
	hunter.server_reset_skills()
	_eq(hunter.unspent_skill_points(), 3, "Reset skills frees every point")
	hunter._server_rank_up_skill(HunterSkills.Index.SPRINT)
	GameManager.debug_no_skill_cooldowns = true
	_check(hunter._server_cast_skill(HunterSkills.Index.SPRINT), "Sprint casts")
	_check(hunter.can_cast_skill(HunterSkills.Index.SPRINT), "no cooldown with the sandbox switch on")
	GameManager.debug_no_skill_cooldowns = false
	hunter._server_tick_skills(10.0)
	hunter._server_cast_skill(HunterSkills.Index.SPRINT)
	_check(not hunter.can_cast_skill(HunterSkills.Index.SPRINT), "the cooldown is back when the switch is off")
	hunter.debug_clear_cooldowns()
	_check(hunter.can_cast_skill(HunterSkills.Index.SPRINT), "turning the switch on clears running cooldowns")
	hunter.free()


## Sandbox "Instant build": a new structure finishes on its next construction tick.
func _test_instant_build() -> void:
	GameManager.debug_instant_build = true
	var wall := WALL_SCENE.instantiate() as Building
	wall.name = "InstantWall"
	wall.owner_peer_id = HUNTER_PEER
	_world.add_child(wall)
	wall._begin_construction(1)
	_check(wall.is_under_construction(), "the wall starts under construction")
	wall.server_tick(0.016)
	_check(not wall.is_under_construction(), "with Instant build it is done on the next tick")
	GameManager.debug_instant_build = false
	wall.free()
	var slow := WALL_SCENE.instantiate() as Building
	slow.name = "SlowWall"
	slow.owner_peer_id = HUNTER_PEER
	_world.add_child(slow)
	slow._begin_construction(1)
	slow.server_tick(0.016)
	_check(slow.is_under_construction(), "without the switch the build time applies")
	slow.free()


## The loadout is picked during the Runner preparation (roster entry, host-checked) and the
## Hunter spawns with it. Runs last: it changes the shared roster entry.
func _test_loadout_via_roster() -> void:
	var I := HunterSkills.Index
	var picked := PackedInt32Array([I.SPRINT, I.BREAKER, I.PLUNDER, I.PHASE])
	GameManager._set_phase(GameManager.Phase.RUNNER_PREPARATION)
	_eq(GameManager.hunter_loadout(HUNTER_PEER), HunterSkills.default_loadout(), "default loadout before a pick")
	_check(not GameManager._apply_hunter_loadout(HUNTER_PEER, PackedInt32Array([I.SEEK, I.SEEK, I.SPRINT, I.FRENZY])),
		"the host rejects an invalid loadout")
	GameManager.request_hunter_loadout(picked)
	_eq(GameManager.hunter_loadout(HUNTER_PEER), picked, "the pick is stored in the roster")
	GameManager._set_phase(GameManager.Phase.HUNTER_ACTIVE)
	_check(not GameManager._apply_hunter_loadout(HUNTER_PEER, HunterSkills.default_loadout()),
		"no change once the Hunter is in the match")
	var hunter := await _spawn()
	_eq(hunter.skill_loadout, picked, "the Hunter spawns with the picked skills")
	hunter.free()
	var entry: Dictionary = GameManager.players[HUNTER_PEER]
	entry["skills"] = HunterSkills.default_loadout()
	GameManager.players[HUNTER_PEER] = entry


func _spawn() -> Unit:
	var unit := HUNTER_SCENE.instantiate() as Unit
	unit.name = str(HUNTER_PEER) ## Unit reads its peer id from the node name.
	_world.add_child(unit)
	unit.set_physics_process(false)
	await get_tree().physics_frame
	return unit


func _eq(actual: Variant, expected: Variant, message: String) -> void:
	if actual != expected:
		_failures.append("%s (got %s, expected %s)" % [message, actual, expected])


func _near(actual: float, expected: float, message: String) -> void:
	if not is_equal_approx(actual, expected):
		_failures.append("%s (got %s, expected %s)" % [message, actual, expected])


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)

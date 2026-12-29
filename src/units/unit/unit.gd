class_name Unit
extends CharacterBody2D
## Placeholder unit shared by the Hunter and Runner scenes.
##
## A local player right-clicks the ground to move, or an enemy to attack.
## The host builds paths, resolves melee swings, and replicates position + health.
## Hunter bots chase the nearest living Runner and attack when in range.

const INTERPOLATION_SPEED := 12.0
const SNAP_DISTANCE := 200.0
const MAP_INSET := 20.0
## Body radius unit.tscn is drawn for; RoleConfig.body_radius scales the look from it (WP-38).
const REFERENCE_BODY_RADIUS := 16.0
## Height of the head above the unit's origin at the reference size; the name and health bar
## above it move with a bigger / smaller body.
const REFERENCE_HEAD_HEIGHT := 40.0
const SPRITE_COUNT := SkinProgress.LOOKS
## A chasing unit looks for a new way once its target has moved this far (px).
const CHASE_REAIM_DISTANCE := 40.0
## Opacity while Hunter Phase runs (WP-32).
const PHASE_ALPHA := 0.4
## Seconds the Hunter's farm rate (resource bar "+X/s") averages his Crystal income over.
const FARM_RATE_WINDOW := 5.0
## Upper bound for one shown swing; the attack interval caps it too.
const SWING_MAX_SECONDS := 0.2
const SKILL_EFFECTS_PATH := "res://src/skills/skill_effects.gd"
## Tower status effects (Frost / Wound) on the Hunter (WP-27 F-7). Stats-only helper, no Unit
## reference, so preloading it creates no cycle.
const HUNTER_STATUS_SCRIPT := preload("res://src/units/status/hunter_status.gd")

## A melee strike starts, on every peer: the 3D model attacks. Never decides damage or timing.
signal swung(target_global: Vector2, duration: float)
## A Runner jumps over a cliff, on every peer. Only for show: the host moves the unit.
signal jumped(from: Vector2, to: Vector2, seconds: float)

@export var config: RoleConfig

var peer_id := 0
var sync_position := Vector2.ZERO
var sync_health := 0.0
## Host-owned progression; replicated for the selection-panel XP ring / level badge.
var level := 1
var xp := 0.0
var stats := StatSheet.new()
## Host-owned Hunter rewards, replicated as accumulated bonuses for client stat sheets.
## Hunter skills Q / W / E / R (WP-32): which pool skill sits in each slot (HunterSkills.Index,
## from the loadout picked during the Runner preparation), and per slot the rank, seconds of
## cooldown left and seconds the effect is still active (Sprint / Frenzy / Plunder / Phase
## running, Breaker armed, Seek arrows shown). Host-set, replicated for the level-up popup,
## the skill bar and the Phase look.
var skill_loadout := PackedInt32Array(HunterSkills.DEFAULT_LOADOUT)
var skill_ranks := PackedInt32Array([0, 0, 0, 0])
var skill_cooldowns := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var skill_active := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
## Host-owned list of purchased Item Shop entry ids (order = inventory slots).
var shop_inventory := PackedStringArray()
## Hunter only: Crystals per second from his hits over the last FARM_RATE_WINDOW seconds.
## Host-computed, replicated for the top resource bar ("+X/s", like a Runner's Mine income).
var farm_rate := 0.0
## Tower status effects on the Hunter (WP-27 F-7, HunterStatus): seconds left and strength
## (0.2 = -20 %). Host-set by Tower hits (apply_tower_status), replicated so every peer applies
## the same stat cuts and draws the same tint.
var status_frost_left := 0.0
var status_frost_value := 0.0
var status_wound_left := 0.0
var status_wound_value := 0.0
var _hunter_status = HUNTER_STATUS_SCRIPT.new()

var _intent := Vector2.ZERO
var _eliminated := false
## Host: the unit that hit this one last, so that the catch counts for him.
var _last_attacker := -1
var _bot_chase_peer_id := -1
## When the hunter bot chases a structure, track by path (buildings have no peer_id).
var _bot_chase_building_path := NodePath()
## Accumulates tiny regen heals so floating numbers do not spam every physics frame.
var _regen_fx_accum := 0.0
## Seconds since this unit last lost health (out-of-combat regen gate).
var _since_damage := 0.0
var _last_health_for_regen := 0.0
var _bot_repath_in := 0.0

@onready var name_label: Label = $NameLabel
@onready var movement: UnitMovement = $Movement
@onready var health: HealthComponent = $Health
@onready var health_bar: HealthBar = $HealthBar
@onready var attack: AttackController = $Attack
@onready var collision_shape: CollisionShape2D = $CollisionShape2D

var _selection_circle: SelectionCircle
var _selection_hovered := false
var _selection_selected := false
var _attack_flash_remaining := 0.0
## Host-only. The unit's command queue, worked front to back: Shift/Ctrl appends, any plain
## command replaces it. An entry is a waypoint {"type": "move", "pos", "attack"} (Shift+RMB,
## Shift+A), an attack {"type": "attack", "target": Node2D} (Shift+RMB on an enemy) or a
## build site from BuildOrder.make() {"type": "build", "key", "anchor", ...}. A running
## action (explicit attack, attack-move, repair) is finished before the queue advances.
var _command_queue: Array[Dictionary] = []
## Host-only. True once anything was appended with Shift/Ctrl since the queue was last
## replaced: only a chain shows its dotted path. A plain placement shows just the site.
var _queue_chained := false
## Host-only. Destination of the last plain right-click move while it is under way. It is
## not a queue entry (no ring / path for a plain move), but a chained command that arrives
## meanwhile turns it into the queue head so the chain runs after it (_adopt_direct_move).
var _direct_move_active := false
var _direct_move_target := Vector2.ZERO
## Local-only dotted path / waypoint rings / build sites for the commanding player. Drawn
## from the host's queue (_receive_command_queue); Shift+RMB waypoints are also predicted.
var _chain_visual: MoveChainVisual
## Host-only. Own structure this Runner is walking to / channelling `repair` on.
var _repair_target: Building = null
var _repair_repath_in := 0.0
## Host-only. Deposit this Runner is walking to / digging at (MineralMining).
var _mine_target: MineralDeposit = null
var _mine_repath_in := 0.0
## Health at the last digging tick: any loss breaks the digging off.
var _mine_health := 0.0
## Share of the current load of Minerals, 0 while not digging. Replicated.
var mining_progress := 0.0
var _build_repath_in := 0.0
## Owner's copy of the queued build sites (sent by the host) for the client-side one-mine
## check and tests. Each entry: {"key": String, "anchor": Vector2i}.
var build_orders_view: Array[Dictionary] = []
## Host-only Hunter Seek timer (see SeekSkill / SeekPresentation).
var _seek_active_left := 0.0
## Bot only: which plateau the next Seek scouts (cycles through the map's plateaus).
var _bot_seek_index := 0
## Local casting Hunter only: cursor preview + reveal ring (top level, world coordinates).
var _seek_overlay: SeekOverlay
var _applied_max_health := 0.0
var _health_initialized := false
## Fixed per-level stat growth (RoleConfig.*_per_level), rebuilt when `level` changes.
var _level_modifiers: Array[StatModifier] = []
var _applied_growth_level := -1
## Host-only: stat modifiers of a running Sprint / Frenzy, by slot.
var _skill_modifiers: Dictionary = {}
## Host-only: recent Crystal gains from hits as Vector2(_farm_clock, amount), and the clock.
var _farm_gains: Array[Vector2] = []
var _farm_clock := 0.0
var _shop_modifiers: Array[StatModifier] = []
var _applied_shop_inventory := PackedStringArray()
## WP-27 Character research on a Runner (RunnerResearchEffects; null for the Hunter).
var _runner_research: RunnerResearchEffects = null
## Host: Dodge Roll timers (DodgeRoll). The dash runs `_dodge_time_left` seconds at
## `_dodge_velocity`, then `_dodge_cooldown_left` blocks the next one.
var _dodge_cooldown_left := 0.0
var _dodge_time_left := 0.0
var _dodge_velocity := Vector2.ZERO
## Owner's machine: Dodge Roll cooldown for the HUD slot, started by the host (_rpc_dodge_started).
var dodge_cooldown_view := 0.0
var dodge_cooldown_total := 0.0
## Every peer: seconds until the next cliff jump, for the HUD slot.
var jump_cooldown_view := 0.0


func _enter_tree() -> void:
	peer_id = name.to_int()
	# The host owns the replicated position. The owner still only sends intent.
	set_multiplayer_authority(1)


func _ready() -> void:
	add_to_group("units")
	add_to_group("clickable")
	_ensure_selection_circle()
	if config == null:
		push_error("Unit %s is missing a role config." % name)
		return
	_apply_body_size()
	_clamp_to_map()
	sync_position = position
	stats.stats_changed.connect(_apply_derived_stats)
	stats.set_base(_base_stats())
	if role() == RoleConfig.Role.HUNTER:
		## Picked during the Runner preparation (GameManager roster entry "skills").
		skill_loadout = GameManager.hunter_loadout(peer_id)
	_apply_level_growth()
	_apply_synced_shop_inventory()
	attack.attack_range = config.attack_range
	attack.acquisition_range = config.acquisition_range
	_apply_derived_stats()
	movement.jump_speed = config.cliff_jump_speed
	movement.jump_cooldown = config.cliff_jump_cooldown
	movement.jumped.connect(_on_movement_jumped)
	health.died.connect(_on_died)
	health.health_changed.connect(_on_health_changed_for_regen)
	if health_bar != null:
		## Player characters always show their HP strip; structures hide theirs when full.
		health_bar.show_when_full = true
		health.health_changed.connect(health_bar.update_for_health)
	health.setup(stats.final_value(StatBlock.Stat.MAX_HEALTH))
	_health_initialized = true
	_last_health_for_regen = health.current
	## Start "out of combat" so opening regen is not gated until the first hit.
	_since_damage = config.regen_delay_after_damage if config != null else 0.0
	sync_health = health.current
	if health_bar != null:
		health_bar.update_for_health(health.current, stats.final_value(StatBlock.Stat.MAX_HEALTH))
	_refresh_label()
	refresh_selection_visual()
	GameManager.players_changed.connect(_on_players_changed)
	if GameManager.is_eliminated(peer_id):
		_apply_eliminated_visual()
	if role() == RoleConfig.Role.HUNTER:
		## WP-32: world effects + status icons for running skills, on every peer.
		## Loaded (not preloaded) so unit.gd and skill_effects.gd do not form a compile cycle.
		add_child(load(SKILL_EFFECTS_PATH).new())
	if role() == RoleConfig.Role.RUNNER:
		## WP-27: Toughness / First Aid / Light Feet / Repair Efficiency from the owner's research.
		_runner_research = RunnerResearchEffects.new(self)
	_notify_selection_manager_ready()


func _base_stats() -> StatBlock:
	if config.base_stats != null:
		return config.base_stats
	var block := StatBlock.new()
	block.movement_speed = config.move_speed
	if config.attack_interval > 0.0:
		block.attack_speed = 1.0 / config.attack_interval
	return block


func _apply_derived_stats() -> void:
	movement.speed = stats.final_value(StatBlock.Stat.MOVEMENT_SPEED)
	var attack_speed := stats.final_value(StatBlock.Stat.ATTACK_SPEED)
	if attack_speed > 0.0:
		attack.attack_interval = 1.0 / attack_speed
	elif config != null and config.attack_interval > 0.0:
		attack.attack_interval = config.attack_interval
	var next_max_health := stats.final_value(StatBlock.Stat.MAX_HEALTH)
	if _health_initialized and _applied_max_health > 0.0 \
			and next_max_health > _applied_max_health and _is_net_server():
		health.heal(next_max_health - _applied_max_health, next_max_health)
		sync_health = health.current
	_applied_max_health = next_max_health


func is_alive() -> bool:
	return not _eliminated and health.is_alive()


func is_attackable() -> bool:
	return is_alive()


func is_clickable() -> bool:
	return is_alive()


func is_player_character() -> bool:
	return true


func is_local_controllable(local_peer_id: int) -> bool:
	return peer_id == local_peer_id and is_alive()


func selection_hit_radius() -> float:
	return _body_radius() * 1.75


func selection_circle_radius() -> float:
	return _body_radius() * 1.45


func set_selection_hover(active: bool) -> void:
	_selection_hovered = active
	refresh_selection_visual()


func set_selection_selected(active: bool) -> void:
	_selection_selected = active
	refresh_selection_visual()


func refresh_selection_visual() -> void:
	_ensure_selection_circle()
	if _selection_circle == null:
		return
	if _attack_flash_remaining > 0.0:
		_selection_circle.configure(selection_circle_radius(), SelectionCircle.COLOR_HUNTER)
		_selection_circle.set_hover(false)
		_selection_circle.set_selected(true)
		return
	var local_id := _local_unique_id()
	_selection_circle.configure(selection_circle_radius(), selection_affinity_color(local_id))
	_selection_circle.set_hover(_selection_hovered and not _selection_selected)
	_selection_circle.set_selected(_selection_selected)


func flash_attack_target_circle(duration := 0.35) -> void:
	## Brief red ring when this unit is the target of an attack command.
	_attack_flash_remaining = maxf(duration, 0.05)
	refresh_selection_visual()


func selection_affinity_color(local_peer_id: int) -> Color:
	if is_local_controllable(local_peer_id):
		return SelectionCircle.COLOR_OWN
	if role() == RoleConfig.Role.HUNTER and not _is_fellow_hunter(local_peer_id):
		return SelectionCircle.COLOR_HUNTER
	return SelectionCircle.COLOR_RUNNER_TEAM


## The Hunter and his Catchers among themselves.
func _is_fellow_hunter(local_peer_id: int) -> bool:
	return role() == RoleConfig.Role.HUNTER and peer_id != local_peer_id \
		and int(GameManager.players.get(local_peer_id, {}).get("role", RoleConfig.Role.RUNNER)) == RoleConfig.Role.HUNTER


## Minimap colors are viewer-relative: own = green, enemies = red, allies = blue.
func minimap_marker_color(local_peer_id: int) -> Color:
	if peer_id == local_peer_id:
		return SelectionCircle.COLOR_OWN
	var local_role := RoleConfig.Role.RUNNER
	if GameManager.players.has(local_peer_id):
		local_role = int(GameManager.players[local_peer_id].get("role", RoleConfig.Role.RUNNER)) as RoleConfig.Role
	if _is_fellow_hunter(local_peer_id):
		return SelectionCircle.COLOR_RUNNER_TEAM
	if local_role == RoleConfig.Role.HUNTER:
		## Hunter sees every Runner as an enemy (red).
		return SelectionCircle.COLOR_HUNTER
	if role() == RoleConfig.Role.HUNTER:
		return SelectionCircle.COLOR_HUNTER
	return SelectionCircle.COLOR_RUNNER_TEAM


func role() -> int:
	return config.role if config != null else RoleConfig.Role.RUNNER


## Team id for vision purposes: the role itself (Runners share one team, the Hunter the other).
func team_role() -> int:
	return role()


## Radius in pixels this unit reveals for its team (RoleConfig.vision_range).
func get_vision_range() -> float:
	return maxf(config.vision_range, 0.0) if config != null else 0.0


## Host-only. Hunters gain XP from the damage they apply (XpProgress.xp_for_damage decides the
## rate per target kind). Runners stay level 1. Every level grants one skill point (HunterSkills)
## and the fixed per-level stat growth (RoleConfig.*_per_level).
## What a fallen Catcher keeps: everything he has learned and bought (match.gd _on_player_returned).
func progress() -> Dictionary:
	return {
		"level": level, "xp": xp, "skill_ranks": skill_ranks.duplicate(), "shop_inventory": shop_inventory.duplicate(),
	}


## Before the unit enters the tree; _ready applies it.
func take_over_progress(kept: Dictionary) -> void:
	for property: String in kept:
		set(property, kept[property])


func grant_xp(amount: float) -> void:
	if not multiplayer.is_server() or amount <= 0.0:
		return
	if role() != RoleConfig.Role.HUNTER:
		return
	var before_level := level
	var result := XpProgress.apply_gain(level, xp, amount)
	level = int(result.level)
	xp = float(result.xp)
	if level > before_level:
		_apply_level_growth()
		GameLog.info(
			"XP",
			"%s reached level %d (%.0f XP into next, %d skill point(s) to spend)" % [
				name_label.text if name_label else str(peer_id),
				level,
				xp,
				unspent_skill_points(),
			]
		)


## --- Hunter skills Q / W / E / R (WP-32, docs/progression_rework.README.md §3) ----------

func unspent_skill_points() -> int:
	if role() != RoleConfig.Role.HUNTER:
		return 0
	return HunterSkills.unspent_points(skill_ranks, level)


## Pool skill id (HunterSkills.Index) in `slot` (0..3 = Q / W / E / R), -1 when out of range.
func skill_id(slot: int) -> int:
	return HunterSkills.id_in_slot(skill_loadout, slot)


func skill_def(slot: int) -> SkillDef:
	return HunterSkills.def(skill_id(slot))


## Slot holding pool skill `id`, -1 when it is not in this Hunter's loadout.
func slot_of(id: int) -> int:
	for slot in skill_loadout.size():
		if skill_loadout[slot] == id:
			return slot
	return -1


func skill_rank(slot: int) -> int:
	return skill_ranks[slot] if slot >= 0 and slot < skill_ranks.size() else 0


func skill_cooldown_left(slot: int) -> float:
	if skill_id(slot) == HunterSkills.Index.SEEK:
		return seek_cooldown_left()
	return skill_cooldowns[slot] if slot >= 0 and slot < skill_cooldowns.size() else 0.0


func skill_active_left(slot: int) -> float:
	if skill_id(slot) == HunterSkills.Index.SEEK:
		return seek_active_left()
	return skill_active[slot] if slot >= 0 and slot < skill_active.size() else 0.0


## Seconds the effect of pool skill `id` still runs (0 when not equipped / not running).
func skill_effect_left(id: int) -> float:
	var slot := slot_of(id)
	return skill_active[slot] if slot >= 0 and slot < skill_active.size() else 0.0


## Phase running: no damage taken (HealthComponent.invulnerable, host) and no attacks.
## Every peer can ask (skill_active / skill_loadout are replicated) — it drives the faded look.
func is_phased() -> bool:
	return skill_effect_left(HunterSkills.Index.PHASE) > 0.0


## Multiplier on Crystals earned from damage: Plunder's rank value while it runs, else 1.
func crystal_multiplier() -> float:
	var slot := slot_of(HunterSkills.Index.PLUNDER)
	if slot < 0 or skill_active[slot] <= 0.0:
		return 1.0
	return maxf(HunterSkills.def(HunterSkills.Index.PLUNDER).value_at(skill_rank(slot)), 1.0)


## Multiplier on melee damage against structures: 1 + STRUCTURE_DAMAGE (Siege Hammer, H-16).
func structure_damage_multiplier() -> float:
	return 1.0 + maxf(stats.final_value(StatBlock.Stat.STRUCTURE_DAMAGE), 0.0)


## Learned, off cooldown, alive Hunter while the Hunter phase runs.
func can_cast_skill(slot: int) -> bool:
	if role() != RoleConfig.Role.HUNTER or not is_alive():
		return false
	if slot < 0 or slot >= HunterSkills.SLOT_COUNT or skill_rank(slot) <= 0 or skill_def(slot) == null:
		return false
	if skill_id(slot) == HunterSkills.Index.SEEK:
		return seek_is_ready()
	if skill_cooldowns[slot] > 0.0:
		return false
	return GameManager.phase == GameManager.Phase.HUNTER_ACTIVE


func request_skill(slot: int) -> void:
	if role() != RoleConfig.Role.HUNTER or not is_inside_tree():
		return
	if skill_id(slot) == HunterSkills.Index.SEEK:
		## WP-43: Seek is aimed. The key / slot only arms it; the next LMB on the world or
		## minimap casts (SeekPresentation.cast_at). Pressing it again while aiming cancels.
		if SeekPresentation.aiming:
			SeekPresentation.cancel_aiming()
		elif peer_id == _local_unique_id():
			SeekPresentation.begin_aiming(SeekSkill.radius_at(skill_rank(slot)))
		return
	var index := slot
	if _is_net_server():
		_server_cast_skill(index)
	else:
		rpc_id(1, "_submit_skill", index)


func request_skill_rank_up(index: int) -> void:
	if role() != RoleConfig.Role.HUNTER or not is_inside_tree():
		return
	if _is_net_server():
		_server_rank_up_skill(index)
	else:
		rpc_id(1, "_submit_skill_rank_up", index)


@rpc("any_peer", "reliable")
func _submit_skill(index: int) -> void:
	if not _is_net_server() or GameManager.sender_id(multiplayer) != peer_id:
		return
	_server_cast_skill(index)


@rpc("any_peer", "reliable")
func _submit_skill_rank_up(index: int) -> void:
	if not _is_net_server() or GameManager.sender_id(multiplayer) != peer_id:
		return
	_server_rank_up_skill(index)


## Host-only. Spends one skill point on `slot` if HunterSkills allows it.
func _server_rank_up_skill(slot: int) -> bool:
	if not _is_net_server() or role() != RoleConfig.Role.HUNTER:
		return false
	if not HunterSkills.can_rank_up(skill_ranks, level, slot, skill_loadout):
		return false
	skill_ranks[slot] += 1
	GameLog.info(
		"SKILL",
		"%s raised %s to rank %d" % [
			name_label.text if name_label else str(peer_id),
			skill_def(slot).display_name,
			skill_ranks[slot],
		]
	)
	return true


## Host-only. Seek has its own targeted flow (_server_cast_seek, at `target`, or at the
## Hunter's own position when none is given); the others are handled here.
func _server_cast_skill(slot: int, target := Vector2.INF) -> bool:
	if not _is_net_server():
		return false
	if skill_id(slot) == HunterSkills.Index.SEEK:
		return _server_cast_seek(global_position if target == Vector2.INF else target)
	if not can_cast_skill(slot):
		return false
	var index := slot
	var skill := skill_def(slot)
	var rank := skill_rank(slot)
	var modifiers: Array[StatModifier] = []
	match skill_id(slot):
		HunterSkills.Index.SPRINT:
			modifiers.append(_skill_modifier(
				StatModifier.Kind.PERCENT, StatBlock.Stat.MOVEMENT_SPEED, skill.value_at(rank)
			))
		HunterSkills.Index.FRENZY:
			modifiers.append(_skill_modifier(
				StatModifier.Kind.PERCENT, StatBlock.Stat.ATTACK_SPEED, skill.value_at(rank)
			))
			modifiers.append(_skill_modifier(
				StatModifier.Kind.FLAT, StatBlock.Stat.LIFESTEAL_CHANCE, skill.secondary_at(rank)
			))
			modifiers.append(_skill_modifier(
				StatModifier.Kind.FLAT, StatBlock.Stat.LIFESTEAL_AMOUNT, skill.extra_at(rank)
			))
	if not modifiers.is_empty():
		_apply_skill_modifiers(index, modifiers)
	## Breaker only arms the next hit for duration_at(rank) seconds (_consume_breaker); Plunder
	## (crystal_multiplier) and Phase (is_phased) only read this timer.
	skill_active[index] = skill.duration_at(rank)
	skill_cooldowns[index] = _skill_cooldown_for(skill, rank)
	_sync_phase_invulnerability()
	GameLog.info(
		"SKILL",
		"%s cast %s (rank %d)" % [name_label.text if name_label else str(peer_id), skill.display_name, rank]
	)
	return true


## Cooldown after a cast; 0 while the sandbox "No skill cooldowns" switch is on.
func _skill_cooldown_for(skill: SkillDef, rank: int) -> float:
	if GameManager.debug_no_skill_cooldowns:
		return 0.0
	return skill.cooldown_at(rank)


## Host-only. Counts down cooldowns and running effects; an effect that ends drops its modifiers.
func _server_tick_skills(delta: float) -> void:
	for slot in HunterSkills.SLOT_COUNT:
		if skill_id(slot) == HunterSkills.Index.SEEK:
			continue
		if skill_cooldowns[slot] > 0.0:
			skill_cooldowns[slot] = maxf(skill_cooldowns[slot] - delta, 0.0)
		if skill_active[slot] > 0.0:
			skill_active[slot] = maxf(skill_active[slot] - delta, 0.0)
			if skill_active[slot] <= 0.0:
				_clear_skill_modifiers(slot)
	_sync_phase_invulnerability()


## Host-only. Phase -> HealthComponent.invulnerable (towers and melee then apply 0 damage).
func _sync_phase_invulnerability() -> void:
	if health != null:
		health.invulnerable = is_phased()


## Host-only. Turns damage this Hunter applied into Crystals (GameManager owns the rate);
## Plunder multiplies it while it runs. The amount feeds the farm rate.
func _award_hunter_crystals(applied: float) -> void:
	GameManager.match_stats.add(peer_id, MatchStats.Stat.DAMAGE, applied)
	var granted := GameManager.award_damage_crystals(peer_id, applied * crystal_multiplier())
	if granted > 0.0:
		_farm_gains.append(Vector2(_farm_clock, granted))
	_refresh_farm_rate()


## Host-only. Advances the farm-rate clock and drops gains older than FARM_RATE_WINDOW.
func _server_tick_farm_rate(delta: float) -> void:
	_farm_clock += delta
	_refresh_farm_rate()


## farm_rate = Crystals from hits in the last FARM_RATE_WINDOW seconds / FARM_RATE_WINDOW.
## Shown in the top resource bar like a Mine's income ("+1.4/s"); 0 a few seconds after the
## last paying hit. Only damage counts — shop refunds are not income.
func _refresh_farm_rate() -> void:
	while not _farm_gains.is_empty() and _farm_clock - _farm_gains[0].x >= FARM_RATE_WINDOW:
		_farm_gains.pop_front()
	var total := 0.0
	for gain in _farm_gains:
		total += gain.y
	farm_rate = total / FARM_RATE_WINDOW


## Host-only. Breaker: the armed multiplier for this hit (1.0 when not armed); disarms it.
func _consume_breaker(against_structure: bool) -> float:
	var index := slot_of(HunterSkills.Index.BREAKER)
	if index < 0 or skill_active[index] <= 0.0:
		return 1.0
	skill_active[index] = 0.0
	var skill := skill_def(index)
	var rank := skill_rank(index)
	var multiplier := skill.value_at(rank)
	if against_structure:
		multiplier *= skill.secondary_at(rank)
	return multiplier


func _skill_modifier(kind: StatModifier.Kind, stat: StatBlock.Stat, value: float) -> StatModifier:
	var modifier := StatModifier.new()
	modifier.kind = kind
	modifier.stat = stat
	modifier.value = value
	modifier.source = "skill"
	return modifier


func _apply_skill_modifiers(index: int, modifiers: Array[StatModifier]) -> void:
	_clear_skill_modifiers(index)
	_skill_modifiers[index] = modifiers
	for modifier in modifiers:
		stats.add_modifier(modifier)


func _clear_skill_modifiers(index: int) -> void:
	var modifiers: Array = _skill_modifiers.get(index, [])
	for modifier in modifiers:
		stats.remove_modifier(modifier)
	_skill_modifiers.erase(index)


## Fixed per-level growth (RoleConfig.*_per_level) as FLAT modifiers; rebuilt only when `level`
## changed. Host and clients run it, so every peer shows the same stats.
func _apply_level_growth() -> void:
	if config == null or level == _applied_growth_level:
		return
	for modifier in _level_modifiers:
		stats.remove_modifier(modifier)
	_level_modifiers.clear()
	_applied_growth_level = level
	var steps := float(maxi(level - 1, 0))
	_add_level_modifier(StatBlock.Stat.MAX_HEALTH, config.health_per_level * steps)
	_add_level_modifier(StatBlock.Stat.MELEE_DAMAGE, config.melee_damage_per_level * steps)
	_add_level_modifier(StatBlock.Stat.HEALTH_REGENERATION, config.regen_per_level * steps)


## Host-only. Takes a new loadout (picked in the sandbox, or applied at spawn): ranks,
## cooldowns and running effects start over, so no point is lost or carried across skills.
func server_apply_loadout(loadout: PackedInt32Array) -> bool:
	if not _is_net_server() or role() != RoleConfig.Role.HUNTER:
		return false
	if not HunterSkills.is_valid_loadout(loadout):
		return false
	_reset_skill_state()
	skill_loadout = PackedInt32Array(loadout)
	GameLog.info("SKILL", "%s skills: %s" % [
		name_label.text if name_label else str(peer_id), _loadout_names(),
	])
	return true


## Host-only. All ranks back to 0 (points become unspent), no cooldowns, no running effects.
func server_reset_skills() -> void:
	if not _is_net_server():
		return
	_reset_skill_state()


## Host-only sandbox tool (game/sandbox/sandbox_panel.gd): jump to `target_level` with 0 XP.
## Going down resets the ranks, since the spent points may exceed the new level's points.
func debug_set_level(target_level: int) -> void:
	if not _is_net_server() or role() != RoleConfig.Role.HUNTER:
		return
	var clamped := clampi(target_level, 1, XpProgress.max_level())
	if clamped < level and HunterSkills.spent_points(skill_ranks) > HunterSkills.points_for_level(clamped):
		_reset_skill_state()
	level = clamped
	xp = 0.0
	_apply_level_growth()
	GameLog.info("SANDBOX", "%s set to level %d" % [name_label.text if name_label else str(peer_id), level])


## Sandbox tool (SandboxBalanceTuner.apply_live). Re-seeds what this unit took from its
## RoleConfig when it spawned: the stat sheet's base block, the per-level growth and the attack
## reach. Shop items, skills and research stay as they are — they are modifiers on top of the
## base and never need rebuilding. Current health keeps its share of max health, so raising the
## Hunter's HP in the balance editor does not heal him mid-fight.
func debug_refresh_from_config() -> void:
	if config == null:
		return
	## The share is taken against the max HP last applied, not the sheet: the StatBlock is the
	## shared balance instance and already holds the edited value when this runs, so the sheet
	## would make a full-health Runner look hurt (100 / 150) after a max-health edit.
	var before_max := _applied_max_health if _applied_max_health > 0.0 \
		else stats.final_value(StatBlock.Stat.MAX_HEALTH)
	var share := clampf(health.current / before_max, 0.0, 1.0) if before_max > 0.0 else 1.0
	stats.set_base(_base_stats())
	## Force a rebuild even though `level` did not change: the per-level values may have.
	_applied_growth_level = -1
	_apply_level_growth()
	attack.attack_range = config.attack_range
	attack.acquisition_range = config.acquisition_range
	_apply_derived_stats()
	## A fallen character is left alone: health.setup() would revive it and the take_damage
	## below would fire `died` a second time, eliminating the player twice.
	if _health_initialized and health.is_alive() and _is_net_server():
		var maximum := stats.final_value(StatBlock.Stat.MAX_HEALTH)
		health.setup(maximum)
		if share < 1.0:
			health.take_damage(maximum * (1.0 - share), maximum)
		sync_health = health.current
		_applied_max_health = maximum


## Host-only sandbox tool ("No skill cooldowns" switch): every running cooldown ends now.
func debug_clear_cooldowns() -> void:
	if not _is_net_server():
		return
	for slot in HunterSkills.SLOT_COUNT:
		skill_cooldowns[slot] = 0.0
	if peer_id == _local_unique_id():
		SeekPresentation.cooldown_left = 0.0


func _reset_skill_state() -> void:
	for slot in HunterSkills.SLOT_COUNT:
		_clear_skill_modifiers(slot)
	skill_ranks = HunterSkills.empty_ranks()
	skill_cooldowns = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	skill_active = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	_seek_active_left = 0.0
	if peer_id == _local_unique_id():
		SeekPresentation.cooldown_left = 0.0
	_sync_phase_invulnerability()


func _loadout_names() -> String:
	var names: PackedStringArray = []
	for slot in HunterSkills.SLOT_COUNT:
		var skill := skill_def(slot)
		names.append("%s %s" % [HunterSkills.CAST_LABELS[slot], skill.display_name if skill else "?"])
	return ", ".join(names)


## Every peer: a phased Hunter is shown see-through, a Frosted / Wounded one tinted (WP-27 F-7).
## RGB = status tint, A = Phase; the 3D model shows it.
func appearance() -> Color:
	var color := status_tint()
	color.a = PHASE_ALPHA if is_phased() else 1.0
	return color


## --- Tower status effects on the Hunter (WP-27 F-7, HunterStatus) -----------------------

## Host-only. A Tower shot applies / refreshes Frost or Wound (HunterStatus.Kind) with
## `strength` for `duration` seconds; the stronger of a running and a new one wins.
func apply_tower_status(kind: int, strength: float, duration: float) -> void:
	if not _is_net_server() or role() != RoleConfig.Role.HUNTER or not is_alive():
		return
	if strength <= 0.0 or duration <= 0.0:
		return
	if kind == HUNTER_STATUS_SCRIPT.Kind.FROST:
		var frost: Vector2 = HUNTER_STATUS_SCRIPT.refreshed(status_frost_left, status_frost_value, strength, duration)
		status_frost_left = frost.x
		status_frost_value = frost.y
	elif kind == HUNTER_STATUS_SCRIPT.Kind.WOUND:
		var wound: Vector2 = HUNTER_STATUS_SCRIPT.refreshed(status_wound_left, status_wound_value, strength, duration)
		status_wound_left = wound.x
		status_wound_value = wound.y
	else:
		return
	_hunter_status.sync(stats, frost_strength(), wound_strength())


## Active Frost / Wound strength (0 when the effect is not running).
func frost_strength() -> float:
	return status_frost_value if status_frost_left > 0.0 else 0.0


func wound_strength() -> float:
	return status_wound_value if status_wound_left > 0.0 else 0.0


## Tint for the running status effects (white = none).
func status_tint() -> Color:
	return HUNTER_STATUS_SCRIPT.tint(frost_strength() > 0.0, wound_strength() > 0.0)


## Every peer: the host counts the timers down; everyone mirrors the replicated strengths into
## stat modifiers (movement / attack speed, regeneration, lifesteal chance).
func _tick_tower_status(delta: float) -> void:
	if _is_net_server():
		if status_frost_left > 0.0:
			status_frost_left = maxf(status_frost_left - delta, 0.0)
			if status_frost_left <= 0.0:
				status_frost_value = 0.0
		if status_wound_left > 0.0:
			status_wound_left = maxf(status_wound_left - delta, 0.0)
			if status_wound_left <= 0.0:
				status_wound_value = 0.0
	_hunter_status.sync(stats, frost_strength(), wound_strength())


func _add_level_modifier(stat: StatBlock.Stat, value: float) -> void:
	if is_zero_approx(value):
		return
	var modifier := StatModifier.new()
	modifier.kind = StatModifier.Kind.FLAT
	modifier.stat = stat
	modifier.value = value
	modifier.source = "level"
	_level_modifiers.append(modifier)
	stats.add_modifier(modifier)


## Hunter Seek (WP-43): reveal a small area around `target` for this Hunter (SeekSkill).
func request_seek(target: Vector2) -> void:
	if role() != RoleConfig.Role.HUNTER or not is_inside_tree():
		return
	if _is_net_server():
		_server_cast_seek(target)
	else:
		rpc_id(1, "_submit_seek", target)


func seek_cooldown_left() -> float:
	## Prefer local presentation timer for the casting peer's UI.
	var slot := slot_of(HunterSkills.Index.SEEK)
	if slot < 0:
		return 0.0
	if peer_id == _local_unique_id() and SeekPresentation.cooldown_left > 0.0:
		return SeekPresentation.cooldown_left
	return skill_cooldowns[slot]


func seek_active_left() -> float:
	if peer_id == _local_unique_id() and SeekPresentation.active_left > 0.0:
		return SeekPresentation.active_left
	return _seek_active_left


func seek_is_ready() -> bool:
	return skill_rank(slot_of(HunterSkills.Index.SEEK)) > 0 and seek_cooldown_left() <= 0.0 \
		and SeekSkill.can_cast(self)


## Portrait ring fill 0–1. Runners always show a full violet ring at level 1.
func xp_fill_ratio() -> float:
	if role() == RoleConfig.Role.RUNNER:
		return 1.0
	return XpProgress.fill_ratio(level, xp)


## Picture for the HUD.
func portrait() -> Texture2D:
	return ModelPictures.portrait(look(), role())


## The skin the player chose for this role (SkinScreen).
func look() -> int:
	return GameManager.skin_of(peer_id, role())


func can_attack() -> bool:
	return is_alive() and stats.final_value(StatBlock.Stat.MELEE_DAMAGE) > 0.0


func issue_move(destination: Vector2) -> void:
	## Player move: cancels attack / attack-move / chain and shows the blue ground marker.
	if not _can_issue_commands():
		return
	_shop_visit = null
	_clear_chain_visual()
	_request_move(destination)
	_show_move_click_marker(destination)


func issue_chain_append(destination: Vector2) -> void:
	## Shift+RMB waypoint (green). Any controllable unit can chain.
	if not _can_issue_commands():
		return
	var clamped := _clamp_map_position(destination)
	_ensure_chain_visual()
	if _chain_visual != null:
		_chain_visual.append_waypoint(clamped, MoveChainVisual.MOVE_COLOR)
	_request_chain_append(clamped)


func issue_attack_chain_append(destination: Vector2) -> void:
	## Shift+A+LMB waypoint (red). Continues an existing green/red chain.
	if not _can_issue_commands() or not can_attack():
		return
	var clamped := _clamp_map_position(destination)
	_ensure_chain_visual()
	if _chain_visual != null:
		_chain_visual.append_waypoint(clamped, MoveChainVisual.ATTACK_COLOR)
	_request_chain_append(clamped, true)


func issue_attack_move(destination: Vector2) -> void:
	if not _can_issue_commands() or not can_attack():
		return
	_shop_visit = null
	_clear_chain_visual()
	_request_attack_move(destination)
	_show_attack_click_marker_at(destination)


func _exit_tree() -> void:
	## Stop ticking before the MultiplayerAPI is torn down during scene resets.
	set_physics_process(false)
	set_process_unhandled_input(false)
	_clear_chain_visual()


func _multiplayer_ready() -> bool:
	return is_inside_tree() and multiplayer != null


func _is_net_server() -> bool:
	return _multiplayer_ready() and multiplayer.is_server()


func _local_unique_id() -> int:
	return GameManager.local_peer_id()


func _unhandled_input(event: InputEvent) -> void:
	if not _multiplayer_ready():
		return
	if peer_id != _local_unique_id() or not LaunchOptions.bot_role.is_empty():
		return
	if not is_alive() or not _movement_allowed():
		return
	if event is InputEventKey and _handle_skill_hotkey(event as InputEventKey):
		return
	if event is InputEventKey and _handle_dodge_hotkey(event as InputEventKey):
		return
	if not _can_issue_commands():
		return
	if not event is InputEventMouseButton:
		return
	var click := event as InputEventMouseButton
	if not click.pressed or click.button_index != MOUSE_BUTTON_RIGHT:
		return
	if _build_mode_armed():
		## The building UI owns RMB (cancel placement) while a structure is armed.
		return
	if _item_shop_ui_open():
		## Safety net: the shop dock closes on every RMB in its _input (WP-40), before this
		## runs, so the click still moves. Only a dock that stayed open (RMB on the dock) lands here.
		return
	var world_pos := WorldView.mouse(self)
	var chain_modifier_held := SelectionManager.is_chain_modifier_held(click)
	## One decision for the click and the cursor (RmbIntent, CursorManager).
	var intent := RmbIntent.under_mouse(get_viewport(), world_pos, rmb_intent_at.bind(chain_modifier_held))
	var target: Node = intent["target"]
	## Every new command drops a walk to the shop.
	_shop_visit = null
	if chain_modifier_held:
		if RmbIntent.performs(intent, RmbIntent.Kind.ATTACK):
			issue_chain_attack(target as Node2D)
		else:
			issue_chain_append(world_pos)
		get_viewport().set_input_as_handled()
		return
	if RmbIntent.performs(intent, RmbIntent.Kind.SHOP):
		_visit_item_shop(target as ItemShop)
	elif RmbIntent.performs(intent, RmbIntent.Kind.ATTACK) and target is Unit:
		## Attack only — cancels any active move chain.
		_clear_chain_visual()
		_request_attack(target as Unit)
		_show_attack_click_marker_on(target as Node2D)
	elif RmbIntent.performs(intent, RmbIntent.Kind.ATTACK):
		## Hunter RMB on a structure: explicit target (same combat path as A-move acquire).
		_clear_chain_visual()
		_request_attack_building(target as Node2D)
		_show_attack_click_marker_on(target as Node2D)
	elif RmbIntent.performs(intent, RmbIntent.Kind.REPAIR):
		## Runner RMB on an own damaged structure = repair (RepairSkill).
		_clear_chain_visual()
		_request_repair(target as Building)
		MoveClickMarker.spawn_on(target as Node2D, MoveClickMarker.REPAIR_COLOR)
	elif RmbIntent.performs(intent, RmbIntent.Kind.MINE):
		_clear_chain_visual()
		_request_mine(target as MineralDeposit)
		MoveClickMarker.spawn_on(target as Node2D, MineralDeposit.COLOR)
	elif RmbIntent.performs(intent, RmbIntent.Kind.RESEARCH):
		## Runner RMB on an own built Research Center opens its research (like the shop).
		_open_research(target as Building)
	else:
		## Ground RMB (or a greyed "not here" target) cancels chain / attack and walks there.
		_clear_chain_visual()
		_request_move(world_pos)
		_show_move_click_marker(world_pos)
	get_viewport().set_input_as_handled()


## What a right-click at `world_pos` does for this unit (RmbIntent). The click handler above and
## CursorManager both read it, so the cursor always shows what the click will do.
## Priority: shop in reach > enemy (if this unit can attack) > repair > research > shop out of
## reach (walks there and opens it) > greyed variants (own structure that needs no repair,
## unfinished Research Center) > mineral deposit > move. With the chain modifier only attack or move apply (Shift/Ctrl + RMB queues).
func rmb_intent_at(world_pos: Vector2, chain := false) -> Dictionary:
	var attacker := can_attack()
	if chain:
		if attacker:
			var chain_enemy: Node2D = _clickable_enemy_at(world_pos)
			if chain_enemy == null:
				chain_enemy = _clickable_enemy_building_at(world_pos)
			if chain_enemy != null:
				return RmbIntent.make(RmbIntent.Kind.ATTACK, chain_enemy)
		return RmbIntent.move()
	var shop := _item_shop_at(world_pos)
	if shop != null and in_shop_range(shop):
		return RmbIntent.make(RmbIntent.Kind.SHOP, shop)
	var target := _clickable_enemy_at(world_pos)
	if attacker and target != null:
		return RmbIntent.make(RmbIntent.Kind.ATTACK, target)
	## An enemy only outranks the structure for a unit that can actually attack it: a Runner
	## repairing a wall under attack clicks right next to the Hunter.
	if attacker:
		var building_target := _clickable_enemy_building_at(world_pos)
		if building_target != null:
			return RmbIntent.make(RmbIntent.Kind.ATTACK, building_target)
	var structure := _repairable_structure_at(world_pos)
	if structure != null:
		return RmbIntent.make(RmbIntent.Kind.REPAIR, structure)
	var own := _own_structure_at(world_pos)
	if own != null and own.is_research_center():
		return RmbIntent.make(RmbIntent.Kind.RESEARCH, own, own.state != Building.State.UNDER_CONSTRUCTION)
	if shop != null:
		return RmbIntent.make(RmbIntent.Kind.SHOP, shop)
	if own != null:
		return RmbIntent.make(RmbIntent.Kind.REPAIR, own, false)
	if role() == RoleConfig.Role.RUNNER:
		var deposit := MineralMining.known_at(get_tree(), world_pos)
		if deposit != null:
			return RmbIntent.make(RmbIntent.Kind.MINE, deposit, MineralMining.is_unlocked(peer_id))
	return RmbIntent.move()


func _physics_process(delta: float) -> void:
	if _eliminated or not _multiplayer_ready():
		return

	_tick_attack_flash(delta)
	_apply_level_growth()
	_tick_tower_status(delta)
	_tick_runner_research(delta)
	if peer_id == _local_unique_id() and role() == RoleConfig.Role.HUNTER:
		SeekPresentation.tick(delta)
		_ensure_seek_overlay()

	if _is_bot():
		_bot_tick()
	_tick_shop_visit()

	if _is_net_server():
		_tick_hit_numbers(delta)
		if not _movement_allowed() or not is_alive():
			_intent = Vector2.ZERO
			movement.clear_order()
			attack.clear_target()
			_clear_command_queue()
			_stop_channels()
			_seek_active_left = 0.0
		else:
			_server_combat_tick(delta)
			## A running Dodge Roll (WP-27) replaces normal movement for its few frames.
			if not _server_tick_dodge(delta):
				if not movement.has_order():
					movement.intent = _intent
				movement.apply(self)
			## After applying motion, advance the command queue (next waypoint / build site).
			_server_tick_queue(delta)
			_clamp_to_map()
		sync_position = position
		sync_health = health.current
	else:
		_follow_sync_position(delta)
		_clamp_to_map()
		_apply_synced_shop_inventory()
		_apply_synced_health()


func _tick_attack_flash(delta: float) -> void:
	if _attack_flash_remaining <= 0.0:
		return
	_attack_flash_remaining = maxf(_attack_flash_remaining - delta, 0.0)
	if _attack_flash_remaining <= 0.0:
		refresh_selection_visual()


## Hunter bot decisions (WP-32): preloaded so unit.gd does not depend on the class cache.
const HUNTER_BOT_BRAIN := preload("res://src/units/bot/hunter_bot_brain.gd")
## Bot only: distance the Hunter bot runs away while Phase is active.
const BOT_PHASE_RETREAT := 320.0

var _bot_brain: HUNTER_BOT_BRAIN

## Own unit only: the shop it walks to after a right-click on it; the shop opens on arrival.
var _shop_visit: ItemShop = null
## Extra gap (px) the host allows beyond the shop's reach when it checks a purchase.
const SHOP_TRADE_SLACK := 60.0


## Hunter bot: the target is looked up this often, with at most so many ways searched.
const BOT_TARGET_SECONDS := 1.0
const BOT_WAYS := 12
var _bot_target_kept: Node2D
var _bot_target_age := 0.0
## Bot only: plays a Runner of the host (GameManager.is_ai).
var _runner_bot: RunnerBot


## This unit is played by this machine's bot: a bot process (--bot=...), or a computer player,
## which the host plays.
func _is_bot() -> bool:
	return (peer_id == _local_unique_id() and not LaunchOptions.bot_role.is_empty()) \
		or (GameManager.is_ai(peer_id) and _is_net_server())


## The computer player of this Runner, null for everybody else.
func runner_bot() -> RunnerBot:
	return _runner_bot


func _bot_tick() -> void:
	if not is_alive() or not _movement_allowed():
		return
	if config.role == RoleConfig.Role.HUNTER:
		_hunter_bot_tick()
	elif GameManager.is_ai(peer_id):
		if _runner_bot == null:
			_runner_bot = RunnerBot.new(self)
		_runner_bot.tick(get_physics_process_delta_time())
	else:
		var direction := _runner_bot_direction()
		if _is_net_server():
			_intent = direction
		else:
			_submit_input.rpc_id(1, direction)


func _hunter_bot_chase() -> void:
	var target := _bot_target()
	if target == null:
		_bot_chase_peer_id = -1
		_bot_chase_building_path = NodePath()
		return
	_bot_repath_in = maxf(_bot_repath_in - get_physics_process_delta_time(), 0.0)
	var in_range := attack.in_attack_range(global_position, target)
	var retarget := false
	if target is Unit:
		var unit := target as Unit
		retarget = unit.peer_id != _bot_chase_peer_id
		_bot_chase_peer_id = unit.peer_id
		_bot_chase_building_path = NodePath()
	else:
		var path := target.get_path()
		retarget = path != _bot_chase_building_path
		_bot_chase_building_path = path
		_bot_chase_peer_id = -1
	if in_range:
		_bot_repath_in = 0.0
		if _is_net_server():
			movement.clear_order()
			_intent = Vector2.ZERO
			attack.set_explicit_target(target)
		elif retarget:
			_bot_submit_attack(target)
		return
	var needs_path := retarget or _bot_repath_in <= 0.0 \
		or (_is_net_server() and not movement.has_order())
	if not needs_path:
		return
	_bot_repath_in = 0.35
	var destination := _combat_approach_point(target)
	if _is_net_server():
		attack.set_explicit_target(target)
		movement.order_move(global_position, destination)
	else:
		_bot_submit_attack(target)
		_submit_move_order.rpc_id(1, destination, false)


func _bot_submit_attack(target: Node2D) -> void:
	if target is Unit:
		_submit_attack_target.rpc_id(1, (target as Unit).peer_id)
	else:
		_submit_attack_building.rpc_id(1, target.get_path())


## Hunter bot (WP-32): spends skill points, casts skills, shops between fights and otherwise
## chases (_hunter_bot_chase). HunterBotBrain decides; this only carries it out through the
## public request paths, so it works the same as host or client.
func _hunter_bot_tick() -> void:
	if _bot_brain == null:
		_bot_brain = HUNTER_BOT_BRAIN.new()
	_bot_brain.tick(get_physics_process_delta_time())
	_bot_brain.note_health(health.current)
	var target := _bot_target()
	if _bot_brain.ready_to_decide() and GameManager.phase == GameManager.Phase.HUNTER_ACTIVE:
		_bot_decide(target)
	if is_phased():
		_bot_retreat_from(target)
		return
	if _bot_brain.needs_rest(health.current / stats.final_value(StatBlock.Stat.MAX_HEALTH)) and _bot_item_shop() != null:
		_bot_rest_tick()
		return
	if _bot_brain.is_shopping():
		_bot_shop_tick()
		return
	_hunter_bot_chase()


func _bot_decide(target: Node2D) -> void:
	var rank_slot := HUNTER_BOT_BRAIN.rank_up_slot(skill_ranks, level, skill_loadout)
	if rank_slot >= 0:
		request_skill_rank_up(rank_slot)
	var situation := _bot_situation(target)
	var castable: Array = []
	for slot in HunterSkills.SLOT_COUNT:
		castable.append(can_cast_skill(slot))
	var cast_slot := HUNTER_BOT_BRAIN.cast_slot(skill_loadout, castable, situation)
	if cast_slot >= 0:
		if skill_id(cast_slot) == HunterSkills.Index.SEEK:
			request_seek(_bot_seek_target())
		else:
			request_skill(cast_slot)
	if _bot_brain.consider_shopping(
		ShopCatalog.items_for_role(role()),
		shop_inventory,
		GameManager.crystals_for(peer_id),
		HUNTER_BOT_BRAIN.in_fight(situation),
		_bot_item_shop() != null
	):
		_bot_repath_in = 0.0
		GameLog.info("BOT", "%s goes shopping" % (name_label.text if name_label else str(peer_id)))


## Bot Seek target: the plateaus in turn (where Runners build their bases), without peeking at
## Runner positions; the map centre without a ArenaMap.
func _bot_seek_target() -> Vector2:
	var map := ArenaMap.find_in(get_tree())
	if map == null or map.ramp_count() <= 0:
		return PlateauMap.world_bounds().get_center()
	_bot_seek_index = (_bot_seek_index % map.ramp_count()) + 1
	var point := map.plateau_point(_bot_seek_index)
	return point if point != Vector2.INF else PlateauMap.world_bounds().get_center()


func _bot_situation(target: Node2D) -> Dictionary:
	var maximum := stats.final_value(StatBlock.Stat.MAX_HEALTH)
	var ratio := health.current / maximum if maximum > 0.0 else 1.0
	if target == null:
		return HUNTER_BOT_BRAIN.situation(false, false, false, INF, false, ratio, _bot_brain.recently_damaged())
	return HUNTER_BOT_BRAIN.situation(
		true,
		target is Unit,
		target is Building,
		global_position.distance_to(target.global_position),
		attack.in_attack_range(global_position, target),
		ratio,
		_bot_brain.recently_damaged()
	)


## Walks to the central Item Shop, buys the cheapest affordable next item level (one every
## BUY_INTERVAL) and ends the trip when nothing is affordable any more, on damage, or after
## SHOP_TIMEOUT. The host validates and charges every purchase.
func _bot_shop_tick() -> void:
	var shop := _bot_item_shop()
	if shop == null or _bot_brain.shop_timed_out() or _bot_brain.recently_damaged():
		_bot_brain.finish_shopping()
		return
	if in_shop_range(shop):
		var item_id := HUNTER_BOT_BRAIN.next_purchase(
			ShopCatalog.items_for_role(role()), shop_inventory, GameManager.crystals_for(peer_id)
		)
		if item_id.is_empty():
			_bot_brain.finish_shopping()
			GameLog.info("BOT", "%s done shopping" % (name_label.text if name_label else str(peer_id)))
			return
		if _bot_brain.ready_to_buy():
			request_shop_buy(item_id)
		return
	_bot_repath_in = maxf(_bot_repath_in - get_physics_process_delta_time(), 0.0)
	if _bot_repath_in > 0.0:
		return
	_bot_repath_in = 1.0
	_bot_move_to(shop.approach_point(global_position, _body_radius()))


## Heals in the sanctuary around the Item Shop and buys what it can afford meanwhile.
func _bot_rest_tick() -> void:
	var shop := _bot_item_shop()
	if in_shop_range(shop):
		var item_id := HUNTER_BOT_BRAIN.next_purchase(
			ShopCatalog.items_for_role(role()), shop_inventory, GameManager.crystals_for(peer_id)
		)
		if not item_id.is_empty() and _bot_brain.ready_to_buy():
			request_shop_buy(item_id)
		return
	_bot_repath_in = maxf(_bot_repath_in - get_physics_process_delta_time(), 0.0)
	if _bot_repath_in <= 0.0:
		_bot_repath_in = 1.0
		_bot_move_to(shop.approach_point(global_position, _body_radius()))


func _bot_item_shop() -> ItemShop:
	return get_tree().get_first_node_in_group("item_shop") as ItemShop


## Phase is an escape: run away from the current target while it lasts.
func _bot_retreat_from(target: Node2D) -> void:
	if target == null:
		return
	_bot_repath_in = maxf(_bot_repath_in - get_physics_process_delta_time(), 0.0)
	if _bot_repath_in > 0.0:
		return
	_bot_repath_in = 0.5
	var away := global_position - target.global_position
	if away.length() < 1.0:
		away = Vector2.LEFT
	_bot_move_to(global_position + away.normalized() * BOT_PHASE_RETREAT)


## A plain move order (drops the attack) as host or client. The chase target is forgotten,
## so _hunter_bot_chase re-issues the attack afterwards.
func _bot_move_to(destination: Vector2) -> void:
	_bot_chase_peer_id = -1
	_bot_chase_building_path = NodePath()
	if _is_net_server():
		_server_direct_move(destination, true)
	else:
		_submit_move_order.rpc_id(1, destination, true)


func _runner_bot_direction() -> Vector2:
	var seconds := Time.get_ticks_msec() / 1000.0
	return Vector2.from_angle(seconds * 1.3 + float(peer_id) * 0.7)


func _server_combat_tick(delta: float) -> void:
	attack.tick(delta)
	_regen(delta)
	if config.role != RoleConfig.Role.HUNTER:
		if _runner_research != null:
			_runner_research.server_tick(delta)
		server_repair_tick(delta)
		server_mine_tick(delta)
		return
	_server_tick_seek(delta)
	_server_tick_skills(delta)
	_server_tick_farm_rate(delta)
	if GameManager.phase != GameManager.Phase.HUNTER_ACTIVE:
		return
	## Phase is an escape: no attacks while it runs (the target is kept for afterwards).
	if is_phased():
		return
	if stats.final_value(StatBlock.Stat.MELEE_DAMAGE) <= 0.0:
		return

	## Shift-click chains outrank opportunistic auto-acquire combat (the queue itself is
	## advanced after movement.apply in _physics_process) — but an attack or attack-move the
	## player gave keeps running; the chain waits behind it.
	if not _command_queue.is_empty() and not _running_action_blocks_queue():
		return

	## Sandbox: the Hunter you are not playing stands down instead of hunting your Runner.
	## It still finishes an explicit order you gave it before switching away.
	if _sandbox_standing_down() and attack.explicit_target == null and not attack.attack_move_active:
		return

	var target := attack.pick_target(global_position, _enemy_candidates())
	if target == null:
		_resume_attack_move_if_needed()
		return

	var player_engage := attack.explicit_target != null or attack.attack_move_active
	## Plain RMB move outranks opportunistic auto-attack for the whole path (controls §1.2).
	## Do not clear the order when already in range — that re-engaged melee and made cancel impossible.
	if not player_engage and movement.has_order():
		return

	if not attack.in_attack_range(global_position, target):
		_chase_combat_target(target)
		return

	movement.clear_order()
	_intent = Vector2.ZERO
	if not attack.can_swing():
		return
	_perform_melee(target)


func _sandbox_standing_down() -> bool:
	return GameManager.sandbox_mode and peer_id != GameManager.sandbox_active_peer


## Target may be an enemy Unit or (Hunter only) a Runner-owned Building (src/buildings/).
func _perform_melee(target: Node2D) -> void:
	if target == null or not target.has_method("is_attackable") or not bool(target.call("is_attackable")):
		attack.clear_target()
		return
	## WP-11: cosmetic swing on every peer (no effect on damage timing / authority).
	_broadcast_swing(target.global_position)
	if target is Unit:
		_perform_melee_on_unit(target as Unit)
	elif target is Building or target is CollectorDrone:
		_perform_melee_on_building(target)
	else:
		attack.mark_swung()


func _perform_melee_on_unit(target: Unit) -> void:
	var result := CombatDamage.resolve_melee(stats, target.stats)
	attack.mark_swung()
	var damage := float(result.damage) * _consume_breaker(false)
	if damage <= 0.0:
		return
	var max_health := target.stats.final_value(StatBlock.Stat.MAX_HEALTH)
	target._last_attacker = peer_id
	var applied: float = target.health.take_damage(damage, max_health)
	target.sync_health = target.health.current
	_mark_in_combat()
	if role() == RoleConfig.Role.HUNTER:
		_award_hunter_crystals(applied)
		grant_xp(XpProgress.xp_for_damage(applied, false))
	GameLog.info(
		"COMBAT",
		"%s hit %s for %.1f%s" % [
			name_label.text if name_label else str(peer_id),
			str(target.peer_id),
			applied,
			" (crit)" if result.critical else "",
		]
	)
	if applied > 0.0:
		var kind := FloatingNumber.Kind.CRIT if result.critical else FloatingNumber.Kind.DAMAGE
		_show_hit_number(target, applied, kind)
	if result.lifesteal > 0.0:
		var own_max := stats.final_value(StatBlock.Stat.MAX_HEALTH)
		## heal() is void — measure applied amount so full-HP swings do not fake a green popup.
		var before := health.current
		health.heal(result.lifesteal, own_max)
		sync_health = health.current
		var healed := health.current - before
		if healed > 0.0:
			_show_hit_number(self, healed, FloatingNumber.Kind.LIFESTEAL)


## A structure, or a Collector drone (which takes no bonus damage against structures).
func _perform_melee_on_building(target: Node2D) -> void:
	attack.mark_swung()
	var structure := target is Building
	## Structures have no StatSheet: CombatDamage resolves crit against defense 0.
	var result := CombatDamage.resolve_melee_vs_structure(stats)
	var raw := float(result.damage) * _consume_breaker(structure) * (structure_damage_multiplier() if structure else 1.0)
	if raw <= 0.0:
		return
	var critical := bool(result.critical)
	## The Hunter is remembered as the attacker: destroying it pays his bounty (H-22).
	var applied: float = target.call(&"apply_damage", raw, peer_id if role() == RoleConfig.Role.HUNTER else -1)
	_mark_in_combat()
	if role() == RoleConfig.Role.HUNTER:
		## Late structures hold far more HP than they are worth: only their worth pays.
		var worth := applied / (target as Building).toughness() if structure else applied
		_award_hunter_crystals(worth)
		grant_xp(XpProgress.xp_for_damage(worth, structure))
	GameLog.info(
		"COMBAT",
		"%s hit building %s for %.1f%s" % [
			name_label.text if name_label else str(peer_id),
			target.name,
			applied,
			" (crit)" if critical else "",
		]
	)
	if applied > 0.0:
		var kind := FloatingNumber.Kind.CRIT if critical else FloatingNumber.Kind.DAMAGE
		_show_hit_number(target, applied, kind)
	var lifesteal := CombatDamage.roll_lifesteal(stats) if applied > 0.0 else 0.0
	if lifesteal > 0.0:
		var own_max := stats.final_value(StatBlock.Stat.MAX_HEALTH)
		var before := health.current
		health.heal(lifesteal, own_max)
		sync_health = health.current
		var healed := health.current - before
		if healed > 0.0:
			_show_hit_number(self, healed, FloatingNumber.Kind.LIFESTEAL)


func _on_health_changed_for_regen(current: float, _maximum: float) -> void:
	## Any HP loss restarts the out-of-combat delay (heals do not).
	if current < _last_health_for_regen:
		_mark_in_combat()
		if _runner_research != null:
			_runner_research.on_damage_taken()
	_last_health_for_regen = current


## In combat = took or dealt damage: regeneration waits RoleConfig.regen_delay_after_damage
## from now (Hunter 3 s; Runners regenerate always). Only taking damage restarts First Aid.
func _mark_in_combat() -> void:
	_since_damage = 0.0
	_regen_fx_accum = 0.0


## WP-39: regeneration factor from the Item Shop sanctuary (1 outside it or without a bonus).
## _regen only applies it once the out-of-combat delay has passed, so any hit stops it.
func sanctuary_regen_factor() -> float:
	var multiplier := config.sanctuary_regen_multiplier if config != null else 1.0
	if multiplier == 1.0 or not ItemShop.sanctuary_contains(get_tree(), global_position):
		return 1.0
	return multiplier


func _regen(delta: float) -> void:
	var regen := stats.final_value(StatBlock.Stat.HEALTH_REGENERATION)
	if regen <= 0.0 or not health.is_alive():
		return
	var delay := config.regen_delay_after_damage if config != null else 0.0
	if delay > 0.0:
		if _since_damage < delay:
			_since_damage = minf(_since_damage + delta, delay)
			return
	var maximum := stats.final_value(StatBlock.Stat.MAX_HEALTH)
	if health.current >= maximum:
		return
	regen *= sanctuary_regen_factor()
	var before := health.current
	health.heal(regen * delta, maximum)
	var healed := health.current - before
	if healed <= 0.0:
		return
	sync_health = health.current
	_regen_fx_accum += healed
	## Batch sub-1 HP ticks so the popup stays readable.
	if _regen_fx_accum >= 1.0:
		_spawn_floating_number_on(self, _regen_fx_accum, FloatingNumber.Kind.REGEN)
		_regen_fx_accum = 0.0


## --- WP-27 Runner research + Dodge Roll (docs/research.README.md, Character tab) ---------

## Every peer: research stat modifiers (Toughness, Light Feet); the owner's Dodge cooldown view.
func _tick_runner_research(delta: float) -> void:
	if _runner_research != null:
		_runner_research.tick(delta)
	if dodge_cooldown_view > 0.0:
		dodge_cooldown_view = maxf(dodge_cooldown_view - delta, 0.0)
	jump_cooldown_view = maxf(jump_cooldown_view - delta, 0.0)


## Read-only access for tests / HUD (Light Feet state etc.).
func runner_research() -> RunnerResearchEffects:
	return _runner_research


## Researched, off cooldown, alive Runner while it may move.
func can_dodge() -> bool:
	if role() != RoleConfig.Role.RUNNER or not is_alive() or not _movement_allowed():
		return false
	if DodgeRoll.level_of(peer_id) <= 0:
		return false
	return _dodge_cooldown_left <= 0.0 and _dodge_time_left <= 0.0 and not movement.is_jumping()


## Owner: Space. `direction` is only used when the Runner is standing still (the host rolls
## along the current movement otherwise).
func request_dodge(direction: Vector2) -> void:
	if role() != RoleConfig.Role.RUNNER or not is_inside_tree():
		return
	if _is_net_server():
		_server_dodge(direction)
	else:
		rpc_id(1, "_submit_dodge", direction)


@rpc("any_peer", "reliable")
func _submit_dodge(direction: Vector2) -> void:
	if not _is_net_server() or GameManager.sender_id(multiplayer) != peer_id:
		return
	_server_dodge(direction)


## Host. Starts a roll if the research and cooldown allow it. Interrupts the current move
## order and repair; the command queue stays.
func _server_dodge(requested: Vector2) -> bool:
	if not _is_net_server() or not can_dodge():
		return false
	var direction := DodgeRoll.direction(velocity, requested)
	if direction == Vector2.ZERO:
		return false
	_dodge_velocity = direction * DodgeRoll.speed()
	_dodge_time_left = DodgeRoll.duration()
	_dodge_cooldown_left = DodgeRoll.cooldown_for(DodgeRoll.level_of(peer_id))
	movement.clear_order()
	_intent = Vector2.ZERO
	_stop_channels()
	_deliver_dodge_started(_dodge_cooldown_left)
	GameLog.info("SKILL", "%s dodge roll" % (name_label.text if name_label else str(peer_id)))
	return true


## Host, every movement frame. Counts the cooldown down and moves a running roll with
## move_and_collide (Walls and other bodies stop it). True while the roll owns the movement.
func _server_tick_dodge(delta: float) -> bool:
	_dodge_cooldown_left = maxf(_dodge_cooldown_left - delta, 0.0)
	if _dodge_time_left <= 0.0:
		return false
	var step := minf(delta, _dodge_time_left)
	_dodge_time_left = maxf(_dodge_time_left - delta, 0.0)
	velocity = Vector2.ZERO
	var collision := move_and_collide(_dodge_velocity * step)
	if collision != null:
		## Blocked: the roll ends at the obstacle.
		_dodge_time_left = 0.0
	_clamp_to_map()
	return true


func dodge_cooldown_left() -> float:
	return _dodge_cooldown_left


func _deliver_dodge_started(cooldown: float) -> void:
	if peer_id == GameManager.local_peer_id():
		dodge_cooldown_view = cooldown
		dodge_cooldown_total = cooldown
		return
	if multiplayer.multiplayer_peer != null and multiplayer.get_peers().has(peer_id):
		_rpc_dodge_started.rpc_id(peer_id, cooldown)


@rpc("authority", "reliable")
func _rpc_dodge_started(cooldown: float) -> void:
	if GameManager.local_peer_id() != peer_id:
		return
	dodge_cooldown_view = cooldown
	dodge_cooldown_total = cooldown


## Runner Space = Dodge Roll (only once researched, so Space stays free otherwise). Rolls along
## the current movement; standing still, toward the cursor.
func _handle_dodge_hotkey(key: InputEventKey) -> bool:
	if key.echo or not key.pressed or role() != RoleConfig.Role.RUNNER:
		return false
	if key.keycode != KEY_SPACE and key.physical_keycode != KEY_SPACE:
		return false
	if DodgeRoll.level_of(peer_id) <= 0 or not _can_issue_commands():
		return false
	request_dodge(WorldView.mouse(self) - global_position)
	get_viewport().set_input_as_handled()
	return true


## Host-only. Ends the running repair or digging: every new command does.
func _stop_channels() -> void:
	_repair_target = null
	_mine_target = null
	mining_progress = 0.0


## Host-only, Runner only. Walks to the deposit, then digs load after load while standing still,
## until the deposit is empty, another command comes or the Runner is hurt.
func server_mine_tick(delta: float) -> void:
	if _mine_target == null:
		return
	if not MineralMining.can_mine(self, _mine_target) or health.current < _mine_health - 0.01:
		_stop_channels()
		movement.clear_order()
		return
	_mine_health = health.current
	if not MineralMining.in_range(self, _mine_target):
		mining_progress = 0.0
		_mine_repath_in = maxf(_mine_repath_in - delta, 0.0)
		if _mine_repath_in <= 0.0:
			_mine_repath_in = 0.5
			movement.order_move(global_position, _clamp_map_position(MineralMining.approach_point(self, _mine_target)))
		return
	movement.clear_order()
	_intent = Vector2.ZERO
	mining_progress += delta / maxf(GameManager.economy_config.mineral_dig_seconds, 0.05)
	if mining_progress < 1.0:
		return
	mining_progress = 0.0
	var load_taken := _mine_target.take(MineralMining.load_size(peer_id))
	GameManager.grant_minerals(peer_id, load_taken)
	FloatingNumber.spawn_replicated(self, self, load_taken, FloatingNumber.Kind.MINERAL)


## Host-only, Runner only. Walks toward the repair target until in reach, then channels
## RepairSkill.DEF.value_per_second; ends on its own once the structure is full or invalid.
func server_repair_tick(delta: float) -> void:
	if _repair_target == null:
		return
	if not is_instance_valid(_repair_target) or not RepairSkill.can_repair(self, _repair_target):
		_repair_target = null
		return
	if not RepairSkill.in_range(self, _repair_target):
		## Re-aim on a fixed cadence, order or not: a straight-line order blocked by another
		## structure never finishes on its own.
		_repair_repath_in = maxf(_repair_repath_in - delta, 0.0)
		if _repair_repath_in <= 0.0:
			_repair_repath_in = 0.5
			movement.order_move(
				global_position, _clamp_map_position(RepairSkill.approach_point(self, _repair_target))
			)
		return
	movement.clear_order()
	_intent = Vector2.ZERO
	## Repair Efficiency research (WP-27) speeds the channel up.
	var mended := _repair_target.repair(
		RepairSkill.DEF.value_per_second * delta * RunnerResearchEffects.repair_multiplier(peer_id)
		* _repair_target.toughness()
	)
	GameManager.match_stats.add(peer_id, MatchStats.Stat.REPAIRED, mended)


## Host-only. Placement click (ConstructionManager._server_request_build, already validated).
## Without `queue` it replaces whatever the unit was doing; with it (Shift/Ctrl) the site goes
## to the end of the command queue, after any waypoints and sites already queued.
func server_queue_build(building_key: String, anchor_cell: Vector2i, queue := false) -> void:
	if not _is_net_server():
		return
	if not queue:
		## A plain placement replaces everything, including a running action.
		_clear_command_queue()
		_stop_channels()
		attack.clear_target()
		attack.clear_attack_move()
	else:
		## Chained: queued behind the running action and everything already queued.
		_queue_chained = true
	_append_command(BuildOrder.make(building_key, anchor_cell))


## Host-only. Works the head of the command queue: walk to a waypoint and drop it once
## reached, or walk next to a build site and place it (ConstructionManager.place_now spends
## the Crystals). A footprint someone stands on is retried for BuildOrder.BLOCKED_WAIT
## seconds; a rejected site (cannot afford it any more, mine cap, phase over) is dropped.
## Either way the next entry starts. Never blocks the unit: any new command replaces it all.
func _server_tick_queue(delta: float) -> void:
	while not _command_queue.is_empty():
		## Chained commands never interrupt: the running attack / attack-move / repair ends
		## first (target dead or gone, destination reached, structure full).
		if _running_action_blocks_queue():
			return
		if attack.explicit_target != null:
			## The attack just ended (target dead / gone): drop it and its chase order so the
			## unit heads straight for the next entry instead of the dead target's spot.
			attack.clear_target()
			movement.clear_order()
		var head: Dictionary = _command_queue[0]
		if str(head.type) == "build":
			_server_tick_build_head(head, delta)
			return
		if str(head.type) == "attack":
			## Becomes the running attack; the queue waits behind it from the next tick on.
			var target: Node2D = head.get("target") as Node2D
			_command_queue.remove_at(0)
			_build_repath_in = 0.0
			if _is_attackable_target(target):
				attack.set_explicit_target(target)
				if not attack.in_attack_range(global_position, target):
					movement.order_move(global_position, _combat_approach_point(target))
				_sync_command_queue()
				return
			_sync_command_queue()
			continue
		var waypoint: Vector2 = head.pos
		if global_position.distance_to(waypoint) <= PathFollow.ARRIVE_DISTANCE or movement.is_done_with(waypoint):
			_pop_command()
			continue
		if bool(head.get("attack", false)) and not bool(head.get("started", false)):
			## Red (Shift+A) leg: a real attack-move to the waypoint — everything in range on
			## the way is engaged like a plain A-click. While it runs it blocks the queue
			## (_running_action_blocks_queue); once it arrives the leg is popped above.
			head["started"] = true
			attack.begin_attack_move(waypoint)
			movement.order_move(global_position, waypoint)
			return
		attack.attack_move_chasing = false
		if not movement.has_order():
			movement.order_move(global_position, waypoint)
		return


## Host. True while an action the player started is still running: an explicit attack on a
## live target, an attack-move that has not arrived, a repair that is not done or digging.
func _running_action_blocks_queue() -> bool:
	if _repair_target != null and is_instance_valid(_repair_target):
		return true
	if _mine_target != null:
		return true
	if attack.attack_move_active:
		return true
	return _is_attackable_target(attack.explicit_target)


func _is_attackable_target(target: Node2D) -> bool:
	return target != null and is_instance_valid(target) and target.has_method("is_attackable") \
		and bool(target.call("is_attackable"))


func _server_tick_build_head(order: Dictionary, delta: float) -> void:
	var manager := get_tree().get_first_node_in_group("construction_manager") as ConstructionManager
	if manager == null:
		_pop_command()
		return
	var key := str(order.key)
	var anchor: Vector2i = order.anchor
	var rect := manager.footprint_rect(key, anchor)
	var radius := _body_radius()
	if not BuildOrder.in_reach(global_position, radius, rect):
		order["blocked_for"] = 0.0
		## Re-aim on a fixed cadence like repair: a blocked straight order never finishes.
		_build_repath_in = maxf(_build_repath_in - delta, 0.0)
		if _build_repath_in <= 0.0 or not movement.has_order():
			_build_repath_in = BuildOrder.REPATH_SECONDS
			movement.order_move(
				global_position, _clamp_map_position(BuildOrder.approach_point(global_position, radius, rect))
			)
		return
	movement.clear_order()
	_intent = Vector2.ZERO
	var result := manager.place_now(peer_id, key, anchor)
	if result == ConstructionManager.PlaceResult.BLOCKED:
		order["blocked_for"] = float(order.blocked_for) + delta
		if float(order.blocked_for) < BuildOrder.BLOCKED_WAIT:
			return
		GameLog.info("CONSTRUCTION", "peer %d gave up on %s at %s — site stayed blocked" % [peer_id, key, anchor])
	_pop_command()


## Host. Test hook: one queue step without the physics loop.
func server_build_tick(delta: float) -> void:
	_server_tick_queue(delta)


## Host. A chained command never cancels a plain move that is still under way: its
## destination becomes the first queue entry and the new command goes behind it.
func _adopt_direct_move() -> void:
	if attack.attack_move_active and _command_queue.is_empty():
		## A running plain A-click: keep it as the (already started) red head of the chain.
		_command_queue.append({
			"type": "move", "pos": attack.attack_move_destination, "attack": true, "started": true,
		})
		_direct_move_active = false
		return
	if not _direct_move_active:
		return
	_direct_move_active = false
	if not _command_queue.is_empty() or not movement.has_order():
		return ## already arrived (or superseded): nothing to keep
	if global_position.distance_to(_direct_move_target) <= PathFollow.ARRIVE_DISTANCE:
		return
	_command_queue.append({"type": "move", "pos": _direct_move_target, "attack": false})


func _append_command(entry: Dictionary) -> void:
	_adopt_direct_move()
	var was_empty := _command_queue.is_empty()
	_command_queue.append(entry)
	if was_empty:
		_build_repath_in = 0.0
		if str(entry.type) == "move" and not _running_action_blocks_queue():
			movement.order_move(global_position, entry.pos)
	_sync_command_queue()


func _pop_command() -> void:
	if _command_queue.is_empty():
		return
	_command_queue.remove_at(0)
	_build_repath_in = 0.0
	if not _command_queue.is_empty() and str(_command_queue[0].type) == "move":
		movement.order_move(global_position, _command_queue[0].pos)
	_sync_command_queue()


## Whether any build site is queued (host).
func is_building_order_active() -> bool:
	for entry in _command_queue:
		if str(entry.type) == "build":
			return true
	return false


## Number of queued commands (host); waypoints and build sites alike.
func queued_command_count() -> int:
	return _command_queue.size()


## Whether a `building_key` order is queued (host list on the host, owner copy on a client).
func has_queued_build(building_key: String) -> bool:
	if _is_net_server():
		for entry in _command_queue:
			if str(entry.type) == "build" and str(entry.key) == building_key:
				return true
		return false
	for order in build_orders_view:
		if str(order.key) == building_key:
			return true
	return false


## How many orders of `base_key` (any Extractor tier counts as "crystal_extractor") are queued.
func queued_builds(base_key: String) -> int:
	var keys: Array = _command_queue.filter(func(e: Dictionary) -> bool: return str(e.type) == "build") \
			if _is_net_server() else build_orders_view
	return keys.filter(func(e: Dictionary) -> bool: return ConstructionManager.base_key(str(e.key)) == base_key).size()


## Host. Any plain (non-queued) command the player gives — move, attack, repair, a new
## placement — and death / phase end replace the whole queue. Queued build sites were not
## paid for yet, so nothing is lost.
func _clear_command_queue() -> void:
	_queue_chained = false
	_direct_move_active = false
	if _command_queue.is_empty():
		return
	_command_queue.clear()
	_build_repath_in = 0.0
	_sync_command_queue()


## Host -> owning peer: the queue, for the chain line / build sites and the mine check.
func _sync_command_queue() -> void:
	if not _is_net_server():
		return
	var entries: Array = []
	for entry in _command_queue:
		if str(entry.type) == "build":
			entries.append({"type": "build", "key": str(entry.key), "anchor": entry.anchor})
		elif str(entry.type) == "attack":
			var target: Node2D = entry.get("target") as Node2D
			if target != null and is_instance_valid(target):
				entries.append({"type": "move", "pos": target.global_position, "attack": true})
		else:
			entries.append({"type": "move", "pos": entry.pos, "attack": bool(entry.get("attack", false))})
	if peer_id == multiplayer.get_unique_id():
		_receive_command_queue(entries, _queue_chained)
	elif multiplayer.get_peers().has(peer_id):
		_receive_command_queue.rpc_id(peer_id, entries, _queue_chained)


@rpc("authority", "reliable")
func _receive_command_queue(entries: Array, chained: bool) -> void:
	build_orders_view.clear()
	var visual_entries: Array[Dictionary] = []
	var manager := get_tree().get_first_node_in_group("construction_manager") as ConstructionManager
	for entry in entries:
		if str(entry.get("type", "")) == "build":
			build_orders_view.append({"key": str(entry.key), "anchor": entry.anchor})
			var rect := manager.footprint_rect(str(entry.key), entry.anchor) if manager != null else Rect2()
			visual_entries.append(MoveChainVisual.site_entry(rect))
		else:
			visual_entries.append(MoveChainVisual.waypoint_entry(entry.pos, bool(entry.get("attack", false))))
	if visual_entries.is_empty():
		_clear_chain_visual()
		return
	_ensure_chain_visual()
	if _chain_visual != null:
		_chain_visual.set_entries(visual_entries, chained)


func is_repairing() -> bool:
	return _repair_target != null and is_instance_valid(_repair_target)


func _on_died() -> void:
	if _eliminated:
		return
	_eliminated = true
	_stop_channels()
	_clear_command_queue()
	movement.clear_order()
	attack.clear_target()
	_intent = Vector2.ZERO
	velocity = Vector2.ZERO
	sync_health = 0.0
	_apply_eliminated_visual()
	if _is_net_server():
		GameManager.eliminate_player(peer_id, _last_attacker)


func _apply_eliminated_visual() -> void:
	visible = false
	set_physics_process(false)
	_selection_hovered = false
	_selection_selected = false
	if _selection_circle != null:
		_selection_circle.set_hover(false)
		_selection_circle.set_selected(false)


func _can_issue_commands() -> bool:
	var manager := _selection_manager()
	if manager == null:
		# Headless / isolated unit tests have no selection manager.
		return true
	## The shop is a place, not something to command: while it is selected, right-clicks and
	## hotkeys still go to the own unit.
	if manager.selected is ItemShop:
		return is_local_controllable(_local_unique_id())
	return manager.selected == self and manager.is_controllable_selected()


func _selection_manager() -> SelectionManager:
	return SelectionQueries.manager(get_tree())


func _build_mode_armed() -> bool:
	var tree := get_tree()
	if tree == null:
		return false
	var ui := tree.get_first_node_in_group("building_ui")
	return ui != null and ui.has_method("is_armed") and bool(ui.call("is_armed"))


func _notify_selection_manager_ready() -> void:
	var manager := _selection_manager()
	if manager != null:
		manager.notify_clickable_ready(self)


func _ensure_selection_circle() -> void:
	if _selection_circle != null:
		return
	_selection_circle = SelectionCircle.new()
	_selection_circle.name = "SelectionCircle"
	add_child(_selection_circle)
	move_child(_selection_circle, 0)


## WP-38: per-role body size. Every unit gets its OWN CircleShape2D (unit.tscn's shape is one
## shared sub-resource, so resizing it would resize every unit), then the name / health bar
## above the head move with body_radius / REFERENCE_BODY_RADIUS.
func _apply_body_size() -> void:
	var radius := config.body_radius if config != null and config.body_radius > 0.0 else REFERENCE_BODY_RADIUS
	if collision_shape != null:
		var circle := CircleShape2D.new()
		circle.radius = radius
		collision_shape.shape = circle
	var factor := radius / REFERENCE_BODY_RADIUS
	if is_equal_approx(factor, 1.0):
		return
	var lift := (factor - 1.0) * REFERENCE_HEAD_HEIGHT
	for chrome in [name_label, health_bar]:
		var control := chrome as Control
		if control != null:
			control.offset_top -= lift
			control.offset_bottom -= lift


func _body_radius() -> float:
	if collision_shape != null and collision_shape.shape is CircleShape2D:
		return (collision_shape.shape as CircleShape2D).radius
	return 16.0



func _apply_synced_health() -> void:
	var maximum := stats.final_value(StatBlock.Stat.MAX_HEALTH)
	if is_equal_approx(health.current, sync_health):
		return
	health.set_from_sync(sync_health, maximum)
	if sync_health <= 0.0 and not _eliminated:
		_on_died()


func _movement_allowed() -> bool:
	return GameManager.phase == GameManager.Phase.RUNNER_PREPARATION \
		or GameManager.phase == GameManager.Phase.HUNTER_ACTIVE


func _follow_sync_position(delta: float) -> void:
	if position.distance_to(sync_position) > SNAP_DISTANCE:
		position = sync_position
	else:
		position = position.lerp(sync_position, 1.0 - exp(-INTERPOLATION_SPEED * delta))


func _clamp_to_map() -> void:
	global_position = _clamp_map_position(global_position)


func _clamp_map_position(world_position: Vector2) -> Vector2:
	var bounds := PlateauMap.world_bounds()
	return Vector2(
		clampf(world_position.x, bounds.position.x + MAP_INSET, bounds.end.x - MAP_INSET),
		clampf(world_position.y, bounds.position.y + MAP_INSET, bounds.end.y - MAP_INSET)
	)


func _request_move(destination: Vector2, clear_attack := true) -> void:
	if not _multiplayer_ready():
		return
	if _is_net_server():
		_server_direct_move(destination, clear_attack)
	else:
		_submit_move_order.rpc_id(1, destination, clear_attack)


## Host. A plain (direct) move: replaces the running action and the whole queue.
func _server_direct_move(destination: Vector2, clear_attack := true) -> void:
	_clear_command_queue()
	_stop_channels()
	if clear_attack:
		attack.clear_target()
		attack.clear_attack_move()
	var clamped := _clamp_map_position(destination)
	movement.order_move(global_position, clamped)
	_direct_move_active = true
	_direct_move_target = clamped


func _request_chain_append(destination: Vector2, attack_leg := false) -> void:
	if not _multiplayer_ready():
		return
	var clamped := _clamp_map_position(destination)
	if _is_net_server():
		_server_chain_append(clamped, attack_leg)
	else:
		_submit_chain_append.rpc_id(1, clamped, attack_leg)


func _server_chain_append(destination: Vector2, attack_leg := false) -> void:
	## Appends after whatever is queued (waypoints, attacks, build sites). A running attack,
	## attack-move or repair is NOT interrupted: the queue waits until it is done.
	_queue_chained = true
	_append_command({"type": "move", "pos": destination, "attack": attack_leg})


## Host. Shift+RMB on an enemy unit / structure: an attack entry at the end of the chain.
func _server_chain_attack(target: Node2D) -> void:
	if not _is_attackable_target(target) or target == self or not can_attack():
		return
	if stats.final_value(StatBlock.Stat.MELEE_DAMAGE) <= 0.0:
		return
	_queue_chained = true
	_append_command({"type": "attack", "target": target})


func _request_chain_attack(target: Node2D) -> void:
	if not _multiplayer_ready() or target == null:
		return
	if _is_net_server():
		_server_chain_attack(target)
	else:
		_submit_chain_attack.rpc_id(1, target.get_path())


@rpc("any_peer", "reliable")
func _submit_chain_attack(target_path: NodePath) -> void:
	if not _is_net_server():
		return
	if GameManager.sender_id(multiplayer) != peer_id:
		return
	if not is_alive() or not _movement_allowed():
		return
	var target := get_node_or_null(target_path)
	if target is Unit or target is Building or target is CollectorDrone:
		_server_chain_attack(target as Node2D)


## Shift+RMB on an enemy (Hunter): queue the attack after the current chain; red ring.
func issue_chain_attack(target: Node2D) -> void:
	if not _can_issue_commands() or not can_attack() or target == null:
		return
	_ensure_chain_visual()
	if _chain_visual != null:
		_chain_visual.append_waypoint(target.global_position, MoveChainVisual.ATTACK_COLOR)
	_request_chain_attack(target)


func _request_attack_move(destination: Vector2) -> void:
	if not _multiplayer_ready():
		return
	var clamped := _clamp_map_position(destination)
	if _is_net_server():
		_clear_command_queue()
		_stop_channels()
		attack.begin_attack_move(clamped)
		movement.order_move(global_position, clamped)
	else:
		_submit_attack_move.rpc_id(1, clamped)


func _show_move_click_marker(world_pos: Vector2) -> void:
	## Local feedback only — not replicated.
	var host := _marker_host()
	MoveClickMarker.spawn(host, world_pos, MoveClickMarker.MOVE_COLOR)


func _show_attack_click_marker_at(world_pos: Vector2) -> void:
	var host := _marker_host()
	MoveClickMarker.spawn(host, world_pos, MoveClickMarker.ATTACK_COLOR)


func _show_attack_click_marker_on(target: Node2D) -> void:
	if target == null:
		return
	MoveClickMarker.spawn_on(target, MoveClickMarker.ATTACK_COLOR)
	if target.has_method("flash_attack_target_circle"):
		target.call("flash_attack_target_circle")


func _marker_host() -> Node:
	var host := get_tree().current_scene
	if host == null:
		host = get_parent()
	return host


func _chase_combat_target(target: Node2D) -> void:
	if target == null:
		return
	var destination := _combat_approach_point(target)
	if attack.attack_move_active and not attack.attack_move_chasing:
		## Interrupt the attack-move destination once so we engage instead of walking past.
		attack.attack_move_chasing = true
		movement.order_move(global_position, destination)
		return
	## Follow a target that walks away instead of running to where it was.
	if not movement.has_order() or movement.goal.distance_to(destination) > CHASE_REAIM_DISTANCE:
		movement.order_move(global_position, destination)


func _combat_approach_point(target: Node2D) -> Vector2:
	if target is Building:
		return _clamp_map_position(
			StructureMelee.approach_point(global_position, attack.attack_range, target as Building)
		)
	return target.global_position


## Numbers of hits that follow each other faster than HIT_NUMBER_GAP are added up: a late Hunter
## swings ten times a second and nobody can read ten popups.
const HIT_NUMBER_GAP := 0.25
## target -> {kind -> sum}, shown together when _hit_numbers_left runs out.
var _hit_numbers := {}
var _hit_numbers_left := 0.0


func _show_hit_number(target: Node2D, value: float, kind: FloatingNumber.Kind) -> void:
	if attack.attack_interval >= HIT_NUMBER_GAP:
		_spawn_floating_number_on(target, value, kind)
		return
	if _hit_numbers.is_empty():
		_hit_numbers_left = HIT_NUMBER_GAP
	var sums: Dictionary = _hit_numbers.get_or_add(target, {})
	sums[kind] = float(sums.get(kind, 0.0)) + value
	## The hit that ends the target still shows.
	if target.has_method("is_alive") and not bool(target.call("is_alive")):
		_flush_hit_numbers()


func _tick_hit_numbers(delta: float) -> void:
	if _hit_numbers.is_empty():
		return
	_hit_numbers_left -= delta
	if _hit_numbers_left <= 0.0:
		_flush_hit_numbers()


func _flush_hit_numbers() -> void:
	for target: Variant in _hit_numbers:
		if not is_instance_valid(target):
			continue
		for kind: FloatingNumber.Kind in _hit_numbers[target]:
			_spawn_floating_number_on(target as Node2D, float(_hit_numbers[target][kind]), kind)
	_hit_numbers.clear()


func _spawn_floating_number_on(target: Node2D, value: float, kind: FloatingNumber.Kind) -> void:
	## Host applies damage; broadcast visuals so clients see the same popups.
	FloatingNumber.spawn_replicated(self, target, value, kind)


@rpc("authority", "unreliable")
func _rpc_floating_number(target_path: NodePath, value: float, kind: int) -> void:
	FloatingNumber.receive_rpc(self, target_path, value, kind)


## WP-11: host plays the swing locally, then broadcasts it unreliably (same pattern as
## FloatingNumber.spawn_replicated).
func _broadcast_swing(target_pos: Vector2) -> void:
	var duration := minf(SWING_MAX_SECONDS, attack.attack_interval)
	swung.emit(target_pos, duration)
	if not is_inside_tree() or multiplayer.multiplayer_peer == null:
		return
	if not multiplayer.is_server() or multiplayer.get_peers().is_empty():
		return
	_rpc_play_swing.rpc(target_pos, duration)


@rpc("authority", "unreliable")
func _rpc_play_swing(target_pos: Vector2, duration: float) -> void:
	## The host already played it locally in _broadcast_swing.
	if multiplayer.is_server():
		return
	swung.emit(target_pos, duration)


## Host. A jump over a cliff started: every peer shows the hop (UnitModel), like a swing.
func _on_movement_jumped(from: Vector2, to: Vector2, seconds: float) -> void:
	jump_cooldown_view = config.cliff_jump_cooldown
	jumped.emit(from, to, seconds)
	if not is_inside_tree() or multiplayer.multiplayer_peer == null:
		return
	if multiplayer.is_server() and not multiplayer.get_peers().is_empty():
		_rpc_cliff_jump.rpc(from, to, seconds)


## Reliable: it also starts the cooldown in the owner's HUD.
@rpc("authority", "reliable")
func _rpc_cliff_jump(from: Vector2, to: Vector2, seconds: float) -> void:
	if not multiplayer.is_server():
		jump_cooldown_view = config.cliff_jump_cooldown
		jumped.emit(from, to, seconds)


func _resume_attack_move_if_needed() -> void:
	if not attack.attack_move_active:
		return
	attack.attack_move_chasing = false
	if movement.has_order():
		return
	var destination := attack.attack_move_destination
	if global_position.distance_to(destination) <= PathFollow.ARRIVE_DISTANCE or movement.is_done_with(destination):
		attack.clear_attack_move()
		return
	movement.order_move(global_position, destination)


func _ensure_chain_visual() -> void:
	if peer_id != _local_unique_id():
		return
	if _chain_visual != null and is_instance_valid(_chain_visual):
		return
	var host := _marker_host()
	if host == null:
		return
	_chain_visual = MoveChainVisual.new()
	_chain_visual.name = "MoveChainVisual_%d" % peer_id
	host.add_child(_chain_visual)
	_chain_visual.set_follow_unit(self)


func _clear_chain_visual() -> void:
	if _chain_visual != null and is_instance_valid(_chain_visual):
		_chain_visual.clear()
		_chain_visual.queue_free()
	_chain_visual = null


func _request_attack(target: Unit) -> void:
	if not _multiplayer_ready():
		return
	if _is_net_server():
		_clear_command_queue()
		_stop_channels()
		attack.set_explicit_target(target)
		if not attack.in_attack_range(global_position, target):
			movement.order_move(global_position, target.global_position)
	else:
		_submit_attack_target.rpc_id(1, target.peer_id)


func _request_attack_building(target: Node2D) -> void:
	if not _multiplayer_ready() or target == null:
		return
	if _is_net_server():
		_server_attack_building(target)
	else:
		_submit_attack_building.rpc_id(1, target.get_path())


## A structure or a Collector drone.
func _server_attack_building(target: Node2D) -> void:
	if not _is_attackable_target(target):
		return
	_clear_command_queue()
	_stop_channels()
	attack.set_explicit_target(target)
	if not attack.in_attack_range(global_position, target):
		movement.order_move(global_position, _combat_approach_point(target))


func request_shop_buy(item_id: String) -> void:
	if not is_inside_tree() or item_id.is_empty():
		return
	if _is_net_server():
		_server_shop_buy(item_id)
	else:
		rpc_id(1, "_submit_shop_buy", item_id)


func request_shop_sell(inventory_index: int) -> void:
	if not is_inside_tree() or inventory_index < 0:
		return
	if _is_net_server():
		_server_shop_sell(inventory_index)
	else:
		rpc_id(1, "_submit_shop_sell", inventory_index)


## Sells every level of an item at once and frees its inventory slot.
func request_shop_sell_item(item_id: String) -> void:
	if not is_inside_tree() or item_id.is_empty():
		return
	if _is_net_server():
		_server_shop_sell_item(item_id)
	else:
		rpc_id(1, "_submit_shop_sell_item", item_id)


@rpc("any_peer", "reliable")
func _submit_shop_sell_item(item_id: String) -> void:
	if not _is_net_server() or GameManager.sender_id(multiplayer) != peer_id:
		return
	_server_shop_sell_item(item_id)


func _server_shop_sell_item(item_id: String) -> void:
	for level in ShopCatalog.level_of(shop_inventory, item_id):
		_server_shop_sell(shop_inventory.rfind(item_id))


@rpc("any_peer", "reliable")
func _submit_shop_buy(item_id: String) -> void:
	if not _is_net_server() or GameManager.sender_id(multiplayer) != peer_id:
		return
	_server_shop_buy(item_id)


@rpc("any_peer", "reliable")
func _submit_shop_sell(inventory_index: int) -> void:
	if not _is_net_server() or GameManager.sender_id(multiplayer) != peer_id:
		return
	_server_shop_sell(inventory_index)


func _server_shop_buy(item_id: String) -> void:
	if not _is_net_server() or not is_alive():
		return
	if role() != RoleConfig.Role.HUNTER:
		return
	var entry := ShopCatalog.item_by_id(item_id)
	if entry.is_empty() or not _at_a_shop() or not ShopCatalog.has_room(shop_inventory, item_id):
		return
	## Items have a few levels (WP-32 H-15); level = copies already owned.
	if ShopCatalog.is_max_level(entry, ShopCatalog.level_of(shop_inventory, item_id)):
		return
	var cost := ShopCatalog.cost_for(entry, ShopCatalog.level_of(shop_inventory, item_id))
	if not GameManager.try_spend_crystals(peer_id, cost):
		return
	var owned := ShopCatalog.level_of(shop_inventory, item_id)
	shop_inventory.append(item_id)
	for modifier in ShopCatalog.make_modifiers(entry, owned):
		_shop_modifiers.append(modifier)
		stats.add_modifier(modifier)
		## Bought Health arrives filled, not as an empty part of the bar.
		if modifier.stat == StatBlock.Stat.MAX_HEALTH and modifier.kind == StatModifier.Kind.FLAT:
			health.heal(modifier.value, stats.final_value(StatBlock.Stat.MAX_HEALTH))
			sync_health = health.current
	_applied_shop_inventory = shop_inventory.duplicate()
	GameLog.info(
		"SHOP",
		"%s bought %s Lv %d (%s) for %d" % [
			name_label.text if name_label else str(peer_id),
			ShopCatalog.display_name(entry),
			ShopCatalog.level_of(shop_inventory, item_id),
			ShopCatalog.format_bonus(entry, owned),
			int(cost),
		]
	)


func _server_shop_sell(inventory_index: int) -> void:
	if not _is_net_server() or not is_alive():
		return
	if inventory_index < 0 or inventory_index >= shop_inventory.size() or not _at_a_shop():
		return
	var item_id := str(shop_inventory[inventory_index])
	var entry := ShopCatalog.item_by_id(item_id)
	if entry.is_empty():
		shop_inventory.remove_at(inventory_index)
		_rebuild_shop_modifiers_from_inventory()
		return
	## Refund the price paid for the last level so buy -> sell stays neutral.
	var refund := ShopCatalog.refund_for(entry, ShopCatalog.level_of(shop_inventory, item_id))
	shop_inventory.remove_at(inventory_index)
	_rebuild_shop_modifiers_from_inventory()
	GameManager.grant_crystals(peer_id, refund, false)
	GameLog.info(
		"SHOP",
		"%s sold a level of %s for %d" % [
			name_label.text if name_label else str(peer_id),
			ShopCatalog.display_name(entry),
			int(refund),
		]
	)


func _rebuild_shop_modifiers_from_inventory() -> void:
	for modifier in _shop_modifiers:
		stats.remove_modifier(modifier)
	_shop_modifiers.clear()
	var owned := {}
	for item_id in shop_inventory:
		var entry := ShopCatalog.item_by_id(str(item_id))
		if entry.is_empty():
			continue
		var level := int(owned.get(item_id, 0))
		owned[item_id] = level + 1
		for modifier in ShopCatalog.make_modifiers(entry, level):
			_shop_modifiers.append(modifier)
			stats.add_modifier(modifier)
	_applied_shop_inventory = shop_inventory.duplicate()


func _apply_synced_shop_inventory() -> void:
	if shop_inventory == _applied_shop_inventory:
		return
	_rebuild_shop_modifiers_from_inventory()


func _item_shop_at(world_pos: Vector2) -> ItemShop:
	for node in get_tree().get_nodes_in_group("item_shop"):
		var shop := node as ItemShop
		if shop != null and shop.is_hit(world_pos):
			return shop
	return null


## True when this unit stands close enough to `shop` to trade (edge to edge, ItemShop.in_reach).
func in_shop_range(shop: ItemShop, slack := 0.0) -> bool:
	return shop != null and shop.in_reach(global_position, _body_radius(), slack)


## Host: buying and selling only work at a shop. A world without a shop (tests) has no such place.
func _at_a_shop() -> bool:
	var shops := get_tree().get_nodes_in_group("item_shop")
	if shops.is_empty():
		return true
	for node in shops:
		## The slack covers a client whose own position runs a little ahead of the host's.
		if in_shop_range(node as ItemShop, SHOP_TRADE_SLACK):
			return true
	return false


## Own unit: opens `shop` when it stands there. False when it is too far away.
func open_shop_if_near(shop: ItemShop) -> bool:
	if not is_alive() or not in_shop_range(shop):
		return false
	_open_item_shop()
	return true


## RMB on the shop: open it, or walk there and open it on arrival (_tick_shop_visit).
func _visit_item_shop(shop: ItemShop) -> void:
	if open_shop_if_near(shop):
		return
	_clear_chain_visual()
	_request_move(shop.approach_point(global_position, _body_radius()))
	_shop_visit = shop
	MoveClickMarker.spawn_on(shop, MoveClickMarker.MOVE_COLOR)


func _tick_shop_visit() -> void:
	if _shop_visit == null:
		return
	if not is_instance_valid(_shop_visit) or not is_alive() or peer_id != _local_unique_id():
		_shop_visit = null
	elif open_shop_if_near(_shop_visit):
		_shop_visit = null


func _open_item_shop() -> void:
	var ui := get_tree().get_first_node_in_group("item_shop_ui")
	if ui != null and ui.has_method("open_shop"):
		ui.call("open_shop")


func _item_shop_ui_open() -> bool:
	var ui := get_tree().get_first_node_in_group("item_shop_ui")
	return ui != null and ui.has_method("is_open") and bool(ui.call("is_open"))


## Hunter keys: Q / W / E / R cast (HunterSkills.CAST_KEYS); 1–4 spend a skill point on
## Q / W / E / R while points are unspent (the level-up popup shows them). Ctrl stays the chain
## modifier and Alt+letter opens the browser menu, so neither is used here.
func _handle_skill_hotkey(key: InputEventKey) -> bool:
	if key.echo or not key.pressed:
		return false
	if role() != RoleConfig.Role.HUNTER:
		return false
	var cast_index := _key_index(key, HunterSkills.CAST_KEYS)
	var rank_index := _key_index(key, [KEY_1, KEY_2, KEY_3, KEY_4])
	if cast_index < 0 and rank_index < 0:
		return false
	if not _can_issue_commands():
		return false
	if rank_index >= 0:
		if unspent_skill_points() <= 0:
			return false
		request_skill_rank_up(rank_index)
		get_viewport().set_input_as_handled()
		return true
	if can_cast_skill(cast_index):
		request_skill(cast_index)
	get_viewport().set_input_as_handled()
	return true


static func _key_index(key: InputEventKey, keys: Array) -> int:
	for index in keys.size():
		if key.keycode == keys[index] or key.physical_keycode == keys[index]:
			return index
	return -1


## Host-only. Reveals a small area at `target` for this Hunter (WP-43). Radius, duration and
## cooldown come from Seek's rank (balance/skills/seek.tres); no cast range.
func _server_cast_seek(target: Vector2) -> bool:
	if not _is_net_server():
		return false
	if not SeekSkill.can_cast(self):
		return false
	var slot := slot_of(HunterSkills.Index.SEEK)
	var rank := skill_rank(slot)
	if slot < 0 or rank <= 0 or skill_cooldowns[slot] > 0.0:
		return false
	if not target.is_finite():
		return false
	var center := SeekSkill.clamp_target(target)
	var radius := SeekSkill.radius_at(rank)
	var duration := SeekSkill.DEF.duration_at(rank)
	var cooldown := _skill_cooldown_for(SeekSkill.DEF, rank)
	_seek_active_left = duration
	skill_active[slot] = duration
	skill_cooldowns[slot] = cooldown
	_deliver_seek_started(duration, cooldown, center, radius)
	GameLog.info(
		"SKILL",
		"%s cast Seek at (%.0f, %.0f) (rank %d, r %.0f, %.0fs)" % [
			name_label.text if name_label else str(peer_id),
			center.x, center.y, rank, radius, duration,
		]
	)
	return true


func _server_tick_seek(delta: float) -> void:
	var seek := slot_of(HunterSkills.Index.SEEK)
	if seek < 0:
		return
	if skill_cooldowns[seek] > 0.0:
		skill_cooldowns[seek] = maxf(skill_cooldowns[seek] - delta, 0.0)
	if _seek_active_left <= 0.0:
		return
	_seek_active_left = maxf(_seek_active_left - delta, 0.0)
	skill_active[seek] = _seek_active_left
	if _seek_active_left <= 0.0:
		_deliver_seek_ended()


## The reveal only ever goes to the casting Hunter's own peer (caster-only knowledge).
func _deliver_seek_started(duration: float, cooldown: float, center: Vector2, radius: float) -> void:
	if peer_id == GameManager.local_peer_id():
		SeekPresentation.begin(duration, cooldown, peer_id, center, radius)
		return
	if not _has_connected_seek_owner():
		return
	_rpc_seek_started.rpc_id(peer_id, duration, cooldown, center, radius)


func _deliver_seek_ended() -> void:
	if peer_id == GameManager.local_peer_id():
		if SeekPresentation.caster_peer_id == peer_id:
			SeekPresentation.end_active()
		return
	if not _has_connected_seek_owner():
		return
	_rpc_seek_ended.rpc_id(peer_id)


func _has_connected_seek_owner() -> bool:
	return multiplayer.multiplayer_peer != null and multiplayer.get_peers().has(peer_id)


@rpc("authority", "reliable")
func _rpc_seek_started(duration: float, cooldown: float, center: Vector2, radius: float) -> void:
	## Only the casting Hunter peer applies the reveal.
	if GameManager.local_peer_id() != peer_id:
		return
	SeekPresentation.begin(duration, cooldown, peer_id, center, radius)


@rpc("authority", "reliable")
func _rpc_seek_ended() -> void:
	if GameManager.local_peer_id() != peer_id:
		return
	if SeekPresentation.caster_peer_id == peer_id:
		SeekPresentation.end_active()


@rpc("any_peer", "reliable")
func _submit_seek(target: Vector2) -> void:
	if not _is_net_server() or GameManager.sender_id(multiplayer) != peer_id:
		return
	_server_cast_seek(target)


## Local casting Hunter: the overlay that draws the aim preview and the reveal ring.
func _ensure_seek_overlay() -> void:
	if _seek_overlay != null and is_instance_valid(_seek_overlay):
		return
	if DisplayServer.get_name() == "headless" and not LaunchOptions.bot_role.is_empty():
		return
	_seek_overlay = SeekOverlay.new()
	_seek_overlay.name = "SeekOverlay"
	add_child(_seek_overlay)


func _request_repair(structure: Building) -> void:
	if not _multiplayer_ready() or structure == null:
		return
	if _is_net_server():
		_server_begin_repair(structure)
	else:
		_submit_repair_target.rpc_id(1, structure.get_path())


## Host-only. Re-validates through RepairSkill: the client's check is a hint, not trust.
## A rejected repair (healed / destroyed meanwhile) still honours the click as a move, so the
## green marker the client already showed never leaves the previous order running.
func _server_begin_repair(structure: Building) -> void:
	_clear_command_queue()
	attack.clear_target()
	attack.clear_attack_move()
	_stop_channels()
	if structure == null or not is_instance_valid(structure):
		## Destroyed between click and RPC: stop rather than keep the previous order.
		movement.clear_order()
		_intent = Vector2.ZERO
		return
	if not RepairSkill.can_repair(self, structure):
		movement.order_move(global_position, _clamp_map_position(structure.global_position))
		return
	_repair_target = structure
	_repair_repath_in = 0.0
	if RepairSkill.in_range(self, structure):
		movement.clear_order()
		return
	_repair_repath_in = 0.5
	movement.order_move(global_position, _clamp_map_position(RepairSkill.approach_point(self, structure)))


func _request_mine(deposit: MineralDeposit) -> void:
	if not _multiplayer_ready() or deposit == null:
		return
	if _is_net_server():
		_server_begin_mine(deposit)
	else:
		_submit_mine_target.rpc_id(1, deposit.get_path())


## Host-only. A deposit that ran dry meanwhile still honours the click as a move.
func _server_begin_mine(deposit: MineralDeposit) -> void:
	if deposit == null:
		return
	_clear_command_queue()
	attack.clear_target()
	attack.clear_attack_move()
	_stop_channels()
	if not MineralMining.can_mine(self, deposit):
		movement.order_move(global_position, _clamp_map_position(MineralMining.approach_point(self, deposit)))
		return
	_mine_target = deposit
	_mine_repath_in = 0.0
	_mine_health = health.current


func is_mining() -> bool:
	return _mine_target != null


## Runner RMB target: the nearest own structure under the cursor that RepairSkill accepts.
## Anything else (full HP, still being built, someone else's) falls through to a move.
func _repairable_structure_at(world_pos: Vector2) -> Building:
	if role() != RoleConfig.Role.RUNNER:
		return null
	var best: Building = null
	var best_distance := INF
	for node in get_tree().get_nodes_in_group("buildings"):
		var structure := node as Building
		if structure == null or not RepairSkill.can_repair(self, structure):
			continue
		var hit_radius := maxf(structure.selection_hit_radius(), 24.0)
		var distance := world_pos.distance_to(structure.global_position)
		if distance <= hit_radius and distance < best_distance:
			best_distance = distance
			best = structure
	return best


## The nearest structure of this Runner under the cursor (same hit radius as repair), or null.
## Only Runners own structures; a Hunter always gets null.
func _own_structure_at(world_pos: Vector2) -> Building:
	if role() != RoleConfig.Role.RUNNER:
		return null
	var best: Building = null
	var best_distance := INF
	for node in get_tree().get_nodes_in_group("buildings"):
		var structure := node as Building
		if structure == null or structure.def == null or structure.owner_peer_id != peer_id:
			continue
		if structure.is_queued_for_deletion() or not structure.is_alive():
			continue
		var hit_radius := maxf(structure.selection_hit_radius(), 24.0)
		var distance := world_pos.distance_to(structure.global_position)
		if distance <= hit_radius and distance < best_distance:
			best_distance = distance
			best = structure
	return best


func _open_research(center: Building) -> void:
	var panel := get_tree().get_first_node_in_group(ResearchPanel.GROUP)
	if panel != null and panel.has_method("open_for"):
		panel.call("open_for", center)


func _clickable_enemy_at(world_pos: Vector2) -> Unit:
	var best: Unit = null
	var best_distance := INF
	for node in _enemy_candidates():
		var unit := node as Unit
		if unit == null or not unit.is_attackable():
			continue
		## Fog of war: a click cannot target an enemy the team does not see.
		if not VisionPresentation.can_local_see(unit):
			continue
		## Match selection feel, with a floor so large bodies stay easy to click.
		var hit_radius := maxf(unit.selection_hit_radius(), unit.selection_circle_radius() * 1.35)
		hit_radius = maxf(hit_radius, 56.0)
		var distance := world_pos.distance_to(unit.global_position)
		if distance <= hit_radius and distance < best_distance:
			best_distance = distance
			best = unit
	return best


## Structure or Collector drone.
func _clickable_enemy_building_at(world_pos: Vector2) -> Node2D:
	var best: Node2D = null
	var best_distance := INF
	for node in _enemy_candidates():
		if not node is Building and not node is CollectorDrone:
			continue
		## Fog of war: only structures the team currently sees can be clicked (ghosts cannot).
		if not VisionPresentation.can_local_see(node):
			continue
		## Same floor as unit clicks so 1×1 walls stay easy to RMB.
		var hit_radius: float = node.call(&"selection_hit_radius")
		if node is Building:
			hit_radius = maxf(hit_radius, (node as Building).selection_circle_radius() * 1.15)
		hit_radius = maxf(hit_radius, 56.0)
		var distance := world_pos.distance_to(node.global_position)
		if distance <= hit_radius and distance < best_distance:
			best_distance = distance
			best = node
	return best


func _enemy_candidates() -> Array[Node2D]:
	var result: Array[Node2D] = []
	for node in get_tree().get_nodes_in_group("units"):
		if not node is Unit:
			continue
		var other := node as Unit
		if other.peer_id == peer_id or not other.is_attackable():
			continue
		if config.role == RoleConfig.Role.HUNTER and other.role() != RoleConfig.Role.RUNNER:
			continue
		if config.role == RoleConfig.Role.RUNNER and other.role() != RoleConfig.Role.HUNTER:
			continue
		result.append(other)
	if config.role == RoleConfig.Role.HUNTER:
		## Runner structures (src/buildings/) and drones are also valid Hunter targets.
		for node in get_tree().get_nodes_in_group("buildings") + get_tree().get_nodes_in_group(CollectorDrone.GROUP):
			if node is Node2D and node.has_method("is_attackable") and bool(node.call("is_attackable")):
				result.append(node as Node2D)
	return result


func _nearest_living_runner() -> Unit:
	var best: Unit = null
	var best_distance := INF
	for node in get_tree().get_nodes_in_group("units"):
		if not node is Unit:
			continue
		var other := node as Unit
		if other.role() != RoleConfig.Role.RUNNER or not other.is_attackable():
			continue
		var distance := global_position.distance_to(other.global_position)
		if distance < best_distance:
			best_distance = distance
			best = other
	return best


## Nearest attackable Runner unit or structure for the Hunter bot.
func _nearest_hunter_target() -> Node2D:
	var best: Node2D = null
	var best_distance := INF
	for node in _enemy_candidates():
		if node == null or not is_instance_valid(node):
			continue
		if not node.has_method("is_attackable") or not bool(node.call("is_attackable")):
			continue
		var distance := global_position.distance_to(node.global_position)
		if distance < best_distance:
			best_distance = distance
			best = node
	return best


## What the Hunter bot goes for: the nearest target it can walk to. A base behind closed Walls has
## none but the Walls themselves. Looked up once a second, ways are not free.
func _bot_target() -> Node2D:
	if not _is_net_server():
		return _nearest_hunter_target()
	_bot_target_age += get_physics_process_delta_time()
	if _bot_target_age < BOT_TARGET_SECONDS and is_instance_valid(_bot_target_kept) \
			and bool(_bot_target_kept.call("is_attackable")):
		return _bot_target_kept
	_bot_target_age = 0.0
	var candidates := _enemy_candidates()
	candidates.sort_custom(func(a: Node2D, b: Node2D) -> bool:
		return global_position.distance_squared_to(a.global_position) < global_position.distance_squared_to(b.global_position))
	_bot_target_kept = candidates[0] if not candidates.is_empty() else null
	if _bot_target_kept == null or _bot_can_reach(_bot_target_kept):
		return _bot_target_kept
	var is_wall := func(node: Node2D) -> bool:
		return node is Building and (node as Building).def != null and (node as Building).def.kind == BuildingDef.Kind.WALL
	var order := candidates.filter(is_wall)
	order.append_array(candidates.filter(func(node: Node2D) -> bool: return not is_wall.call(node)))
	for node: Node2D in order.slice(0, BOT_WAYS):
		if _bot_can_reach(node):
			_bot_target_kept = node
			break
	return _bot_target_kept


func _bot_can_reach(target: Node2D) -> bool:
	if attack.in_attack_range(global_position, target):
		return true
	var way := NavigationPaths.to_point(global_position, _combat_approach_point(target), self, _body_radius())
	return way.is_empty() or attack.in_attack_range(way[-1], target)


func _on_players_changed() -> void:
	_refresh_label()
	if GameManager.is_eliminated(peer_id) and not _eliminated:
		_on_died()


func _refresh_label() -> void:
	var entry: Dictionary = GameManager.players.get(peer_id, {})
	var suffix := " [down]" if GameManager.is_eliminated(peer_id) else ""
	name_label.text = "%s (%s)%s" % [
		str(entry.get("name", "Peer %d" % peer_id)),
		config.display_name,
		suffix,
	]
	name_label.tooltip_text = name_label.text


@rpc("any_peer", "reliable")
func _submit_move_order(destination: Vector2, clear_attack := true) -> void:
	if not _is_net_server():
		return
	if GameManager.sender_id(multiplayer) != peer_id:
		return
	if not is_alive() or not _movement_allowed():
		return
	_server_direct_move(destination, clear_attack)


@rpc("any_peer", "reliable")
func _submit_chain_append(destination: Vector2, attack_leg: bool) -> void:
	if not _is_net_server():
		return
	if GameManager.sender_id(multiplayer) != peer_id:
		return
	if not is_alive() or not _movement_allowed():
		return
	_server_chain_append(_clamp_map_position(destination), attack_leg)


@rpc("any_peer", "reliable")
func _submit_attack_target(target_peer_id: int) -> void:
	if not _is_net_server():
		return
	if GameManager.sender_id(multiplayer) != peer_id:
		return
	if not is_alive() or not _movement_allowed():
		return
	if stats.final_value(StatBlock.Stat.MELEE_DAMAGE) <= 0.0:
		return
	var target_node := get_parent().get_node_or_null(str(target_peer_id))
	if target_node == null or not target_node is Unit:
		return
	var target := target_node as Unit
	if not target.is_attackable():
		return
	_clear_command_queue()
	_stop_channels()
	attack.set_explicit_target(target)
	if not attack.in_attack_range(global_position, target):
		movement.order_move(global_position, target.global_position)


@rpc("any_peer", "reliable")
func _submit_attack_building(building_path: NodePath) -> void:
	if not _is_net_server():
		return
	if GameManager.sender_id(multiplayer) != peer_id:
		return
	if not is_alive() or not _movement_allowed():
		return
	if stats.final_value(StatBlock.Stat.MELEE_DAMAGE) <= 0.0:
		return
	var target := get_node_or_null(building_path)
	if target is Building or target is CollectorDrone:
		_server_attack_building(target as Node2D)


@rpc("any_peer", "reliable")
func _submit_attack_move(destination: Vector2) -> void:
	if not _is_net_server():
		return
	if GameManager.sender_id(multiplayer) != peer_id:
		return
	if not is_alive() or not _movement_allowed():
		return
	if stats.final_value(StatBlock.Stat.MELEE_DAMAGE) <= 0.0:
		return
	_clear_command_queue()
	_stop_channels()
	var clamped := _clamp_map_position(destination)
	attack.begin_attack_move(clamped)
	movement.order_move(global_position, clamped)


@rpc("any_peer", "reliable")
func _submit_repair_target(structure_path: NodePath) -> void:
	if not _is_net_server():
		return
	if GameManager.sender_id(multiplayer) != peer_id:
		return
	if not is_alive() or not _movement_allowed():
		return
	_server_begin_repair(get_node_or_null(structure_path) as Building)


@rpc("any_peer", "reliable")
func _submit_mine_target(deposit_path: NodePath) -> void:
	if not _is_net_server() or GameManager.sender_id(multiplayer) != peer_id:
		return
	if not is_alive() or not _movement_allowed():
		return
	_server_begin_mine(get_node_or_null(deposit_path) as MineralDeposit)


@rpc("any_peer", "unreliable_ordered")
func _submit_input(direction: Vector2) -> void:
	if not _is_net_server():
		return
	if GameManager.sender_id(multiplayer) != peer_id:
		return
	if not is_alive():
		return
	_intent = direction.limit_length(1.0)

class_name Building
extends StaticBody2D
## Grid-placed structure. Footprint cells define the rectangular hitbox (building.README.md).
##
## `def == null` keeps the original CP-11 footprint-only behavior used by
## tests/construction/building_grid_playground.tscn (plain hitbox, no health/levels/economy).
## `def != null` (wall / tower / crystal mine instances) drives health, construction time,
## leveling, and type-specific ticking entirely from BuildingDef — one script for every
## structure type, matching docs/construction.README.md §7.

enum State { UNDER_CONSTRUCTION, IDLE, UPGRADING }

## A Tower shoots, on every peer (the 3D model turns and fires).
signal fired(target: Node2D)

const PROJECTILE_SCENE := preload("res://src/combat/projectile.tscn")
## Fallback only — defs set tower_projectile_speed.
const DEFAULT_PROJECTILE_SPEED := 650.0
## Absorbs float residue from the level-up heal, so a visibly full structure never turns a
## plain RMB into a repair.
const DAMAGED_EPSILON := 0.01

@export var def: BuildingDef
@export var footprint := Vector2i(1, 1)
@export var display_name := "Building"
@export var fill_color := Color(0.35, 0.7, 0.95, 0.9)

var anchor_cell := Vector2i.ZERO
var grid: BuildGrid
var owner_peer_id := 0
var level := 1
## Level it is placed at: the tier of a Crystal Extractor, 1 for everything else.
var start_level := 1
var state: int = State.UNDER_CONSTRUCTION
var max_health := 0.0
var progress_ratio := 0.0
## Shadow of health.current for replication (mirrors Unit.sync_health).
var sync_current_health := 0.0
## Wall shield. 0.0 until the owner researches "wall_shield" (WP-27, Lastenheft R-2 / §5) and
## for every non-wall structure.
var max_shield := 0.0
## Shadow of shield.current for replication.
var sync_current_shield := 0.0
## Tower combat stats. Seeded from def.tower_base_stats; the level multiplies the ranged damage
## (def.tower_damage_multiplier, +15 % per level, WP-33 R-3). Structure HP never comes from
## here — def.hp_for_level() stays the sole HP authority.
var stats := StatSheet.new()
## Heal Tower: node name of the Wall the owner right-clicked as heal focus ("" = none).
## Host-set (ConstructionManager.request_heal_focus), replicated so every peer draws it.
var heal_focus_name := ""
## Tower only (WP-27 U-5): the specialization (BuildingDef.TowerSpec) chosen once, free, after
## the owner researched it; -1 = none yet. Host-set via ConstructionManager.request_specialize,
## replicated. What a spec does in combat reads it (tower research effects).
var tower_spec := -1
## Research Center only (WP-27): the running research (id "" = none), its seconds left and
## total. Host-set by the ResearchLab, replicated so every peer shows the progress.
var research_id := ""
var research_left := 0.0
var research_total := 0.0

var _research_lab: ResearchLab = null
## The progress bar is put away: nothing to refresh until the next construction.
var _shown_idle := false
var _build_seconds := 0.0
var _build_elapsed := 0.0
var _mine_timer := 0.0
var _target_level := 1
## Level the tower stat sheet was last built for, so clients rebuild only on change.
var _applied_stats_level := -1
## Host-only, bounty (WP-32 H-22): the Hunter who last hit this structure (-1 = none) and the
## seconds since that hit. Read when the structure is destroyed or demolished by its owner.
var _last_hunter_peer := -1
var _since_hunter_hit := INF
var _selection_circle: SelectionCircle
var _selection_hovered := false
var _selection_selected := false
## Heal Tower: heal_radius circle, visible while the structure is selected.
var _heal_range_ring: RangeRing = null
var _attack_flash_remaining := 0.0
## Heal Tower, host-only: seconds accumulated towards the next heal pulse.
var _heal_pulse_timer := 0.0
## Tower only (WP-27): Focus ramp state; and the (spec, research level) the stats were last
## built for, so a new spec / research level rebuilds them at once (F-9).
var _spec_state := TowerSpecialization.new()
var _applied_spec_key := -1
## Heal Tower, host-only: seconds until Emergency Heal (WP-27 research) may trigger again.
var _emergency_cooldown_left := 0.0

@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var visual: Polygon2D = $Visual
@onready var health: HealthComponent = $Health
@onready var health_bar: HealthBar = $HealthBar
@onready var shield: ShieldComponent = $Shield
@onready var shield_bar: HealthBar = $ShieldBar
@onready var progress_bar: ProgressBar = $BuildProgressBar
@onready var attack: AttackController = $Attack


func _enter_tree() -> void:
	## The host owns health / level / construction state; mirrors Unit._enter_tree().
	set_multiplayer_authority(1)


func _ready() -> void:
	collision_layer = PhysicsLayers.WORLD | PhysicsLayers.BUILDING
	collision_mask = 0
	add_to_group("buildings")
	add_to_group("clickable")
	if def != null:
		footprint = def.footprint
		display_name = def.display_name
	if grid != null:
		global_position = grid.footprint_center(anchor_cell, footprint)
	_apply_footprint_visual()
	if def == null:
		## Legacy footprint-only building (building_grid_playground.tscn) — nothing else to do.
		if health_bar != null:
			health_bar.visible = false
		if shield_bar != null:
			shield_bar.visible = false
		if progress_bar != null:
			progress_bar.visible = false
		return
	health.health_changed.connect(_on_health_changed)
	health.died.connect(_on_died)
	shield.shield_changed.connect(_on_shield_changed)
	## WP-27 F-9: Wall Shield research applies to Walls that already stand.
	GameManager.research_changed.connect(_on_research_changed)
	_setup_tower_stats()
	if is_research_center():
		_research_lab = ResearchLab.new(self)
	_begin_construction(start_level, true)


func _physics_process(delta: float) -> void:
	if def == null or not is_inside_tree() or multiplayer == null:
		return
	_tick_attack_flash(delta)
	if _is_net_server():
		server_tick(delta)
	else:
		_apply_synced_state()
	_refresh_visuals()


func _tick_attack_flash(delta: float) -> void:
	if _attack_flash_remaining <= 0.0:
		return
	_attack_flash_remaining = maxf(_attack_flash_remaining - delta, 0.0)
	if _attack_flash_remaining <= 0.0:
		refresh_selection_visual()


## Old call site kept intact: tests/construction/building_grid_playground.gd places footprint-only
## buildings with no owner / economy / health via this exact signature.
func setup(p_grid: BuildGrid, p_anchor: Vector2i, p_footprint: Vector2i = Vector2i.ZERO) -> void:
	grid = p_grid
	anchor_cell = p_anchor
	if p_footprint != Vector2i.ZERO:
		footprint = BuildGrid.positive_footprint(p_footprint)
	if grid != null:
		global_position = grid.footprint_center(anchor_cell, footprint)
	_apply_footprint_visual()


func is_clickable() -> bool:
	return true


func is_player_character() -> bool:
	return false


func is_attackable() -> bool:
	return def != null and health != null and health.is_alive()


func is_alive() -> bool:
	return is_attackable()


func is_own(local_peer_id: int) -> bool:
	return owner_peer_id == local_peer_id


## Team id for vision purposes: the owner's role (structures belong to the Runner team in
## practice). Falls back to Runner when the owner is not in the roster.
func team_role() -> int:
	var entry: Variant = GameManager.players.get(owner_peer_id)
	if entry is Dictionary:
		return int((entry as Dictionary).get("role", RoleConfig.Role.RUNNER))
	return RoleConfig.Role.RUNNER


## Radius in pixels this structure reveals for its owner's team (BuildingDef.vision_range).
## 0.0 for legacy footprint-only buildings, which never act as vision sources.
func get_vision_range() -> float:
	return maxf(def.vision_range, 0.0) if def != null else 0.0


## True once the structure may reveal terrain: alive and past its first construction.
## An upgrading structure keeps its vision.
func provides_vision() -> bool:
	return def != null and is_attackable() and state != State.UNDER_CONSTRUCTION \
		and not is_queued_for_deletion()


## How far the structure is turned: 0 on the raster, along the ramp mouth on a ramp slot.
func facing_angle() -> float:
	return grid.footprint_angle(anchor_cell) if grid != null else 0.0


## Axis-aligned world rectangle covered by the footprint (same cell size as the hitbox; the box
## around it on a turned ramp slot).
func world_rect() -> Rect2:
	if grid != null and grid.is_slot(anchor_cell):
		return grid.footprint_world_rect(anchor_cell, footprint)
	var size_cells := BuildGrid.positive_footprint(footprint)
	var cell := grid.cell_size if grid != null else 32.0
	var pixel_size := Vector2(size_cells) * cell
	return Rect2(global_position - pixel_size * 0.5, pixel_size)


func selection_circle_radius() -> float:
	return selection_hit_radius() * 1.05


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
	var color := SelectionCircle.COLOR_OWN if is_own(GameManager.local_peer_id()) \
			else SelectionCircle.COLOR_RUNNER_TEAM
	_selection_circle.configure(selection_circle_radius(), color)
	_selection_circle.set_hover(_selection_hovered and not _selection_selected)
	_selection_circle.set_selected(_selection_selected)
	_refresh_heal_range_ring()


func _refresh_heal_range_ring() -> void:
	var show_ring := _selection_selected and is_heal_tower() and def.heal_radius > 0.0
	if _heal_range_ring == null:
		if not show_ring:
			return
		_heal_range_ring = RangeRing.new()
		_heal_range_ring.name = "HealRangeRing"
		_heal_range_ring.source = self
		add_child(_heal_range_ring)
	_heal_range_ring.radius = def.heal_radius if def != null else 0.0
	_heal_range_ring.visible = show_ring


## Whether the heal radius circle is showing (tests / tooling).
func is_heal_range_visible() -> bool:
	return _heal_range_ring != null and _heal_range_ring.visible


func flash_attack_target_circle(duration := 0.35) -> void:
	_attack_flash_remaining = maxf(duration, 0.05)
	refresh_selection_visual()


func selection_hit_radius() -> float:
	var size_cells := BuildGrid.positive_footprint(footprint)
	var cell := grid.cell_size if grid != null else 32.0
	return maxf(size_cells.x, size_cells.y) * cell * 0.55


func is_under_construction() -> bool:
	return state != State.IDLE


func build_progress() -> float:
	if _build_seconds <= 0.0:
		return 1.0
	return clampf(_build_elapsed / _build_seconds, 0.0, 1.0)


func build_cost() -> float:
	return def.cost_for_level(1) if def != null else 0.0


func can_upgrade() -> bool:
	return def != null and state == State.IDLE and level < def.max_level and not def.is_tiered()


func next_upgrade_cost() -> float:
	return def.cost_for_level(level + 1) if def != null else 0.0


func next_upgrade_minerals() -> float:
	return def.minerals_for_level(level + 1) if def != null else 0.0


func begin_upgrade() -> void:
	if not can_upgrade():
		return
	_begin_construction(level + 1)


## Tower specialization rules (WP-27 U-5): own finished Tower without a spec, the matching
## research at level 1+. Pure check used by the host and the building panel alike.
static func can_specialize(tower: Building, spec: int, research_levels: Dictionary) -> bool:
	if tower == null or not tower.is_tower() or tower.tower_spec >= 0:
		return false
	if tower.state == State.UNDER_CONSTRUCTION:
		return false
	var research_id := ResearchCatalog.research_for_spec(spec)
	return not research_id.is_empty() and int(research_levels.get(research_id, 0)) >= 1


func is_tower() -> bool:
	return def != null and def.kind == BuildingDef.Kind.TOWER


func is_heal_tower() -> bool:
	return def != null and def.kind == BuildingDef.Kind.HEAL_TOWER


func is_research_center() -> bool:
	return def != null and def.kind == BuildingDef.Kind.RESEARCH_CENTER


func is_collector_hub() -> bool:
	return def != null and def.kind == BuildingDef.Kind.COLLECTOR_HUB


## Collector Hub only: builds its drones, else null.
func drone_factory() -> DroneFactory:
	return get_node_or_null(^"DroneFactory") as DroneFactory


## Research Center only: its research (ResearchLab), else null.
func research_lab() -> ResearchLab:
	return _research_lab


## Heal Tower HP per pulse at the current level (+15 % per level, WP-33 R-4). 0.0 otherwise.
func current_heal_amount() -> float:
	if not is_heal_tower():
		return 0.0
	return def.heal_amount_for_level(level)


## Heal Tower seconds between pulses (fixed since WP-33). 0.0 for other kinds.
func current_heal_interval() -> float:
	if not is_heal_tower():
		return 0.0
	return def.heal_interval


## Crystals the owner has put into this structure: every level it has, plus the running
## upgrade (already paid). The Hunter's bounty is a share of this (WP-32 H-22).
func invested_crystals() -> float:
	if def == null:
		return 0.0
	if def.is_tiered():
		return def.cost_for_level(level) * def.extractor_bounty_weight
	var top := _target_level if state == State.UPGRADING else level
	var total := 0.0
	for lvl in range(1, maxi(top, 1) + 1):
		total += def.cost_for_level(lvl)
	return total


## Host-only. The Hunter who hit this structure within `window` seconds, else -1.
func recent_hunter_attacker(window: float) -> int:
	if _last_hunter_peer < 0 or _since_hunter_hit > window:
		return -1
	return _last_hunter_peer


func is_damaged() -> bool:
	return def != null and health != null and health.is_alive() \
		and health.current < max_health - DAMAGED_EPSILON


## Host-only. The single entry point for damage against a structure: the wall shield soaks
## first, health takes the rest. Returns the total actually applied (shield + health), which
## is what the attacker's Crystal income is paid on. `hunter_peer` (>= 0) is the Hunter who
## dealt it: remembered for the bounty, so a hit that destroys the structure pays him.
func apply_damage(amount: float, hunter_peer := -1) -> float:
	if not is_attackable() or amount <= 0.0:
		return 0.0
	if hunter_peer >= 0:
		_last_hunter_peer = hunter_peer
		_since_hunter_hit = 0.0
	var absorbed := shield.absorb(amount)
	sync_current_shield = shield.current
	var applied := absorbed
	var rest := amount - absorbed
	if rest > 0.0:
		applied += health.take_damage(rest, max_health)
	sync_current_health = health.current
	return applied


## How much more HP this level has than its price is worth (BuildingDef.toughness).
func toughness() -> float:
	return def.toughness_for_level(level) if def != null else 1.0


## Host-only. Restores health, never the shield (that recharges on its own). A structure
## still under its first construction cannot be repaired; an upgrading one can.
func repair(amount: float) -> float:
	if not is_attackable() or amount <= 0.0 or state == State.UNDER_CONSTRUCTION:
		return 0.0
	var before := health.current
	health.heal(amount, max_health)
	sync_current_health = health.current
	return health.current - before


## Host-only per-physics-frame tick. Safe to call while offline (OfflineMultiplayerPeer
## counts the local peer as the server), matching the rest of the host-authoritative code.
func server_tick(delta: float) -> void:
	if not is_attackable():
		return
	_since_hunter_hit += delta
	match state:
		State.UNDER_CONSTRUCTION:
			_tick_construction(delta)
		State.UPGRADING:
			_tick_construction(delta)
			_tick_active(delta)
			shield.tick(delta)
		State.IDLE:
			progress_ratio = 0.0
			_tick_active(delta)
			shield.tick(delta)
	sync_current_health = health.current
	sync_current_shield = shield.current


func _begin_construction(target_level: int, placed := false) -> void:
	_target_level = target_level
	state = State.UNDER_CONSTRUCTION if placed else State.UPGRADING
	_build_seconds = def.build_seconds_for_level(target_level) if def != null else 1.0
	## Sandbox "Instant build" switch: done on the next construction tick.
	if GameManager.debug_instant_build:
		_build_seconds = 0.0
	_build_elapsed = 0.0
	progress_ratio = 0.0
	if placed:
		level = target_level
		max_health = def.hp_for_level(target_level) if def != null else 100.0
		health.setup(max_health)
		sync_current_health = health.current
		max_shield = _shield_for_level(target_level)
		shield.setup(
			max_shield,
			def.shield_recharge_delay if def != null else 0.0,
			def.shield_recharge_per_second if def != null else 0.0
		)
		sync_current_shield = shield.current


func _tick_construction(delta: float) -> void:
	_build_elapsed = minf(_build_elapsed + delta, _build_seconds)
	progress_ratio = build_progress()
	if _build_elapsed >= _build_seconds:
		_complete_construction()


func _complete_construction() -> void:
	level = _target_level
	if def != null:
		var new_max := def.hp_for_level(level)
		var delta_max := new_max - max_health
		max_health = new_max
		if delta_max > 0.0:
			health.heal(delta_max, max_health)
		max_shield = _shield_for_level(level)
		shield.set_maximum(max_shield)
		sync_current_shield = shield.current
		_rebuild_tower_stats()
	state = State.IDLE
	progress_ratio = 0.0


func _tick_active(delta: float) -> void:
	if def == null:
		return
	match def.kind:
		BuildingDef.Kind.CRYSTAL_MINE, BuildingDef.Kind.CRYSTAL_EXTRACTOR:
			_tick_mine(delta)
		BuildingDef.Kind.COLLECTOR_HUB:
			drone_factory().server_tick(delta)
		BuildingDef.Kind.TOWER:
			_tick_tower(delta)
		BuildingDef.Kind.HEAL_TOWER:
			_tick_heal(delta)
		BuildingDef.Kind.RESEARCH_CENTER:
			if _research_lab != null:
				_research_lab.server_tick(delta)
		_:
			pass


func _tick_mine(delta: float) -> void:
	_mine_timer += delta
	var interval := def.income_interval()
	if interval <= 0.0 or _mine_timer < interval:
		return
	_mine_timer -= interval
	var amount := def.income_for_level(level)
	GameManager.grant_crystals(owner_peer_id, amount)
	## Blue crystal popups for mine ticks (local + clients via spawn_replicated).
	if amount > 0.0:
		_spawn_floating_number_on(self, amount, FloatingNumber.Kind.CRYSTAL)


func _tick_tower(delta: float) -> void:
	_refresh_spec_stats()
	attack.tick(delta)
	## An upgrading Tower holds fire until the new level is done (it keeps vision and shield).
	if state == State.UPGRADING:
		_spec_state.track_target(tower_spec, null, delta)
		return
	var target := _tower_target()
	if target == null or not attack.in_attack_range(global_position, target):
		_spec_state.track_target(tower_spec, null, delta)
		return
	_spec_state.track_target(tower_spec, target, delta)
	if not attack.can_swing():
		return
	attack.mark_swung()
	_perform_tower_attack(target as Unit)


## Host-only (called from server_tick). Pulse model: every current_heal_interval() seconds,
## heals ONE own, finished, damaged structure within def.heal_radius (the focus first, else
## the nearest; WP-33 R-4) by current_heal_amount() through Building.repair() — HP only, the
## shield recharges on its own. Ownership mirrors RepairSkill.can_repair (owner_peer_id
## match). Several Heal Towers on one structure stack. One REGEN floating number per pulse.
func _tick_heal(delta: float) -> void:
	var interval := current_heal_interval()
	var amount := current_heal_amount()
	if interval <= 0.0 or amount <= 0.0 or def.heal_radius <= 0.0:
		return
	_tick_emergency_heal(delta)
	_heal_pulse_timer += delta
	while _heal_pulse_timer >= interval:
		_heal_pulse_timer -= interval
		_heal_pulse(amount)


## Host. Emergency Heal research (WP-27): a burst on an own structure below the threshold, then
## a per-tower cooldown.
func _tick_emergency_heal(delta: float) -> void:
	_emergency_cooldown_left = maxf(_emergency_cooldown_left - delta, 0.0)
	if _emergency_cooldown_left > 0.0:
		return
	var healed := BaseResearchEffects.try_emergency_heal(self)
	if healed <= 0.0:
		return
	_emergency_cooldown_left = BaseResearchEffects.emergency_cooldown()
	GameLog.info("CONSTRUCTION", "%s emergency heal %.0f HP" % [name, healed])


func _heal_pulse(amount: float) -> void:
	var shield_share := BaseResearchEffects.shield_restore_share(owner_peer_id)
	for structure in heal_pulse_targets():
		var healed := structure.repair(amount * structure.toughness())
		if healed >= 1.0:
			_spawn_floating_number_on(structure, healed, FloatingNumber.Kind.REGEN)
		## Shield Restore research (WP-27): the pulse also refills the shield.
		if shield_share > 0.0 and structure.shield.has_shield():
			structure.shield.restore(amount * structure.toughness() * shield_share)
			structure.sync_current_shield = structure.shield.current


## Structures healed per pulse: always one since WP-33 (R-4); 0 for every other kind.
func heal_target_count() -> int:
	if def == null or def.kind != BuildingDef.Kind.HEAL_TOWER:
		return 0
	return 1


## The structures the next pulse heals (heal_target_count() of them): the owner's heal focus
## first while it is damaged, then the nearest damaged own structures in range.
func heal_pulse_targets() -> Array[Building]:
	var candidates := heal_targets()
	var focus := heal_focus()
	candidates.sort_custom(func(a: Building, b: Building) -> bool:
		if (a == focus) != (b == focus):
			return a == focus
		return global_position.distance_squared_to(a.global_position) 			< global_position.distance_squared_to(b.global_position)
	)
	return candidates.slice(0, heal_target_count())


## The structure set as heal focus, or null (none set / destroyed / no longer valid).
func heal_focus() -> Building:
	if heal_focus_name.is_empty() or not is_inside_tree() or get_parent() == null:
		return null
	var structure := get_parent().get_node_or_null(NodePath(heal_focus_name)) as Building
	if structure == null or structure.is_queued_for_deletion() or not can_heal_focus(structure):
		return null
	return structure


## Whether `structure` may be this Heal Tower's focus: any own structure (Wall, Tower,
## Crystal Mine, another Heal Tower — never itself) within heal_radius. It may be full right
## now — the focus is kept and takes priority again once it is damaged.
func can_heal_focus(structure: Building) -> bool:
	if not is_heal_tower() or structure == null or not is_instance_valid(structure) or structure == self:
		return false
	if structure.def == null or structure.owner_peer_id != owner_peer_id:
		return false
	return global_position.distance_to(structure.global_position) <= def.heal_radius


## Host-only. `structure` = null clears the focus (back to the nearest damaged structure).
func set_heal_focus(structure: Building) -> bool:
	if not is_heal_tower():
		return false
	if structure == null:
		heal_focus_name = ""
		return true
	if not can_heal_focus(structure):
		return false
	heal_focus_name = str(structure.name)
	return true


## Every own structure this Heal Tower could heal right now — Walls, Towers, Crystal Mines and
## other Heal Towers (never itself): damaged, finished, in range. The pulse only takes
## heal_pulse_targets() of them. Empty for every other kind.
func heal_targets() -> Array[Building]:
	var result: Array[Building] = []
	if def == null or def.kind != BuildingDef.Kind.HEAL_TOWER or not is_inside_tree():
		return result
	## Shield Restore research: a structure whose shield is not full is worth a pulse too.
	var restores_shield := BaseResearchEffects.shield_restore_share(owner_peer_id) > 0.0
	for node in get_tree().get_nodes_in_group("buildings"):
		var structure := node as Building
		if structure == null or structure == self or structure.def == null:
			continue
		if structure.owner_peer_id != owner_peer_id:
			continue
		if structure.state == State.UNDER_CONSTRUCTION:
			continue
		if not structure.is_damaged() and not (restores_shield and structure.shield.is_missing()):
			continue
		if structure.is_queued_for_deletion():
			continue
		if global_position.distance_to(structure.global_position) > def.heal_radius:
			continue
		result.append(structure)
	return result


## The Hunter this Tower shoots now: its attack focus while that one is in attack range, else
## the nearest Hunter (the focus is kept and wins again once it comes back into range).
func _tower_target() -> Node2D:
	var focus := attack.explicit_target
	if focus != null and is_instance_valid(focus) and not attack.in_attack_range(global_position, focus):
		attack.explicit_target = null
		var nearest := attack.pick_target(global_position, _hunter_candidates())
		attack.explicit_target = focus
		return nearest
	return attack.pick_target(global_position, _hunter_candidates())


## Tower attack focus (RMB on a Hunter with the Tower selected, docs/controls.README.md §6):
## a finished Tower that is not upgrading can focus an attackable Hunter in its attack range.
func can_attack_focus(target: Unit) -> bool:
	if not is_tower() or state != State.IDLE or target == null or not is_instance_valid(target):
		return false
	if target.role() != RoleConfig.Role.HUNTER or not target.is_attackable():
		return false
	return attack.in_attack_range(global_position, target)


## Host-only. `target` = null clears the focus (back to the nearest Hunter).
func set_attack_focus(target: Unit) -> bool:
	if not is_tower():
		return false
	if target == null:
		attack.explicit_target = null
		return true
	if not can_attack_focus(target):
		return false
	attack.explicit_target = target
	return true


## The Hunter set as attack focus, or null (none / dead / gone).
func attack_focus() -> Unit:
	var focus := attack.explicit_target as Unit if attack != null else null
	if focus == null or not is_instance_valid(focus) or not focus.is_attackable():
		return null
	return focus


func _hunter_candidates() -> Array[Node2D]:
	var result: Array[Node2D] = []
	for node in get_tree().get_nodes_in_group("units"):
		var unit := node as Unit
		if unit == null or not unit.is_attackable():
			continue
		if unit.role() != RoleConfig.Role.HUNTER:
			continue
		result.append(unit)
	return result


## Host-only. The swing is resolved here but the HP only drops when the projectile lands,
## so the shot on screen and the damage number always agree.
func _perform_tower_attack(target: Unit) -> void:
	if target == null or not is_instance_valid(target):
		return
	var result := CombatDamage.resolve_ranged(stats, target.stats)
	## Focus (WP-27): the longer on the same Hunter, the harder the shot.
	var damage := float(result.damage) * _spec_state.damage_multiplier(tower_spec, spec_level())
	_spawn_projectile(target, _on_projectile_hit.bind(damage, bool(result.critical)))
	_broadcast_projectile(target)


## Impact callback bound per shot. `hit_target` is supplied by the projectile, which only
## fires the callback while the target is still a valid, attackable instance.
func _on_projectile_hit(hit_target: Node2D, damage: float, critical: bool) -> void:
	var target := hit_target as Unit
	if target == null or not is_instance_valid(target) or not target.is_attackable():
		return
	if damage <= 0.0:
		return
	var target_max := target.stats.final_value(StatBlock.Stat.MAX_HEALTH)
	var applied: float = target.health.take_damage(damage, target_max)
	target.sync_health = target.health.current
	GameManager.match_stats.add(owner_peer_id, MatchStats.Stat.TOWER_DAMAGE, applied)
	## Frost / Wound (WP-27): a landed shot (not one Phase swallowed) applies the status.
	if applied > 0.0:
		TowerSpecialization.on_hit(tower_spec, spec_level(), target)
	GameLog.info(
		"COMBAT",
		"%s (tower) hit %s for %.1f%s" % [
			name,
			str(target.peer_id),
			applied,
			" (crit)" if critical else "",
		]
	)
	if applied > 0.0:
		var kind := FloatingNumber.Kind.CRIT if critical else FloatingNumber.Kind.DAMAGE
		_spawn_floating_number_on(target, applied, kind)


func _spawn_floating_number_on(target: Node2D, value: float, kind: FloatingNumber.Kind) -> void:
	## Same host-local + authority unreliable pattern as Unit (shared in FloatingNumber).
	FloatingNumber.spawn_replicated(self, target, value, kind)


@rpc("authority", "unreliable")
func _rpc_floating_number(target_path: NodePath, value: float, kind: int) -> void:
	FloatingNumber.receive_rpc(self, target_path, value, kind)


func _spawn_projectile(target: Node2D, on_hit: Callable) -> void:
	if target == null or not is_instance_valid(target) or not is_inside_tree():
		return
	var host := get_tree().current_scene
	if host == null:
		host = get_parent()
	if host == null:
		return
	var projectile := PROJECTILE_SCENE.instantiate() as Projectile
	if projectile == null:
		return
	fired.emit(target)
	host.add_child(projectile)
	projectile.setup(global_position, target, _projectile_speed(), on_hit)


## Cosmetic copy for the other peers. Unreliable and unspawned on purpose: a dropped shot
## costs a missing sprite, never a desynced hit point. Skipped when nobody else is
## connected, which also covers the offline case (OfflineMultiplayerPeer has no peers), so
## a single-player host still sees exactly one projectile.
func _broadcast_projectile(target: Node2D) -> void:
	if multiplayer == null or not multiplayer.has_multiplayer_peer():
		return
	if multiplayer.get_peers().is_empty():
		return
	_rpc_show_projectile.rpc(target.get_path())


@rpc("authority", "unreliable")
func _rpc_show_projectile(target_path: NodePath) -> void:
	if _is_net_server():
		return
	var target := get_node_or_null(target_path) as Node2D
	if target == null:
		return
	_spawn_projectile(target, Callable())


func _projectile_speed() -> float:
	if def == null or def.tower_projectile_speed <= 0.0:
		return DEFAULT_PROJECTILE_SPEED
	return def.tower_projectile_speed


## Seeds the combat sheet once, at _ready. Never touches HealthComponent: a tower's HP is
## def.hp_for_level(level) and tower_base_stats.max_health is only a readable mirror of it.
func _setup_tower_stats() -> void:
	if not is_tower():
		return
	if def.tower_base_stats == null:
		## StatSheet would fall back to StatBlock defaults (attack_range 0): a tower that never fires.
		push_warning("%s: tower def '%s' has no tower_base_stats" % [name, def.id])
	stats.stats_changed.connect(_apply_derived_stats)
	stats.set_base(def.tower_base_stats)
	_rebuild_tower_stats()


## Mirrors Unit._apply_derived_stats(): the attack controller is a view of the stat sheet.
func _apply_derived_stats() -> void:
	if attack == null or not is_tower():
		return
	var attack_speed := stats.final_value(StatBlock.Stat.ATTACK_SPEED)
	if attack_speed > 0.0:
		attack.attack_interval = 1.0 / attack_speed
	var reach := stats.final_value(StatBlock.Stat.ATTACK_RANGE)
	attack.attack_range = reach
	attack.acquisition_range = reach


## Rebuilds the tower's modifiers from its level: ranged damage x def.tower_damage_multiplier
## (1.15^(level-1), WP-33 R-3). The multiplier is applied as one PERCENT modifier, so the
## level growth compounds (tower_damage_growth) instead of summing. Only RANGED_DAMAGE, not
## StatModifier.Scope.ALL_DAMAGE: a tower never swings melee and CombatDamage.resolve_ranged()
## reads this one stat.
func _rebuild_tower_stats() -> void:
	if not is_tower():
		return
	stats.clear_modifiers()
	var bonus := def.tower_damage_multiplier(level) - 1.0
	if not is_zero_approx(bonus):
		var modifier := StatModifier.new()
		modifier.kind = StatModifier.Kind.PERCENT
		modifier.scope = StatModifier.Scope.ONE_STAT
		modifier.stat = StatBlock.Stat.RANGED_DAMAGE
		modifier.value = bonus
		modifier.source = "tower_level"
		stats.add_modifier(modifier)
	## Warden (WP-27): more attack range, scaled by the owner's research level.
	var reach_bonus := TowerSpecialization.range_bonus(tower_spec, spec_level())
	if reach_bonus > 0.0:
		var reach := StatModifier.new()
		reach.kind = StatModifier.Kind.PERCENT
		reach.scope = StatModifier.Scope.ONE_STAT
		reach.stat = StatBlock.Stat.ATTACK_RANGE
		reach.value = reach_bonus
		reach.source = "tower_warden"
		stats.add_modifier(reach)
	_applied_stats_level = level
	_applied_spec_key = _spec_key()
	_apply_derived_stats()


## Research level behind this Tower's specialization (0 = none / not researched), read from
## the owner's replicated roster entry, so host and clients agree.
func spec_level() -> int:
	if not is_tower() or tower_spec < 0:
		return 0
	return TowerSpecialization.level_for(tower_spec, owner_peer_id)


## F-9: a newly chosen spec or a research level-up applies to this Tower at once.
func _refresh_spec_stats() -> void:
	if is_tower() and _spec_key() != _applied_spec_key:
		_rebuild_tower_stats()


func _spec_key() -> int:
	return (tower_spec + 1) * 100 + spec_level()


## Walls get a shield only from the owner's "wall_shield" research (WP-27, Lastenheft R-2):
## value x the Wall's max HP at `p_level` (BaseResearchEffects); 0 for every other kind.
func _shield_for_level(p_level: int) -> float:
	if def == null:
		return 0.0
	return BaseResearchEffects.wall_shield_for(def, owner_peer_id, def.hp_for_level(maxi(p_level, 1)))


## Host. F-9: a finished research applies at once to existing structures — here the owner's
## Wall Shield (a larger maximum grants the difference immediately, ShieldComponent.set_maximum).
func _on_research_changed(peer_id: int, research_id: String, _level: int) -> void:
	if peer_id != owner_peer_id or research_id != BaseResearchEffects.WALL_SHIELD:
		return
	refresh_research_shield()


## Host. Re-reads the shield maximum from the owner's research (F-9, tests).
func refresh_research_shield() -> void:
	if def == null or not _is_net_server():
		return
	var target := _shield_for_level(level)
	if is_equal_approx(target, max_shield):
		return
	max_shield = target
	shield.set_maximum(max_shield)
	sync_current_shield = shield.current


func _apply_synced_state() -> void:
	max_health = def.hp_for_level(maxi(level, 1)) if def != null else max_health
	health.set_from_sync(sync_current_health, max_health)
	shield.set_from_sync(sync_current_shield, max_shield)
	if is_tower() and level != _applied_stats_level:
		## The replicated level changed: remote players see the real tower damage.
		_rebuild_tower_stats()
	## The replicated spec / the owner's research level changed: same range on every peer.
	_refresh_spec_stats()


func _refresh_visuals() -> void:
	## A Collector Hub shows the drone it is building in the same bar.
	var producing := state == State.IDLE and is_collector_hub() and drone_factory().queued > 0
	if state == State.IDLE and _shown_idle and not producing:
		return
	_shown_idle = state == State.IDLE and not producing
	if progress_bar != null:
		progress_bar.visible = not _shown_idle
		progress_bar.value = (drone_factory().progress if producing else progress_ratio) * 100.0
	modulate = Color(1, 1, 1, 0.6) if state == State.UNDER_CONSTRUCTION else Color.WHITE


func _on_health_changed(current: float, maximum: float) -> void:
	if health_bar != null:
		## Structures: bar only while damaged (HealthBar.show_when_full is false).
		health_bar.update_for_health(current, maximum)


func _on_shield_changed(current: float, maximum: float) -> void:
	if shield_bar == null:
		return
	if maximum <= 0.0:
		shield_bar.visible = false
		return
	## Same rule as HP: hide the shield strip while it is full.
	shield_bar.show_when_full = false
	shield_bar.update_for_health(current, maximum)


func _on_died() -> void:
	_notify_selection_cleared()
	if _is_net_server():
		GameLog.info("CONSTRUCTION", "%s destroyed" % name)
		## Bounty (WP-32 H-22): the Hunter whose hit brought it down gets his share.
		if _last_hunter_peer >= 0:
			GameManager.match_stats.add(_last_hunter_peer, MatchStats.Stat.DESTROYED)
			GameManager.award_structure_bounty(_last_hunter_peer, invested_crystals(), str(name))
		## Research Center: a running research is refunded like a cancel (WP-27 F-4).
		if _research_lab != null:
			_research_lab.server_on_removed()
		queue_free()


## Sandbox tool (SandboxBalanceTuner.apply_live). Re-seeds everything this structure baked in
## from its BuildingDef when it was built: max HP, the wall shield and the tower stat sheet.
## The damage already taken is kept as a share of max HP, so raising a Wall's HP in the balance
## editor does not quietly heal a wall the Hunter is chewing through.
func debug_refresh_from_def() -> void:
	if def == null or health == null:
		return
	## A structure that already fell is left alone: health.setup() would revive it, and the
	## take_damage below would kill it a second time — paying the Hunter his bounty twice.
	if not health.is_alive():
		return
	var share := clampf(health.current / max_health, 0.0, 1.0) if max_health > 0.0 else 1.0
	max_health = def.hp_for_level(maxi(level, 1))
	health.setup(max_health)
	if share < 1.0:
		health.take_damage(max_health * (1.0 - share), max_health)
	sync_current_health = health.current
	max_shield = _shield_for_level(level)
	shield.set_maximum(max_shield)
	sync_current_shield = shield.current
	if is_tower():
		## set_base re-emits stats_changed, so an edited tower_base_stats reaches the
		## attack controller even though the StatBlock object itself did not change.
		stats.set_base(def.tower_base_stats)
		_rebuild_tower_stats()


## Host-only. The owner demolishes this structure (ConstructionManager._server_destroy). If a
## Hunter hit it within the deny window, he still gets the bounty — demolishing never denies.
## Returns the bounty paid (0 when none).
func server_demolish() -> float:
	var paid := 0.0
	if _is_net_server() and def != null:
		var window := GameManager.economy_config.bounty_deny_window \
			if GameManager.economy_config != null else 0.0
		var hunter := recent_hunter_attacker(window)
		if hunter >= 0:
			paid = GameManager.award_structure_bounty(hunter, invested_crystals(), str(name))
		## Paid once: the queued free must not pay again from a late _on_died.
		_last_hunter_peer = -1
		if _research_lab != null:
			_research_lab.server_on_removed()
	queue_free()
	return paid


func _notify_selection_cleared() -> void:
	if not is_inside_tree():
		return
	var manager := SelectionQueries.manager(get_tree())
	if manager != null and manager.has_method("notify_entity_removed"):
		manager.call("notify_entity_removed", self)


func _ensure_selection_circle() -> void:
	if _selection_circle != null:
		return
	_selection_circle = SelectionCircle.new()
	_selection_circle.name = "SelectionCircle"
	add_child(_selection_circle)
	move_child(_selection_circle, 0)


func _is_net_server() -> bool:
	return is_inside_tree() and multiplayer != null and multiplayer.is_server()

func _exit_tree() -> void:
	_notify_selection_cleared()


## Base plate under the 3D model: shows the solid footprint (see _apply_footprint_visual).
const FOOTPRINT_PLATE_COLOR := Color(0.05, 0.02, 0.02, 0.5)
const FOOTPRINT_EDGE_COLOR := Color(0.0, 0.0, 0.0, 0.65)


func _apply_footprint_visual() -> void:
	var size_cells := BuildGrid.positive_footprint(footprint)
	var cell := grid.cell_size if grid != null else 32.0
	var pixel_size := Vector2(size_cells) * cell
	if collision_shape == null:
		collision_shape = get_node_or_null("CollisionShape2D") as CollisionShape2D
	if collision_shape == null:
		collision_shape = CollisionShape2D.new()
		collision_shape.name = "CollisionShape2D"
		add_child(collision_shape)
	var rect := RectangleShape2D.new()
	rect.size = pixel_size
	collision_shape.shape = rect
	collision_shape.position = Vector2.ZERO
	collision_shape.rotation = facing_angle()

	if visual == null:
		visual = get_node_or_null("Visual") as Polygon2D
	if visual == null:
		visual = Polygon2D.new()
		visual.name = "Visual"
		add_child(visual)
		move_child(visual, 0)
	var half := pixel_size * 0.5
	visual.polygon = PackedVector2Array([
		Vector2(-half.x, -half.y),
		Vector2(half.x, -half.y),
		Vector2(half.x, half.y),
		Vector2(-half.x, half.y),
	])
	## A dark base plate the size of the real footprint: models are narrower than their cells, and
	## without the plate a gap between two structures looks walkable although their colliders touch
	## (2026-12-02 feedback).
	visual.color = fill_color if def == null else FOOTPRINT_PLATE_COLOR
	visual.visible = true
	visual.rotation = facing_angle()
	_apply_footprint_edge(half, def != null)


## Dark outline around the base plate.
func _apply_footprint_edge(half: Vector2, shown: bool) -> void:
	var edge := get_node_or_null("FootprintEdge") as Line2D
	if edge == null:
		edge = Line2D.new()
		edge.name = "FootprintEdge"
		edge.width = 2.0
		edge.closed = true
		edge.default_color = FOOTPRINT_EDGE_COLOR
		add_child(edge)
		move_child(edge, mini(1, get_child_count() - 1))
	var inset := half - Vector2.ONE
	edge.points = PackedVector2Array([
		Vector2(-inset.x, -inset.y), Vector2(inset.x, -inset.y),
		Vector2(inset.x, inset.y), Vector2(-inset.x, inset.y),
	])
	edge.visible = shown
	edge.rotation = facing_angle()

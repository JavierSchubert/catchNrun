class_name RunnerResearchEffects
extends RefCounted
## What the Character-tab research (and Repair Efficiency) does to the owner's Runner unit
## (WP-27, Lastenheft §5.2, docs/research.README.md). One instance per Runner Unit, created in
## Unit._ready. Levels come from GameManager.research_level(peer, id) — the replicated roster —
## so every peer builds the same stat modifiers; only healing runs on the host.
##
##   toughness          +value max Health (FLAT modifier; the Unit fills the new HP on the host)
##   first_aid          value HP/s, starting `duration` s after the last hit taken (host)
##   light_feet         +value movement speed while no Hunter is within `threshold` px (F-6)
##   repair_efficiency  repair restores value more per second (repair_multiplier)
## Dodge Roll lives in DodgeRoll (src/skills/dodge_roll.gd).

const TOUGHNESS := "toughness"
const FIRST_AID := "first_aid"
const LIGHT_FEET := "light_feet"
const REPAIR_EFFICIENCY := "repair_efficiency"
## Seconds between two "is a Hunter near?" checks for Light Feet.
const LIGHT_FEET_CHECK := 0.2

var _unit: Unit
var _toughness_modifier: StatModifier
var _applied_toughness_level := 0
var _light_modifier: StatModifier
var _light_active := false
var _light_level := 0
var _light_check_in := 0.0
## Host: seconds since this Runner last lost HP (First Aid waits `duration`).
var _since_hit := INF
var _first_aid_fx := 0.0


func _init(unit: Unit) -> void:
	_unit = unit


static func level(peer_id: int, research_id: String) -> int:
	return GameManager.research_level(peer_id, research_id)


static func _def(research_id: String) -> ResearchDef:
	return ResearchCatalog.get_def(research_id)


## Repair speed multiplier for `peer_id` (1.0 without Repair Efficiency).
static func repair_multiplier(peer_id: int) -> float:
	var lvl := level(peer_id, REPAIR_EFFICIENCY)
	return 1.0 + (_def(REPAIR_EFFICIENCY).value(lvl) if lvl > 0 else 0.0)


## True when a living Hunter stands within `radius` px of `at` (Light Feet, F-6).
static func hunter_within(tree: SceneTree, at: Vector2, radius: float) -> bool:
	if tree == null:
		return false
	for node in tree.get_nodes_in_group("units"):
		var other := node as Unit
		if other == null or not other.is_alive() or other.role() != RoleConfig.Role.HUNTER:
			continue
		if other.global_position.distance_to(at) <= radius:
			return true
	return false


## Every peer, every physics frame: keeps the stat modifiers in line with the research levels
## and the Hunter distance.
func tick(delta: float) -> void:
	if _unit == null or not is_instance_valid(_unit):
		return
	_refresh_toughness()
	_light_check_in -= delta
	if _light_check_in <= 0.0:
		_light_check_in = LIGHT_FEET_CHECK
		refresh_light_feet()


func _refresh_toughness() -> void:
	var lvl := level(_unit.peer_id, TOUGHNESS)
	if lvl == _applied_toughness_level:
		return
	_applied_toughness_level = lvl
	if _toughness_modifier != null:
		_unit.stats.remove_modifier(_toughness_modifier)
		_toughness_modifier = null
	if lvl <= 0:
		return
	_toughness_modifier = StatModifier.new()
	_toughness_modifier.kind = StatModifier.Kind.FLAT
	_toughness_modifier.stat = StatBlock.Stat.MAX_HEALTH
	_toughness_modifier.value = _def(TOUGHNESS).value(lvl)
	_toughness_modifier.source = "research:%s" % TOUGHNESS
	## Unit._apply_derived_stats fills the extra HP on the host.
	_unit.stats.add_modifier(_toughness_modifier)


## Re-evaluates Light Feet now (tests call it directly).
func refresh_light_feet() -> void:
	var lvl := level(_unit.peer_id, LIGHT_FEET)
	var def := _def(LIGHT_FEET)
	var active := lvl > 0 and _unit.is_inside_tree() \
		and not hunter_within(_unit.get_tree(), _unit.global_position, def.threshold)
	if active == _light_active and lvl == _light_level:
		return
	_light_active = active
	_light_level = lvl
	if _light_modifier != null:
		_unit.stats.remove_modifier(_light_modifier)
		_light_modifier = null
	if not active:
		return
	_light_modifier = StatModifier.new()
	_light_modifier.kind = StatModifier.Kind.PERCENT
	_light_modifier.stat = StatBlock.Stat.MOVEMENT_SPEED
	_light_modifier.value = def.value(lvl)
	_light_modifier.source = "research:%s" % LIGHT_FEET
	_unit.stats.add_modifier(_light_modifier)


func is_light_feet_active() -> bool:
	return _light_active


## Host: any HP loss restarts the First Aid delay (Unit._on_health_changed_for_regen).
func on_damage_taken() -> void:
	_since_hit = 0.0


## Host, every combat tick: First Aid regeneration. Separate from the role's own regeneration
## (a Runner has none): it adds on top instead of replacing it.
func server_tick(delta: float) -> void:
	if _unit == null or not _unit.is_alive():
		return
	var before_tick := _since_hit
	_since_hit += delta
	var lvl := level(_unit.peer_id, FIRST_AID)
	if lvl <= 0:
		return
	var def := _def(FIRST_AID)
	## Only the part of this step past the delay heals.
	var healing_time := minf(delta, _since_hit - maxf(before_tick, def.duration))
	if healing_time <= 0.0:
		return
	var maximum := _unit.stats.final_value(StatBlock.Stat.MAX_HEALTH)
	var before := _unit.health.current
	_unit.health.heal(def.value(lvl) * healing_time, maximum)
	var healed := _unit.health.current - before
	if healed <= 0.0:
		return
	_unit.sync_health = _unit.health.current
	_first_aid_fx += healed
	if _first_aid_fx >= 1.0:
		_unit._spawn_floating_number_on(_unit, _first_aid_fx, FloatingNumber.Kind.REGEN)
		_first_aid_fx = 0.0

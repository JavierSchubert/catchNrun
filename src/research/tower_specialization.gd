class_name TowerSpecialization
extends RefCounted
## What a specialized Tower does in combat (WP-27, docs/progression_rework.README.md §5.2 Tower
## tab, F-8 / F-9; docs/research.README.md "Effects — Tower"). One instance per Tower holds the
## Focus ramp; the rest is pure rules. Values come from balance/research/tower_*.tres; the
## strength is the OWNER's research level of the spec's research (GameManager.research_level,
## replicated in the roster, so clients read the same level).
##   Focus   damage +secondary(level) per second on the same Hunter, capped at +value(level);
##           resets when the Tower switches or loses its target (F-8)
##   Frost   each hit: HunterStatus FROST, strength value(level), for the research's duration
##   Wound   each hit: HunterStatus WOUND, strength value(level), for the research's duration
##   Warden  attack range +value(level) (a PERCENT modifier in Building._rebuild_tower_stats)
## F-9: Building re-reads (spec, level) every tick and rebuilds its stats when either changed,
## so a spec chosen or a research levelled applies to existing Towers at once.

## Host-only Focus ramp: the target being focused and the seconds on it.
var _focus_target_id := 0
var _focus_seconds := 0.0


## Research level that powers `spec` for `owner_peer_id` (0 = no spec / not researched).
static func level_for(spec: int, owner_peer_id: int) -> int:
	var research_id := ResearchCatalog.research_for_spec(spec)
	if research_id.is_empty():
		return 0
	return GameManager.research_level(owner_peer_id, research_id)


static func def_for(spec: int) -> ResearchDef:
	return ResearchCatalog.get_def(ResearchCatalog.research_for_spec(spec))


## Focus bonus after `seconds` on the same target at research `level` (0.3 = +30 %).
static func focus_bonus(level: int, seconds: float) -> float:
	var def := def_for(BuildingDef.TowerSpec.FOCUS)
	if def == null or level <= 0:
		return 0.0
	return minf(def.secondary(level) * maxf(seconds, 0.0), def.value(level))


## Warden range bonus for `spec` at `level` (0.25 = +25 %); 0 for every other spec.
static func range_bonus(spec: int, level: int) -> float:
	if spec != BuildingDef.TowerSpec.WARDEN or level <= 0:
		return 0.0
	var def := def_for(spec)
	return def.value(level) if def != null else 0.0


## Host, every Tower tick: `target` is the Hunter the Tower holds in range right now (null when
## it has none). Counts Focus time on the same target; any switch or loss restarts it.
func track_target(spec: int, target: Node, delta: float) -> void:
	if spec != BuildingDef.TowerSpec.FOCUS or target == null or not is_instance_valid(target):
		reset_focus()
		return
	var target_id := target.get_instance_id()
	if target_id != _focus_target_id:
		_focus_target_id = target_id
		_focus_seconds = 0.0
		return
	_focus_seconds += maxf(delta, 0.0)


func reset_focus() -> void:
	_focus_target_id = 0
	_focus_seconds = 0.0


func focus_seconds() -> float:
	return _focus_seconds


## Damage multiplier of the next shot (Focus only; 1.0 otherwise).
func damage_multiplier(spec: int, level: int) -> float:
	if spec != BuildingDef.TowerSpec.FOCUS:
		return 1.0
	return 1.0 + focus_bonus(level, _focus_seconds)


## Host, when a shot lands on `target` (a Hunter Unit): Frost / Wound apply their status.
static func on_hit(spec: int, level: int, target: Node) -> void:
	if level <= 0 or target == null or not target.has_method("apply_tower_status"):
		return
	var kind := -1
	match spec:
		BuildingDef.TowerSpec.FROST:
			kind = HunterStatus.Kind.FROST
		BuildingDef.TowerSpec.WOUND:
			kind = HunterStatus.Kind.WOUND
	if kind < 0:
		return
	var def := def_for(spec)
	if def == null:
		return
	target.call("apply_tower_status", kind, def.value(level), def.duration)

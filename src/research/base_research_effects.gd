class_name BaseResearchEffects
extends RefCounted
## What the Base-tab research does to an owner's structures (WP-27, Lastenheft §5.2 Base,
## docs/research.README.md). Pure rules + small host helpers; Building calls them from its
## wall-shield / heal-tower hooks. Levels come from GameManager.research_level(owner, id), which
## lives in the replicated roster, so clients read the same values.
##
##   wall_shield     Walls get a recharging shield of value x their max HP (F-9: existing
##                   Walls get it at once when the research finishes).
##   heal_emergency  A Heal Tower burst-heals value x max HP of an own structure in its radius
##                   that fell below `threshold` HP; then waits `cooldown` seconds.
##   heal_shield     Heal Tower pulses also refill shields by value x the pulse heal; a Wall
##                   whose shield is not full counts as a heal target (needs wall_shield).
## Repair Efficiency is a Runner effect (RunnerResearchEffects.repair_multiplier).

const WALL_SHIELD := "wall_shield"
const HEAL_EMERGENCY := "heal_emergency"
const HEAL_SHIELD := "heal_shield"


static func level(owner_peer: int, research_id: String) -> int:
	return GameManager.research_level(owner_peer, research_id)


static func _def(research_id: String) -> ResearchDef:
	return ResearchCatalog.get_def(research_id)


## Wall shield maximum for a Wall with `max_hp` owned by `owner_peer` (0 without research or
## for any other kind).
static func wall_shield_for(def: BuildingDef, owner_peer: int, max_hp: float) -> float:
	if def == null or def.kind != BuildingDef.Kind.WALL or max_hp <= 0.0:
		return 0.0
	var lvl := level(owner_peer, WALL_SHIELD)
	if lvl <= 0:
		return 0.0
	return max_hp * _def(WALL_SHIELD).value(lvl)


## Heal share of an Emergency Heal at `lvl` (0 = not researched).
static func emergency_heal_share(lvl: int) -> float:
	return _def(HEAL_EMERGENCY).value(lvl) if lvl > 0 else 0.0


static func emergency_threshold() -> float:
	return _def(HEAL_EMERGENCY).threshold


static func emergency_cooldown() -> float:
	return _def(HEAL_EMERGENCY).cooldown


## Shield restored per HP of a Heal Tower pulse for `owner_peer` (0 without Shield Restore or
## without Wall Shield — the requirement must hold, even if levels were set by hand).
static func shield_restore_share(owner_peer: int) -> float:
	if level(owner_peer, WALL_SHIELD) <= 0:
		return 0.0
	var lvl := level(owner_peer, HEAL_SHIELD)
	return _def(HEAL_SHIELD).value(lvl) if lvl > 0 else 0.0


## Host. Emergency Heal for one Heal Tower: the most-hurt own structure in its radius below the
## threshold gets value x its max HP at once. Returns the HP healed (0 = nothing triggered).
## The caller owns the per-tower cooldown.
static func try_emergency_heal(tower: Building) -> float:
	if tower == null or not tower.is_heal_tower():
		return 0.0
	var share := emergency_heal_share(level(tower.owner_peer_id, HEAL_EMERGENCY))
	if share <= 0.0:
		return 0.0
	var threshold := emergency_threshold()
	var target: Building = null
	var lowest := INF
	for structure in tower.heal_targets():
		if structure.max_health <= 0.0:
			continue
		var ratio := structure.health.current / structure.max_health
		if ratio < threshold and ratio < lowest:
			lowest = ratio
			target = structure
	if target == null:
		return 0.0
	return target.repair(target.max_health * share)

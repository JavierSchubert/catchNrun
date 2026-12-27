class_name SeekSkill
extends RefCounted
## Hunter `seek` (WP-43): targeted cast that reveals a small area of the map for the casting
## Hunter only, for `duration_at(rank)` seconds, then sits on `cooldown`. The area's radius is
## `value_at(rank)`; it has no cast range (anywhere on the map) and ignores cliff levels, so it
## can scout a plateau top from the lowland. Cast validation lives here so the skill slot, the
## Q hotkey, the RPC, the bot and tests agree.

const DEF: SkillDef = preload("res://balance/skills/seek.tres")


static func can_cast(caster: Unit) -> bool:
	if caster == null or not is_instance_valid(caster) or not caster.is_alive():
		return false
	if caster.role() != DEF.role:
		return false
	return GameManager.phase == GameManager.Phase.HUNTER_ACTIVE


## Reveal radius in pixels at `rank`.
static func radius_at(rank: int) -> float:
	return DEF.value_at(rank)


## The cast target clamped onto the map (a click outside the map reveals its edge).
static func clamp_target(world: Vector2) -> Vector2:
	var bounds := PlateauMap.world_bounds()
	return world.clamp(bounds.position, bounds.end)

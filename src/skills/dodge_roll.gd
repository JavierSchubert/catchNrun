class_name DodgeRoll
extends RefCounted
## Runner Dodge Roll (WP-27 research "dodge_roll", Lastenheft §5.2 Character): Space dashes
## `threshold` px in `duration` s, cooldown = value s at the research level. No
## invulnerability. Host-authoritative: the owner sends a direction, the host validates and
## moves the unit with move_and_slide (Walls and the map edge stop it). Pure rules here; the
## Unit holds the timers.

const RESEARCH := "dodge_roll"


static func def() -> ResearchDef:
	return ResearchCatalog.get_def(RESEARCH)


static func level_of(peer_id: int) -> int:
	return GameManager.research_level(peer_id, RESEARCH)


## Cooldown after a roll at research `lvl` (0 = cannot roll).
static func cooldown_for(lvl: int) -> float:
	return def().value(lvl) if lvl > 0 else 0.0


static func distance() -> float:
	return def().threshold


static func duration() -> float:
	return maxf(def().duration, 0.01)


static func speed() -> float:
	return distance() / duration()


## The roll direction: along the current movement while moving, else the requested one
## (the owner sends "toward the cursor"), else none.
static func direction(moving: Vector2, requested: Vector2) -> Vector2:
	if moving.length_squared() > 1.0:
		return moving.normalized()
	if requested.length_squared() > 0.0001:
		return requested.normalized()
	return Vector2.ZERO

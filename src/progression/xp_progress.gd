class_name XpProgress
extends RefCounted
## Shared XP curve + fill math for units and the selection-panel portrait ring.
##
## Level N→N+1 needs `base_xp * growth^(N-1)` XP (BASE_XP / GROWTH live in
## balance/progression/xp_curve.tres), or the explicit xp_per_level entry for N when present.
## Levels stop at CURVE.max_level. What a level gives (skill point, base-stat growth) is
## applied by Unit + HunterSkills (WP-32), not here.

static var CURVE: XpCurveConfig = load("res://balance/progression/xp_curve.tres")


static func max_level() -> int:
	return maxi(CURVE.max_level, 1)


static func xp_to_next(level: int) -> float:
	var safe_level := maxi(level, 1)
	if safe_level <= CURVE.xp_per_level.size():
		return CURVE.xp_per_level[safe_level - 1]
	return CURVE.base_xp * pow(CURVE.growth, float(safe_level - 1))


static func fill_ratio(level: int, xp: float) -> float:
	if level >= max_level():
		return 1.0
	var need := xp_to_next(level)
	if need <= 0.0:
		return 1.0
	return clampf(xp / need, 0.0, 1.0)


## XP the Hunter earns for `applied_damage` against a structure or a unit.
static func xp_for_damage(applied_damage: float, against_structure: bool) -> float:
	var rate := CURVE.xp_per_damage_structure if against_structure else CURVE.xp_per_damage_unit
	return maxf(applied_damage, 0.0) * maxf(rate, 0.0)


## Applies `amount` XP with overflow level-ups, stopping at max_level (XP is then 0).
## Returns `{ "level": int, "xp": float }`.
static func apply_gain(level: int, xp: float, amount: float) -> Dictionary:
	var cap := max_level()
	var next_level := clampi(level, 1, cap)
	var next_xp := maxf(xp, 0.0)
	var remaining := maxf(amount, 0.0)
	while remaining > 0.0 and next_level < cap:
		var need := xp_to_next(next_level)
		var space := need - next_xp
		if remaining < space:
			next_xp += remaining
			remaining = 0.0
			break
		remaining -= space
		next_level += 1
		next_xp = 0.0
	if next_level >= cap:
		next_xp = 0.0
	return {"level": next_level, "xp": next_xp}

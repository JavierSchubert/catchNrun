class_name CombatDamage
extends RefCounted
## Applies one attack from attacker to target using final stat values.
## Combat consumes stats; it does not recalculate them.
##
## Defense uses diminishing returns: damage = raw * K / (K + defense), K from
## balance/rules/combat.tres (docs/stats.README.md). Negative defense is clamped to 0.

const CONFIG_PATH := "res://balance/rules/combat.tres"
## Used when balance/rules/combat.tres is missing or carries a non-positive K.
const DEFAULT_DEFENSE_CONSTANT := 100.0

static var _defense_constant := -1.0


static func resolve_melee(attacker_stats: StatSheet, target_stats: StatSheet) -> Dictionary:
	return _resolve(attacker_stats, target_stats, StatBlock.Stat.MELEE_DAMAGE)


## Same rules as melee, but the attack reads RANGED_DAMAGE. Used by tower projectiles.
static func resolve_ranged(attacker_stats: StatSheet, target_stats: StatSheet) -> Dictionary:
	return _resolve(attacker_stats, target_stats, StatBlock.Stat.RANGED_DAMAGE)


## Melee against a structure (no StatSheet): crit applies, defense is 0.
## Lifesteal is not rolled here — the caller rolls it via roll_lifesteal() only once
## damage was actually applied to the structure.
static func resolve_melee_vs_structure(attacker_stats: StatSheet) -> Dictionary:
	var raw := attacker_stats.final_value(StatBlock.Stat.MELEE_DAMAGE)
	if raw <= 0.0:
		return {"damage": 0.0, "critical": false}
	var critical := _roll_critical(attacker_stats)
	if critical:
		raw *= attacker_stats.final_value(StatBlock.Stat.CRITICAL_DAMAGE_MULTIPLIER)
	return {"damage": apply_defense(raw, 0.0), "critical": critical}


## One lifesteal roll: the heal amount on success, 0 otherwise.
static func roll_lifesteal(attacker_stats: StatSheet) -> float:
	if randf() < attacker_stats.final_value(StatBlock.Stat.LIFESTEAL_CHANCE):
		return attacker_stats.final_value(StatBlock.Stat.LIFESTEAL_AMOUNT)
	return 0.0


## raw * K / (K + defense). Defense <= 0 leaves raw untouched (no amplification).
static func apply_defense(raw: float, defense: float) -> float:
	if raw <= 0.0:
		return 0.0
	if defense <= 0.0:
		return raw
	var k := defense_constant()
	return raw * k / (k + defense)


## Fraction of incoming damage removed by this much defense (0.5 = -50 %). For UI.
static func defense_reduction(defense: float) -> float:
	if defense <= 0.0:
		return 0.0
	var k := defense_constant()
	return defense / (k + defense)


## Drops the cached defense constant so the next read picks up a changed combat.tres.
## Called by the sandbox balance editor (SandboxBalanceTuner.apply_live); nothing else needs
## it, because outside the sandbox balance/rules/combat.tres never changes while the game runs.
static func invalidate_cache() -> void:
	_defense_constant = -1.0


static func defense_constant() -> float:
	if _defense_constant > 0.0:
		return _defense_constant
	var value := DEFAULT_DEFENSE_CONSTANT
	if ResourceLoader.exists(CONFIG_PATH):
		var config: Resource = load(CONFIG_PATH)
		if config != null and "defense_constant" in config:
			var configured := float(config.get("defense_constant"))
			if configured > 0.0:
				value = configured
	_defense_constant = value
	return value


static func _resolve(
	attacker_stats: StatSheet, target_stats: StatSheet, damage_stat: StatBlock.Stat
) -> Dictionary:
	var raw := attacker_stats.final_value(damage_stat)
	if raw <= 0.0:
		return {"damage": 0.0, "critical": false, "lifesteal": 0.0}

	var critical := _roll_critical(attacker_stats)
	if critical:
		raw *= attacker_stats.final_value(StatBlock.Stat.CRITICAL_DAMAGE_MULTIPLIER)

	var defense := target_stats.final_value(StatBlock.Stat.DEFENSE)
	var damage := apply_defense(raw, defense)

	var lifesteal := 0.0
	if damage > 0.0:
		lifesteal = roll_lifesteal(attacker_stats)

	return {"damage": damage, "critical": critical, "lifesteal": lifesteal}


static func _roll_critical(attacker_stats: StatSheet) -> bool:
	return randf() < attacker_stats.final_value(StatBlock.Stat.CRITICAL_CHANCE)

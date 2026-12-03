class_name HunterStatus
extends RefCounted
## Timed Tower status effects on a Hunter (WP-27, docs/progression_rework.README.md §5.2 + F-7,
## docs/research.README.md "Effects — Tower"):
##   Frost  slower movement AND attacks by `strength` (0.2 = -20 %)
##   Wound  less health regeneration AND lifesteal chance by `strength` (0.4 = -40 %); the cut
##          applies to the whole stat, so Frenzy's / Bloodthirst's flat lifesteal shrinks too
## The host applies / refreshes them on every Tower hit (Unit.apply_tower_status). The Unit
## replicates seconds left + strength (status_frost_left / _value, status_wound_left / _value),
## so every peer runs sync() with the same numbers: same stat modifiers (selection panel,
## movement) and the same tint (F-7: visible to every player).
## Stats only — no Unit reference here, so unit.gd can preload this file without a cycle.

enum Kind { FROST, WOUND }

## Sprite tint per effect (Unit multiplies them into sprite.self_modulate RGB; the alpha stays
## Phase's, the eliminated look stays on `modulate`). Both at once multiply = a purple mix.
const FROST_TINT := Color(0.6, 0.8, 1.0)
const WOUND_TINT := Color(1.0, 0.5, 0.5)
const MODIFIER_SOURCE := "tower_status"

var _frost_modifiers: Array[StatModifier] = []
var _wound_modifiers: Array[StatModifier] = []
var _applied_frost := 0.0
var _applied_wound := 0.0


## Strength `kind` should run with after a hit of `strength` for `duration` seconds while
## `left` seconds of a previous one (with `current` strength) remain: the stronger one wins,
## the timer refreshes to the full duration.
static func refreshed(left: float, current: float, strength: float, duration: float) -> Vector2:
	var keep := current if left > 0.0 else 0.0
	return Vector2(maxf(left, duration), maxf(keep, strength))


## Tint for the active effects (white = none).
static func tint(frost_active: bool, wound_active: bool) -> Color:
	var color := Color.WHITE
	if frost_active:
		color *= FROST_TINT
	if wound_active:
		color *= WOUND_TINT
	color.a = 1.0
	return color


## Every peer: the modifiers on `stats` follow the active strengths (0 = effect off). Only
## touches the sheet when a strength changed, so it is cheap to call every frame.
func sync(stats: StatSheet, frost_strength: float, wound_strength: float) -> void:
	if stats == null:
		return
	if not is_equal_approx(frost_strength, _applied_frost):
		_replace(stats, _frost_modifiers, frost_strength,
			[StatBlock.Stat.MOVEMENT_SPEED, StatBlock.Stat.ATTACK_SPEED])
		_applied_frost = frost_strength
	if not is_equal_approx(wound_strength, _applied_wound):
		_replace(stats, _wound_modifiers, wound_strength,
			[StatBlock.Stat.HEALTH_REGENERATION, StatBlock.Stat.LIFESTEAL_CHANCE])
		_applied_wound = wound_strength


func applied_frost() -> float:
	return _applied_frost


func applied_wound() -> float:
	return _applied_wound


## Removes the effect's modifiers and, for a strength > 0, adds one PERCENT -strength modifier
## per stat. PERCENT applies after FLAT, so the cut covers flat bonuses (Frenzy lifesteal) too.
func _replace(stats: StatSheet, modifiers: Array[StatModifier], strength: float, stat_list: Array) -> void:
	for modifier in modifiers:
		stats.remove_modifier(modifier)
	modifiers.clear()
	if strength <= 0.0:
		return
	for stat in stat_list:
		var modifier := StatModifier.new()
		modifier.kind = StatModifier.Kind.PERCENT
		modifier.stat = stat
		modifier.value = -strength
		modifier.source = MODIFIER_SOURCE
		modifiers.append(modifier)
		stats.add_modifier(modifier)

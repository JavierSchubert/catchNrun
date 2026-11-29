@tool
class_name BuildingDef
extends Resource
## Data-driven per-level stats for one structure type.
## One Building script covers wall / tower / crystal mine; behavior differences come from
## `kind` + these formulas, not per-type subclasses (docs/construction.README.md §7).
##
## Balance baseline (docs/economy.README.md §2.1):
##   build cost  wall 8 / tower 24 / mine 16 / heal tower 30, all x1.8 per level
##   max level   wall 20 / tower 20 / mine 11 / heal tower 20
## Growth values were retuned for the 20-level ceilings: build_time_growth 1.08 (1.2^19
## would be a 93 s build) with max_build_seconds as a hard cap, hp_growth 1.18 wall /
## 1.15 tower (1.4^19 would be a 1100x HP swing) and 1.25 for the 11-level mine.
##
## Inspector layout: "All buildings" groups apply to every kind; each "<Kind> only" group is
## shown only when `kind` is that kind (_validate_property). @tool is only for that editor
## view — hidden fields are still stored and loaded, and nothing here runs game logic.

## APPEND-ONLY: the int values are stored in .tres files and in vision snapshots.
enum Kind { WALL, TOWER, CRYSTAL_MINE, HEAL_TOWER }

## Stat path the owner picks on each tower upgrade (docs/economy.README.md §2.1).
## APPEND-ONLY: the int values are sent in upgrade RPCs and index Building.tower_picks.
enum TowerPath { RANGED_DAMAGE, ATTACK_SPEED, CRIT, ATTACK_RANGE }

## Stat path the owner picks on each Heal Tower upgrade (docs/construction.README.md §5.1).
## A separate enum (not appended to TowerPath) so TowerPath.size() stays the tower pick count
## and a heal pick can never be sent to a combat tower. APPEND-ONLY, indexes
## Building.heal_picks.
enum HealPath { AMOUNT, FREQUENCY }

## Changing it re-filters the Inspector to the groups this kind uses.
@export var kind: Kind = Kind.WALL:
	set(value):
		kind = value
		notify_property_list_changed()
@export var id := ""
@export var display_name := ""
@export var footprint := Vector2i(1, 1)
@export var max_level := 5

## Radius (pixels) of the circle a finished structure reveals for its owner's team
## (docs/vision.README.md). Same for every kind and level by default.
@export var vision_range := 320.0

## Per-level balance tables. Entry [0] is level 1, entry [1] level 2, ... and a table
## should hold exactly max_level entries (tests/balance/balance_data_test checks it).
## When a table has an entry for the asked level that value is used as-is; when the table
## is empty (or shorter than the level) the matching base_* / *_growth formula below is
## the fallback. Edit these in the Inspector to balance one level without touching others.
@export_group("All buildings: per-level tables")
## Crystals paid to build level 1 (entry [0]) and to upgrade into each later level.
@export var cost_per_level: PackedFloat64Array
## Max HP at each level.
@export var hp_per_level: PackedFloat64Array
## Seconds the build / upgrade into each level takes.
@export var build_seconds_per_level: PackedFloat64Array
@export_group("")

@export_group("All buildings: formula fallback")
## cost(level) = base_cost * cost_growth^(level - 1). Paid both to build level 1 and to
## upgrade into each later level (docs/economy.README.md §2.1, §5).
@export var base_cost := 50.0
@export var cost_growth := 1.5

## hp(level) = base_hp * hp_growth^(level - 1) (docs/construction.README.md §7).
@export var base_hp := 150.0
@export var hp_growth := 1.3

## build_seconds(level) = base_build_seconds * build_time_growth^(level - 1), capped at
## max_build_seconds so the late levels stay playable.
@export var base_build_seconds := 4.0
@export var build_time_growth := 1.15
@export var max_build_seconds := 20.0
@export_group("")

@export_group("Crystal Mine only")
## Crystal Mine only. Output doubles per level per docs/economy.README.md §2.1:
## 2 at level 1 up to the 2048 cap at level 11.
@export var mine_base_output := 2.0
@export var mine_interval := 2.0
@export var mine_max_output := 2048.0
@export_group("")

@export_group("Wall only: shield")
## Wall only. The recharging shield unlocks part-way up the wall's level track; below the
## unlock level the wall has no shield at all (docs/economy.README.md §2.1).
@export var shield_unlock_level := 15
@export var shield_base := 0.0
@export var shield_growth := 1.18
@export var shield_recharge_delay := 6.0 ## Seconds without damage before the shield refills.
@export var shield_recharge_per_second := 0.05 ## Fraction of max shield restored per second.
@export_group("")

@export_group("Tower only")
## Tower only. Every tower combat number lives in this StatBlock; Building seeds its
## StatSheet from it (ranged damage, attack speed, attack range, crit). There is no passive
## per-level damage curve any more — a tower level only raises hp_for_level() and grants one
## upgrade pick, so the picks below are the sole source of damage growth.
## NOTE: tower_base_stats.max_health is a readable mirror of base_hp. hp_for_level() remains
## the only authority for structure HP; the stat is never fed into HealthComponent.
@export var tower_base_stats: StatBlock

## Tower stat-path upgrades. Each level the owner picks one TowerPath and the pick adds the
## matching increment. Damage / attack speed / range are percentages of the base value and
## they SUM (three damage picks are +30%, not 1.1^3); crit chance and crit damage are flat
## additions because their base crit chance is 0 and a percentage of zero grants nothing.
@export var tower_damage_per_pick := 0.10
@export var tower_attack_speed_per_pick := 0.10
@export var tower_crit_chance_per_pick := 0.05
@export var tower_crit_damage_per_pick := 0.10
@export var tower_range_per_pick := 0.10
@export var tower_projectile_speed := 650.0 ## Pixels per second of the fired projectile.
@export_group("")

@export_group("Heal Tower only")
## Heal Tower only (WP-24). Pulse model: every heal_interval seconds the host heals each of
## the owner's finished, damaged Walls whose center is within heal_radius pixels by
## heal_amount, through Building.repair() (HP only, never the shield). A level-up only raises
## HP / cost / build time; the heal numbers change solely through HealPath picks:
##   amount(n)   = heal_amount * (1 + heal_amount_per_pick * n)       (n = AMOUNT picks)
##   interval(n) = heal_interval / (1 + heal_frequency_per_pick * n)  (n = FREQUENCY picks)
## Both picks are +20 % of the base and sum (never compound), like the tower picks.
@export var heal_radius := 0.0
@export var heal_amount := 0.0 ## HP per pulse to each Wall in range.
@export var heal_interval := 1.0 ## Seconds between pulses at zero FREQUENCY picks.
@export var heal_amount_per_pick := 0.20
@export var heal_frequency_per_pick := 0.20
## Walls healed per pulse: 1, plus one more from each level listed here (ascending), like the
## Wall shield unlock. The pulse picks the most damaged walls first (Building.heal_pulse_targets).
@export var heal_extra_target_levels: PackedInt32Array
@export_group("")


## Which kind a field belongs to, from its name prefix; -1 = every kind uses it.
## Used by the Inspector filter below and by tests/balance/balance_data_test.
static func property_kind(property_name: String) -> int:
	if property_name.begins_with("mine_") or property_name == "Crystal Mine only":
		return Kind.CRYSTAL_MINE
	if property_name.begins_with("shield_") or property_name == "Wall only: shield":
		return Kind.WALL
	if property_name.begins_with("tower_") or property_name == "Tower only":
		return Kind.TOWER
	if property_name.begins_with("heal_") or property_name == "Heal Tower only":
		return Kind.HEAL_TOWER
	return -1


## Editor only: hide (never drop) fields of other kinds. Only the EDITOR usage bit is
## cleared, so the value keeps PROPERTY_USAGE_STORAGE and still saves / loads.
func _validate_property(property: Dictionary) -> void:
	var owner_kind := property_kind(str(property.name))
	if owner_kind != -1 and owner_kind != kind:
		property["usage"] = int(property["usage"]) & ~PROPERTY_USAGE_EDITOR


func cost_for_level(level: int) -> float:
	var clamped := maxi(level, 1)
	if clamped <= cost_per_level.size():
		return cost_per_level[clamped - 1]
	return base_cost * pow(cost_growth, clamped - 1)


func hp_for_level(level: int) -> float:
	var clamped := maxi(level, 1)
	if clamped <= hp_per_level.size():
		return hp_per_level[clamped - 1]
	return base_hp * pow(hp_growth, clamped - 1)


func build_seconds_for_level(level: int) -> float:
	var clamped := maxi(level, 1)
	if clamped <= build_seconds_per_level.size():
		return build_seconds_per_level[clamped - 1]
	return minf(base_build_seconds * pow(build_time_growth, clamped - 1), max_build_seconds)


func mine_output_for_level(level: int) -> float:
	return minf(mine_base_output * pow(2.0, maxi(level, 1) - 1), mine_max_output)


## 0.0 until the wall reaches shield_unlock_level, then shield_base at the unlock level
## and shield_growth per level above it.
func shield_for_level(level: int) -> float:
	var clamped := maxi(level, 1)
	if clamped < shield_unlock_level:
		return 0.0
	return shield_base * pow(shield_growth, clamped - shield_unlock_level)


## Heal Tower: walls healed per pulse at `level` (1 + every unlock level reached).
func heal_target_count_for_level(level: int) -> int:
	var count := 1
	for unlock in heal_extra_target_levels:
		if level >= unlock:
			count += 1
	return count


## Heal Tower: the next level that adds a heal target above `level`, or -1 if none.
func next_heal_target_level(level: int) -> int:
	for unlock in heal_extra_target_levels:
		if unlock > level:
			return unlock
	return -1


## Heal Tower HP per pulse after `amount_picks` HealPath.AMOUNT picks.
func heal_amount_for_picks(amount_picks: int) -> float:
	return heal_amount * (1.0 + heal_amount_per_pick * maxi(amount_picks, 0))


## Heal Tower seconds between pulses after `frequency_picks` HealPath.FREQUENCY picks.
func heal_interval_for_picks(frequency_picks: int) -> float:
	return heal_interval / (1.0 + heal_frequency_per_pick * maxi(frequency_picks, 0))

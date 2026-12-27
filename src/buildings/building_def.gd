@tool
class_name BuildingDef
extends Resource
## Data-driven per-level stats for one structure type.
## One Building script covers wall / tower / crystal mine; behavior differences come from
## `kind` + these formulas, not per-type subclasses (docs/construction.README.md §7).
##
## Balance baseline (docs/economy.README.md §2, rework 2026-11-30): every level must cost more
## per unit of benefit than the one before ("each level is harder"), so the per-level tables in
## balance/buildings/*.tres grow faster in cost than in benefit:
##   Crystal Mine  output about x1.4 per level, cost about x1.9 -> payback 60 s ... ~15 min
##   Wall          HP x1.2, cost x1.6 / Tower damage x1.15, cost x1.6 / Heal Tower heal x1.15
##   Research Center 3 levels; each level opens one research tier (balance/research/*.tres)
##
## Inspector layout: "All buildings" groups apply to every kind; each "<Kind> only" group is
## shown only when `kind` is that kind (_validate_property). @tool is only for that editor
## view — hidden fields are still stored and loaded, and nothing here runs game logic.

## APPEND-ONLY: the int values are stored in .tres files and in vision snapshots.
enum Kind { WALL, TOWER, CRYSTAL_MINE, HEAL_TOWER, RESEARCH_CENTER, CRYSTAL_EXTRACTOR, COLLECTOR_HUB }

## Tower specialization, chosen once per Tower after its research is done (WP-27,
## docs/research.README.md). APPEND-ONLY: the int values are sent in the specialize RPC and
## replicated as Building.specialization (-1 = none yet).
enum TowerSpec { FOCUS, FROST, WOUND, WARDEN }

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
## The late Hunter hits 50x harder than the first one, so late levels hold far more HP than their
## price alone would buy. How many times more: toughness × toughness_growth^(level - 1).
## hp_per_level already contains it. A Hunter's Crystals and XP from hitting the structure are
## divided by it, repairs and Heal Tower pulses on it are multiplied by it, so a tougher Wall
## neither feeds the Hunter nor takes longer to mend (docs/economy.README.md §2.6).
@export var toughness := 1.0
@export var toughness_growth := 1.0
## Seconds the build / upgrade into each level takes.
@export var build_seconds_per_level: PackedFloat64Array
## Minerals (docs/economy.README.md §2.3) each level costs on top of the Crystals; 0 or a missing
## entry = Crystals only. Low levels must stay free of them: Minerals need research first.
@export var minerals_per_level: PackedFloat64Array
@export_group("")

## Other buildings the player must own before this one can be raised to a level.
@export var upgrade_requirements: Array[BuildingRequirement] = []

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
## Crystal Mine only. Crystals paid every mine_interval seconds at each level (entry [0] is
## level 1). Grows slower than cost_per_level, so every upgrade takes longer to pay back
## (docs/economy.README.md §2.1). Empty table = mine_base_output * mine_output_growth^(level-1).
@export var mine_output_per_level: PackedFloat64Array
@export var mine_base_output := 2.0
@export var mine_output_growth := 1.4
@export var mine_interval := 2.0
@export_group("")

@export_group("Crystal Extractor only")
## Crystal Extractor only (docs/economy.README.md §2.2). Its "levels" are tiers: each is bought and
## placed on its own, for that tier's cost_per_level, and never upgraded. Crystals per tick by tier.
@export var extractor_output_per_level: PackedFloat64Array
@export var extractor_interval := 2.0
## Extractors of any tier one player may own at the same time.
@export var extractor_limit := 4
## Share of its price that counts for the Hunter's bounty: the top tiers cost more than his shop.
@export_range(0.0, 1.0, 0.05) var extractor_bounty_weight := 0.5
@export_group("")

@export_group("Collector Hub only")
## Collector Hub only (docs/economy.README.md §2.4). It builds drones that fetch Minerals from the deposits.
## How many Hubs a player may own is the level of the "mineral_collectors" research.
@export var collector_load := 4.0 ## Minerals per trip.
@export var collector_dig_seconds := 6.0
@export var collector_speed := 150.0 ## Pixels per second.
@export var collector_drone_cost := 1000.0 ## Crystals.
@export var collector_drone_seconds := 12.0
@export var collector_drone_health := 120.0
@export var collector_drone_vision := 260.0 ## Pixels it reveals for its team.
## Drones per finished Hub its owner may have.
@export var collector_drone_limit := 3
## Crystals for the Hunter who destroys a drone; its load is lost.
@export var collector_bounty := 400.0
@export_group("")

@export_group("Wall only: shield")
## Wall only. A Wall has no shield until its owner researches "wall_shield"; the shield size is
## then a share of the wall's max HP (balance/research/wall_shield.tres). These two fields only
## shape how a researched shield recharges.
@export var shield_recharge_delay := 6.0 ## Seconds without damage before the shield refills.
@export var shield_recharge_per_second := 0.05 ## Fraction of max shield restored per second.
@export_group("")

@export_group("Tower only")
## Tower only. Every tower combat number lives in this StatBlock; Building seeds its
## StatSheet from it (ranged damage, attack speed, attack range, crit).
## NOTE: tower_base_stats.max_health is a readable mirror of base_hp. hp_for_level() remains
## the only authority for structure HP; the stat is never fed into HealthComponent.
@export var tower_base_stats: StatBlock
## Each Tower level multiplies the base ranged damage by this (level 1 = x1). The only other
## damage source is the researched specialization (docs/research.README.md).
@export var tower_damage_growth := 1.15
@export var tower_projectile_speed := 650.0 ## Pixels per second of the fired projectile.
@export_group("")

@export_group("Heal Tower only")
## Heal Tower only (WP-24, single target since WP-27). Every heal_interval seconds the host
## heals ONE own, finished, damaged structure within heal_radius (the focus first, else the
## nearest) through Building.repair() — HP only; the shield only with the "heal_shield"
## research. Each level multiplies the heal per pulse by heal_amount_growth.
@export var heal_radius := 0.0
@export var heal_amount := 0.0 ## HP per pulse at level 1.
@export var heal_interval := 1.0 ## Seconds between pulses.
@export var heal_amount_growth := 1.15
@export_group("")

@export_group("Research Center only")
## Research Center only (WP-27). Share of the Crystals paid for a running research that comes
## back when the center is destroyed or torn down mid-research. Finished research is never lost.
@export var research_cancel_refund := 0.5
@export_group("")


## Which kind a field belongs to, from its name prefix; -1 = every kind uses it.
## Used by the Inspector filter below and by tests/balance/balance_data_test.
static func property_kind(property_name: String) -> int:
	if property_name.begins_with("mine_") or property_name == "Crystal Mine only":
		return Kind.CRYSTAL_MINE
	if property_name.begins_with("extractor_") or property_name == "Crystal Extractor only":
		return Kind.CRYSTAL_EXTRACTOR
	if property_name.begins_with("collector_") or property_name == "Collector Hub only":
		return Kind.COLLECTOR_HUB
	if property_name.begins_with("shield_") or property_name == "Wall only: shield":
		return Kind.WALL
	if property_name.begins_with("tower_") or property_name == "Tower only":
		return Kind.TOWER
	if property_name.begins_with("heal_") or property_name == "Heal Tower only":
		return Kind.HEAL_TOWER
	if property_name.begins_with("research_") or property_name == "Research Center only":
		return Kind.RESEARCH_CENTER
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


func minerals_for_level(level: int) -> float:
	return minerals_per_level[level - 1] if level >= 1 and level <= minerals_per_level.size() else 0.0


## What must stand before an upgrade into `level`: for each building the strictest line.
func requirements_for_level(level: int) -> Array[BuildingRequirement]:
	var strictest := {}
	for line in upgrade_requirements:
		if line == null or level < line.from_level:
			continue
		var known := strictest.get(line.needs) as BuildingRequirement
		if known == null or line.needs_level > known.needs_level:
			strictest[line.needs] = line
	var result: Array[BuildingRequirement] = []
	result.assign(strictest.values())
	return result


func hp_for_level(level: int) -> float:
	var clamped := maxi(level, 1)
	if clamped <= hp_per_level.size():
		return hp_per_level[clamped - 1]
	return base_hp * pow(hp_growth, clamped - 1)


func toughness_for_level(level: int) -> float:
	return maxf(toughness * pow(toughness_growth, maxi(level, 1) - 1), 0.01)


func build_seconds_for_level(level: int) -> float:
	var clamped := maxi(level, 1)
	if clamped <= build_seconds_per_level.size():
		return build_seconds_per_level[clamped - 1]
	return minf(base_build_seconds * pow(build_time_growth, clamped - 1), max_build_seconds)


## Crystals one mine tick pays at `level` (mine_output_per_level, else the growth formula).
func mine_output_for_level(level: int) -> float:
	var clamped := maxi(level, 1)
	if clamped <= mine_output_per_level.size():
		return mine_output_per_level[clamped - 1]
	return mine_base_output * pow(mine_output_growth, clamped - 1)


## True when every level is a tier of its own: bought once, never upgraded.
func is_tiered() -> bool:
	return kind == Kind.CRYSTAL_EXTRACTOR


## Crystals a finished structure of `level` pays its owner per tick; 0 for kinds without income.
func income_for_level(level: int) -> float:
	match kind:
		Kind.CRYSTAL_MINE:
			return mine_output_for_level(level)
		Kind.CRYSTAL_EXTRACTOR:
			var tier := clampi(level, 1, maxi(extractor_output_per_level.size(), 1))
			return extractor_output_per_level[tier - 1] if tier <= extractor_output_per_level.size() else 0.0
	return 0.0


## Seconds between two income ticks; 0 for kinds without income.
func income_interval() -> float:
	match kind:
		Kind.CRYSTAL_MINE:
			return mine_interval
		Kind.CRYSTAL_EXTRACTOR:
			return extractor_interval
	return 0.0


## Seconds an Extractor of `tier` needs to earn back its price.
func extractor_payback_seconds(tier: int) -> float:
	var income := income_for_level(tier)
	return cost_for_level(tier) * extractor_interval / income if income > 0.0 else INF


## Seconds a mine upgrade into `level` needs to earn back its cost (0 for level 1). Rises with
## every level by design (tests/balance/balance_curve_report).
func mine_payback_seconds(level: int) -> float:
	if level <= 1 or mine_interval <= 0.0:
		return 0.0
	var gain := (mine_output_for_level(level) - mine_output_for_level(level - 1)) / mine_interval
	if gain <= 0.0:
		return INF
	return cost_for_level(level) / gain


## Tower ranged-damage multiplier from its level alone (level 1 = 1.0).
func tower_damage_multiplier(level: int) -> float:
	return pow(tower_damage_growth, maxi(level, 1) - 1)


## Heal Tower HP per pulse at `level`.
func heal_amount_for_level(level: int) -> float:
	return heal_amount * pow(heal_amount_growth, maxi(level, 1) - 1)

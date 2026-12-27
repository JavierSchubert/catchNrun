class_name ResearchDef
extends Resource
## One research in the Research Center (WP-27, docs/research.README.md). Balance lives in
## balance/research/<id>.tres; the behavior that reads it lives in Building (tower
## specializations, wall shield, heal tower) and Unit (status effects on the Hunter).
##
## Per-level tables: entry [0] is research level 1. A research at level 0 is not unlocked.

## Research panel tab (Lastenheft §5.2, U-4). APPEND-ONLY: stored as int in the .tres files.
enum Tab { TOWER, BASE, CHARACTER }

@export var id := ""
@export var display_name := ""
@export var tab: Tab = Tab.TOWER
## One short line for the tooltip (< 3 s to read, docs/guidelines/guidelines.md).
@export var description := ""
## Research Center level needed to start this research (1 … 3).
@export_range(1, 3) var tier := 1
## Research Center level each research level needs (entry [0] = level 1). Empty = `tier` for all.
@export var tier_per_level: PackedInt32Array
@export var max_level := 3
## Another research that must be at least level 1 first ("" = none).
@export var requires := ""
## Research levels of any kind the player must have finished first (0 = none).
@export var requires_total := 0
## Stat icon shown on the button (StatIcons).
@export var icon_stat: StatBlock.Stat = StatBlock.Stat.MELEE_DAMAGE

@export_group("Per level")
## Crystals paid to research each level (entry [0] = level 1).
@export var cost_per_level: PackedFloat64Array
## Seconds each level takes in the Research Center.
@export var seconds_per_level: PackedFloat64Array
## Main effect at each level; what it means is documented per research in its .tres.
@export var value_per_level: PackedFloat64Array
## Optional second effect at each level (empty = unused).
@export var secondary_per_level: PackedFloat64Array
@export_group("")

@export_group("Effect timing")
## Seconds a status effect lasts after a hit (Frost, Wound). 0 = not a status effect.
@export var duration := 0.0
## Seconds between two triggers (Emergency heal). 0 = no cooldown.
@export var cooldown := 0.0
## Health share below which the effect triggers (Emergency heal). 0 = unused.
@export var threshold := 0.0
@export_group("")


func cost_for_level(level: int) -> float:
	return _at(cost_per_level, level)


func seconds_for_level(level: int) -> float:
	return _at(seconds_per_level, level)


## Research Center level needed to research `level`.
func tier_for_level(level: int) -> int:
	return tier_per_level[clampi(level, 1, tier_per_level.size()) - 1] if not tier_per_level.is_empty() else tier


## Main effect at research `level`; 0.0 at level 0 (not researched).
func value(level: int) -> float:
	return _at(value_per_level, level)


## Second effect at research `level`; 0.0 at level 0 or when the table is empty.
func secondary(level: int) -> float:
	return _at(secondary_per_level, level)


## Entry for `level` (1-based), clamped to the last entry; 0.0 for level <= 0 or an empty table.
static func _at(table: PackedFloat64Array, level: int) -> float:
	if level <= 0 or table.is_empty():
		return 0.0
	return table[mini(level, table.size()) - 1]

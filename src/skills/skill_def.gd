class_name SkillDef
extends Resource
## Data for one role skill. Balance lives in the matching balance/skills/<id>.tres; the behavior that
## reads it lives next to the skill (RepairSkill for `repair`, SeekSkill for `seek`, HunterSkills
## + Unit for the Hunter's Q / W / E / R).
##
## Ranked skills (the Hunter's, docs/progression_rework.README.md §3.2) read the *_per_rank
## tables: entry [0] is rank 1. A skill at rank 0 is not learned. An empty table falls back to
## the plain field (cooldown / duration), so unranked skills keep working unchanged.

enum Target {
	OWN_STRUCTURE,
	SELF,
	POINT, ## A spot on the map picked with a click (Seek, WP-43).
}

@export var id := ""
@export var display_name := ""
@export var role: RoleConfig.Role = RoleConfig.Role.RUNNER
@export var target: Target = Target.OWN_STRUCTURE
## Gap in pixels between the caster's position and the edge of the target structure
## (its selection_hit_radius) at which the skill takes effect. Unused for SELF skills.
@export var cast_range := 48.0
## Effect applied per second while channelling (repair: HP restored per second).
@export var value_per_second := 20.0
## Seconds before the skill can be cast again after a successful cast. 0 = no cooldown.
@export var cooldown := 0.0
## Seconds the skill effect stays active after cast (seek: the revealed area). 0 = instant.
@export var duration := 0.0

@export_group("Ranks")
## Highest rank a skill point can raise it to.
@export var max_rank := 1
## Ultimate only: the Hunter level each rank unlocks at (entry [0] = rank 1). Empty = a basic
## skill, capped at ceil(level / 2) ranks (HunterSkills.rank_cap).
@export var unlock_levels: PackedInt32Array
## One short line for the tooltip (< 3 s to read, docs/guidelines/guidelines.md).
@export var description := ""
## Stat icon for the skill button / card (-1 = a drawn icon from SkillIcons).
@export var icon_stat := -1
@export var cooldown_per_rank: PackedFloat64Array
@export var duration_per_rank: PackedFloat64Array
## Main strength per rank; meaning documented per skill in its .tres (metadata/effect).
@export var value_per_rank: PackedFloat64Array
## Second strength per rank (empty = unused).
@export var secondary_per_rank: PackedFloat64Array
## Third strength per rank (empty = unused).
@export var extra_per_rank: PackedFloat64Array
@export_group("")


func cooldown_at(rank: int) -> float:
	return _ranked(cooldown_per_rank, rank, cooldown)


func duration_at(rank: int) -> float:
	return _ranked(duration_per_rank, rank, duration)


func value_at(rank: int) -> float:
	return _ranked(value_per_rank, rank, 0.0)


func secondary_at(rank: int) -> float:
	return _ranked(secondary_per_rank, rank, 0.0)


func extra_at(rank: int) -> float:
	return _ranked(extra_per_rank, rank, 0.0)


func is_ultimate() -> bool:
	return not unlock_levels.is_empty()


## Entry for `rank` (1-based, clamped to the last entry); `fallback` for an empty table.
## Rank 0 (not learned) reads rank 1 so the UI can preview what learning it gives.
static func _ranked(table: PackedFloat64Array, rank: int, fallback: float) -> float:
	if table.is_empty():
		return fallback
	return table[clampi(rank, 1, table.size()) - 1]

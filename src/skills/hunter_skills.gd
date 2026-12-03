class_name HunterSkills
extends RefCounted
## The Hunter's skill pool, his four skill slots Q / W / E / R and the skill-point rules
## (WP-32, docs/progression_rework.README.md §3). Pure rules: the host (Unit), the level-up
## popup, the loadout picker and the tests all ask here, so they always agree.
##
## Two kinds of index — keep them apart:
##   * skill id  = Index below, a position in the pool (DEFS).
##   * slot      = 0..3 = Q / W / E / R. Unit.skill_loadout maps slot -> skill id; ranks,
##                 cooldowns and effect timers (Unit.skill_ranks / skill_cooldowns /
##                 skill_active) are stored per slot.
## A loadout is three basic skills on Q / W / E (in pool order) and one ultimate on R, chosen
## during the Runner preparation (HunterLoadoutPanel). Every valid loadout has exactly
## 5 + 5 + 5 + 3 = 18 ranks = one skill point per level.

enum Index { SEEK, SPRINT, BREAKER, FRENZY, PLUNDER, PHASE }

const DEFS: Array[SkillDef] = [
	preload("res://balance/skills/seek.tres"),
	preload("res://balance/skills/sprint.tres"),
	preload("res://balance/skills/breaker.tres"),
	preload("res://balance/skills/frenzy.tres"),
	preload("res://balance/skills/plunder.tres"),
	preload("res://balance/skills/phase.tres"),
]
const SLOT_COUNT := 4
const BASIC_SLOTS := 3
const ULTIMATE_SLOT := 3
const BASIC_POOL: Array[int] = [Index.SEEK, Index.SPRINT, Index.BREAKER, Index.PLUNDER]
const ULTIMATE_POOL: Array[int] = [Index.FRENZY, Index.PHASE]
## Used when the Hunter picks nothing (and by bots).
const DEFAULT_LOADOUT := [Index.SEEK, Index.SPRINT, Index.BREAKER, Index.FRENZY]
## Cast keys, by slot.
const CAST_KEYS := [KEY_Q, KEY_W, KEY_E, KEY_R]
const CAST_LABELS := ["Q", "W", "E", "R"]
## Card / slot colour per slot: the former level-up rarity palette (blue, green, orange,
## violet), so the cards keep their look (docs/progression_rework.README.md U-2).
const COLORS := [
	Color(0.30980393, 0.56078434, 0.91764706, 1),
	Color(0.31764707, 0.78431374, 0.47058824, 1),
	Color(0.90588236, 0.6784314, 0.23921569, 1),
	Color(0.69411767, 0.41960785, 0.91764706, 1),
]

## Why a skill cannot take a point right now (Status.OK = it can).
enum Status { OK, INVALID, NO_POINTS, MAX_RANK, LEVEL_TOO_LOW }


## Size of the pool (all skill ids).
static func count() -> int:
	return DEFS.size()


static func def(skill_id: int) -> SkillDef:
	if skill_id < 0 or skill_id >= DEFS.size():
		return null
	return DEFS[skill_id]


static func default_loadout() -> PackedInt32Array:
	return PackedInt32Array(DEFAULT_LOADOUT)


## Three distinct basic skills in pool order on Q / W / E, one ultimate on R.
static func is_valid_loadout(loadout: Variant) -> bool:
	if not (loadout is PackedInt32Array or loadout is Array):
		return false
	var ids: Array = Array(loadout)
	if ids.size() != SLOT_COUNT:
		return false
	var last_basic := -1
	for slot in BASIC_SLOTS:
		var basic := int(ids[slot])
		if not BASIC_POOL.has(basic) or BASIC_POOL.find(basic) <= last_basic:
			return false
		last_basic = BASIC_POOL.find(basic)
	return ULTIMATE_POOL.has(int(ids[ULTIMATE_SLOT]))


## `value` as a loadout when valid, else the default (roster entries, old saves, bad RPCs).
static func sanitize_loadout(value: Variant) -> PackedInt32Array:
	if is_valid_loadout(value):
		return PackedInt32Array(Array(value))
	return default_loadout()


## Loadout from a picker selection: `basics` in any order (exactly three), one `ultimate`.
## Returns an empty array when the selection is not complete / not valid.
static func loadout_from_choice(basics: Array, ultimate: int) -> PackedInt32Array:
	var ordered: Array[int] = []
	for skill_id in BASIC_POOL:
		if basics.has(skill_id):
			ordered.append(skill_id)
	if ordered.size() != BASIC_SLOTS or basics.size() != BASIC_SLOTS:
		return PackedInt32Array()
	ordered.append(ultimate)
	var loadout := PackedInt32Array(ordered)
	return loadout if is_valid_loadout(loadout) else PackedInt32Array()


static func empty_ranks() -> PackedInt32Array:
	var ranks := PackedInt32Array()
	ranks.resize(SLOT_COUNT)
	return ranks


## Skill id in `slot` of `loadout` (-1 when out of range).
static func id_in_slot(loadout: PackedInt32Array, slot: int) -> int:
	if slot < 0 or slot >= loadout.size():
		return -1
	return loadout[slot]


## Skill points earned up to `level`: one per level, level 1 included.
static func points_for_level(level: int) -> int:
	return maxi(level, 0)


static func spent_points(ranks: PackedInt32Array) -> int:
	var total := 0
	for rank in ranks:
		total += maxi(rank, 0)
	return total


static func unspent_points(ranks: PackedInt32Array, level: int) -> int:
	return maxi(points_for_level(level) - spent_points(ranks), 0)


## Highest rank skill `skill_id` may have at `level`. Basic skills: ceil(level / 2) (rank 5 at
## Lv 9, the League of Legends rule). Ultimate: one rank per unlock level reached.
static func rank_cap(skill_id: int, level: int) -> int:
	var skill := def(skill_id)
	if skill == null:
		return 0
	if skill.is_ultimate():
		var unlocked := 0
		for unlock in skill.unlock_levels:
			if level >= unlock:
				unlocked += 1
		return mini(unlocked, skill.max_rank)
	@warning_ignore("integer_division")
	return mini((maxi(level, 0) + 1) / 2, skill.max_rank)


## Whether `slot` (of `loadout`, ranks per slot) may take a point at `level`.
static func rank_up_status(
	ranks: PackedInt32Array, level: int, slot: int, loadout: PackedInt32Array = default_loadout()
) -> Status:
	var skill_id := id_in_slot(loadout, slot)
	var skill := def(skill_id)
	if skill == null or slot >= ranks.size():
		return Status.INVALID
	var rank := ranks[slot]
	if rank >= skill.max_rank:
		return Status.MAX_RANK
	if rank >= rank_cap(skill_id, level):
		return Status.LEVEL_TOO_LOW
	if unspent_points(ranks, level) <= 0:
		return Status.NO_POINTS
	return Status.OK


static func can_rank_up(
	ranks: PackedInt32Array, level: int, slot: int, loadout: PackedInt32Array = default_loadout()
) -> bool:
	return rank_up_status(ranks, level, slot, loadout) == Status.OK


## Level at which `skill_id` may take its next rank (0 when it never can / already maxed).
static func next_rank_level(skill_id: int, current_rank: int) -> int:
	var skill := def(skill_id)
	if skill == null or current_rank >= skill.max_rank:
		return 0
	if skill.is_ultimate():
		return skill.unlock_levels[mini(current_rank, skill.unlock_levels.size() - 1)]
	return current_rank * 2 + 1


## Short reason for a disabled card ("" when the skill can take a point).
static func status_text(skill_id: int, rank: int, status: Status) -> String:
	match status:
		Status.MAX_RANK:
			return "Max rank"
		Status.LEVEL_TOO_LOW:
			return "From Lv %d" % next_rank_level(skill_id, rank)
		Status.NO_POINTS:
			return "No points"
		Status.INVALID:
			return "Unknown skill"
	return ""


## The improvement the next rank brings, as the card's big line ("Learn", "+50%", "x2.0", "8 s").
static func next_rank_headline(skill_id: int, rank: int) -> String:
	var skill := def(skill_id)
	if skill == null:
		return ""
	if rank <= 0:
		return "Learn"
	var next := rank + 1
	match skill_id:
		Index.SEEK, Index.PHASE:
			return "%s s" % _num(skill.duration_at(next))
		Index.SPRINT, Index.FRENZY:
			return "+%s%%" % _num(skill.value_at(next) * 100.0)
		Index.BREAKER, Index.PLUNDER:
			return "x%s" % _num(skill.value_at(next))
	return ""


## Full description of one rank for tooltips ("Rank 2: +45% speed for 2.25 s · 15 s cooldown").
static func rank_summary(skill_id: int, rank: int) -> String:
	var skill := def(skill_id)
	if skill == null:
		return ""
	var r := maxi(rank, 1)
	var cooldown := "%s s cooldown" % _num(skill.cooldown_at(r))
	match skill_id:
		Index.SEEK:
			return "Rank %d: reveals a %s px area you click for %s s · %s" % [
				r, _num(skill.value_at(r)), _num(skill.duration_at(r)), cooldown
			]
		Index.SPRINT:
			return "Rank %d: +%s%% speed for %s s · %s" % [
				r, _num(skill.value_at(r) * 100.0), _num(skill.duration_at(r)), cooldown
			]
		Index.BREAKER:
			return "Rank %d: next hit x%s, x%s vs structures · %s" % [
				r, _num(skill.value_at(r)), _num(skill.value_at(r) * skill.secondary_at(r)), cooldown
			]
		Index.FRENZY:
			return "Rank %d: +%s%% attack speed, +%s%% lifesteal for %s s · %s" % [
				r, _num(skill.value_at(r) * 100.0), _num(skill.secondary_at(r) * 100.0),
				_num(skill.duration_at(r)), cooldown
			]
		Index.PLUNDER:
			return "Rank %d: x%s Crystals from damage for %s s · %s" % [
				r, _num(skill.value_at(r)), _num(skill.duration_at(r)), cooldown
			]
		Index.PHASE:
			return "Rank %d: invulnerable for %s s, no attacks · %s" % [
				r, _num(skill.duration_at(r)), cooldown
			]
	return ""


static func _num(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return str(int(roundf(value)))
	return String.num(value, 2).rstrip("0").rstrip(".")

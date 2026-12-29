class_name HunterBotBrain
extends RefCounted
## Decision logic of the Hunter bot (LaunchOptions.bot_role == "hunter", WP-32): which skill
## to raise, which skill to cast, when to go shopping and what to buy. Unit._hunter_bot_tick
## feeds it a snapshot and carries the answers out through the public request paths
## (request_skill_rank_up / request_skill / request_shop_buy) — a bot is usually a client peer,
## so nothing here or there calls a _server_* function; the host validates every request.
##
## Everything is slot-based through the Hunter's loadout (Unit.skill_loadout), so any valid
## loadout works. Prices come from ShopCatalog, never from constants here.

## Seconds between two decisions (skill point, cast, shopping). Also covers the replication
## delay of a client bot: its ranks / cooldowns / Crystals arrive a moment after a request.
const DECISION_INTERVAL := 0.4
## Sprint only pays off on a long chase.
const SPRINT_MIN_DISTANCE := 450.0
## Phase (escape) below this share of max Health while taking damage.
const PHASE_HEALTH_RATIO := 0.3
## "Taking damage" = Health dropped within this many seconds.
const RECENT_DAMAGE_SECONDS := 1.5
## Below this share of max Health the bot goes to the Item Shop to heal, until it has the other
## share back (a Tower would win against a bot that never leaves).
const REST_BELOW := 0.35
const REST_UNTIL := 0.9
## A Runner this close counts as a fight (no shopping trip).
const FIGHT_DISTANCE := 400.0
## A shopping trip that has not reached the shop by then is given up.
const SHOP_TIMEOUT := 25.0
## Wait after a trip (given up or done) before the next one.
const SHOP_RETRY_DELAY := 45.0
## Seconds between two purchases at the shop (lets the Crystal balance replicate).
const BUY_INTERVAL := 0.5
## Basic skills in the order the bot raises them; the ultimate always first when it opens.
const BASIC_PRIORITY: Array[int] = [
	HunterSkills.Index.BREAKER,
	HunterSkills.Index.PLUNDER,
	HunterSkills.Index.SPRINT,
	HunterSkills.Index.SEEK,
]

var _time := 0.0
var _next_decision := 0.0
var _last_health := -1.0
var _last_damage_time := -INF
var _shopping := false
var _resting := false
var _shop_deadline := 0.0
var _shop_retry_at := 0.0
var _next_buy := 0.0


func tick(delta: float) -> void:
	_time += maxf(delta, 0.0)


func now() -> float:
	return _time


## True once every DECISION_INTERVAL seconds (consumes the slot).
func ready_to_decide() -> bool:
	if _time < _next_decision:
		return false
	_next_decision = _time + DECISION_INTERVAL
	return true


## Call every frame with the unit's current Health; a drop marks "taking damage".
func note_health(current: float) -> void:
	if _last_health >= 0.0 and current < _last_health - 0.01:
		_last_damage_time = _time
	_last_health = current


func needs_rest(health_ratio: float) -> bool:
	if health_ratio < REST_BELOW:
		_resting = true
	elif health_ratio >= REST_UNTIL:
		_resting = false
	return _resting


func recently_damaged() -> bool:
	return _time - _last_damage_time <= RECENT_DAMAGE_SECONDS


## --- Skill points ---------------------------------------------------------------------

## Slot to put the next point into, -1 when none can take one. The ultimate first when it
## opens, then the basics in BASIC_PRIORITY order (a skill not in the loadout is skipped),
## then any slot that still can.
static func rank_up_slot(ranks: PackedInt32Array, level: int, loadout: PackedInt32Array) -> int:
	if HunterSkills.unspent_points(ranks, level) <= 0:
		return -1
	if HunterSkills.can_rank_up(ranks, level, HunterSkills.ULTIMATE_SLOT, loadout):
		return HunterSkills.ULTIMATE_SLOT
	for skill_id in BASIC_PRIORITY:
		var slot := loadout.find(skill_id)
		if slot >= 0 and HunterSkills.can_rank_up(ranks, level, slot, loadout):
			return slot
	for slot in HunterSkills.SLOT_COUNT:
		if HunterSkills.can_rank_up(ranks, level, slot, loadout):
			return slot
	return -1


## --- Casting --------------------------------------------------------------------------

## Snapshot of the bot's fight, filled by Unit._bot_situation():
##   has_target, target_is_runner, target_is_structure (bool), distance (float),
##   in_range (bool), health_ratio (0..1), recently_damaged (bool).
static func situation(
	has_target := false,
	target_is_runner := false,
	target_is_structure := false,
	distance := INF,
	in_range := false,
	health_ratio := 1.0,
	damaged := false
) -> Dictionary:
	return {
		"has_target": has_target,
		"target_is_runner": target_is_runner,
		"target_is_structure": target_is_structure,
		"distance": distance,
		"in_range": in_range,
		"health_ratio": health_ratio,
		"recently_damaged": damaged,
	}


## Slot to cast now, -1 for none. `castable[slot]` = Unit.can_cast_skill(slot).
## Order: Phase to escape, Seek when no Runner is known, the fight skills on a target in
## range (Breaker, Frenzy, Plunder on a structure), Sprint on a long chase.
static func cast_slot(loadout: PackedInt32Array, castable: Array, s: Dictionary) -> int:
	var I := HunterSkills.Index
	if bool(s.get("recently_damaged", false)) \
			and float(s.get("health_ratio", 1.0)) < PHASE_HEALTH_RATIO:
		var phase := _ready_slot(loadout, castable, I.PHASE)
		if phase >= 0:
			return phase
	if not bool(s.get("target_is_runner", false)):
		var seek := _ready_slot(loadout, castable, I.SEEK)
		if seek >= 0:
			return seek
	if bool(s.get("has_target", false)) and bool(s.get("in_range", false)):
		for skill_id in [I.BREAKER, I.FRENZY]:
			var slot := _ready_slot(loadout, castable, skill_id)
			if slot >= 0:
				return slot
		if bool(s.get("target_is_structure", false)):
			var plunder := _ready_slot(loadout, castable, I.PLUNDER)
			if plunder >= 0:
				return plunder
	if bool(s.get("has_target", false)) and not bool(s.get("in_range", false)) \
			and float(s.get("distance", 0.0)) >= SPRINT_MIN_DISTANCE:
		var sprint := _ready_slot(loadout, castable, I.SPRINT)
		if sprint >= 0:
			return sprint
	return -1


static func _ready_slot(loadout: PackedInt32Array, castable: Array, skill_id: int) -> int:
	var slot := loadout.find(skill_id)
	if slot < 0 or slot >= castable.size() or not bool(castable[slot]):
		return -1
	return slot


static func in_fight(s: Dictionary) -> bool:
	if bool(s.get("recently_damaged", false)):
		return true
	return bool(s.get("target_is_runner", false)) and float(s.get("distance", INF)) <= FIGHT_DISTANCE


## --- Shop -----------------------------------------------------------------------------

## Cheapest next item level the bot can afford ("" for none). Ties keep catalog order; with every
## inventory slot taken it only levels what it owns.
static func next_purchase(items: Array[Dictionary], inventory: PackedStringArray, crystals: float) -> String:
	var best := ""
	var best_cost := INF
	for entry in items:
		var item_id := str(entry.get("id", ""))
		if item_id.is_empty():
			continue
		var level := ShopCatalog.level_of(inventory, item_id)
		if ShopCatalog.is_max_level(entry, level) or not ShopCatalog.has_room(inventory, item_id):
			continue
		var cost := ShopCatalog.cost_for(entry, level)
		if cost <= crystals and cost < best_cost:
			best = item_id
			best_cost = cost
	return best


func is_shopping() -> bool:
	return _shopping


## Starts a trip when something is affordable, the bot is not fighting and the last trip is
## long enough ago. Returns true when a trip starts.
func consider_shopping(
	items: Array[Dictionary], inventory: PackedStringArray, crystals: float, fighting: bool, shop_exists: bool
) -> bool:
	if _shopping or fighting or not shop_exists or _time < _shop_retry_at:
		return false
	if next_purchase(items, inventory, crystals).is_empty():
		return false
	_shopping = true
	_shop_deadline = _time + SHOP_TIMEOUT
	_next_buy = 0.0
	return true


func shop_timed_out() -> bool:
	return _shopping and _time >= _shop_deadline


## True when a purchase may be sent now (paced by BUY_INTERVAL).
func ready_to_buy() -> bool:
	if _time < _next_buy:
		return false
	_next_buy = _time + BUY_INTERVAL
	return true


func finish_shopping() -> void:
	_shopping = false
	_shop_retry_at = _time + SHOP_RETRY_DELAY

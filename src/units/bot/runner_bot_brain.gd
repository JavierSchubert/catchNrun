class_name RunnerBotBrain
extends RefCounted
## What a Runner bot buys next and where it runs (pure rules; RunnerBot looks around and acts).
##
## It works through stages: stage 1 is a Mine, a closed ramp and a Tower, every further stage asks
## for a higher Mine, stronger Walls and more / better Towers. The first wish that is not met is
## the next purchase. Prices stay with ConstructionManager; nothing here knows a number of Crystals.

const LAST_STAGE := 12
const MOST_TOWERS := 5
## Stage from which the bot wants a Heal Tower and a Research Center (Walls and Towers need it for
## their higher levels).
const SUPPORT_STAGE := 3


## Structures the bot should own at `stage`, most urgent first: {key, count, level}.
static func wishes(stage: int, wall_slots: int) -> Array[Dictionary]:
	var list: Array[Dictionary] = [
		{"key": "crystal_mine", "count": 1, "level": stage},
		{"key": "wall", "count": wall_slots, "level": stage},
		{"key": "tower", "count": mini(stage, MOST_TOWERS), "level": stage},
	]
	if stage >= SUPPORT_STAGE:
		list.append({"key": "research_center", "count": 1, "level": 1 + (stage - SUPPORT_STAGE) / 3})
		list.append({"key": "heal_tower", "count": 1, "level": stage - SUPPORT_STAGE + 1})
	return list


## Next purchase, {} for none: {"action": "build", "key"} or {"action": "upgrade", "key", "name"}.
##   owned:   building key -> Array of {name, level, busy}
##   blocked: Callable(key, level) -> bool: that level cannot be had at the moment (requirements,
##            Minerals, no room), so the bot goes on with the next wish instead of waiting.
static func next_purchase(owned: Dictionary, wall_slots: int, blocked: Callable) -> Dictionary:
	for stage in range(1, LAST_STAGE + 1):
		for wish in wishes(stage, wall_slots):
			var key: String = wish.key
			var have: Array = owned.get(key, [])
			if have.size() < int(wish.count):
				if not blocked.call(key, 1):
					return {"action": "build", "key": key}
				continue
			var lowest := {}
			for building: Dictionary in have:
				if not building.busy and int(building.level) < int(wish.level) \
						and (lowest.is_empty() or int(building.level) < int(lowest.level)):
					lowest = building
			if not lowest.is_empty() and not blocked.call(key, int(lowest.level) + 1):
				return {"action": "upgrade", "key": key, "name": lowest.name, "level": int(lowest.level) + 1}
	return {}


## The place to run to: far from the Hunter, not too far from the bot and not past the Hunter.
static func escape_place(from: Vector2, hunter: Vector2, places: Array[Vector2]) -> Vector2:
	var best := from + (from - hunter).normalized() * 400.0
	var best_score := -INF
	for place in places:
		var way := place - from
		var towards_hunter := way.normalized().dot((hunter - from).normalized())
		var score := place.distance_to(hunter) - 0.5 * way.length() - maxf(towards_hunter, 0.0) * 1500.0
		if score > best_score:
			best_score = score
			best = place
	return best

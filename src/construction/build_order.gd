class_name BuildOrder
extends RefCounted
## Walk-to-build (docs/construction.README.md §2). A placement click does not build on the
## spot: the host queues a build order on the Runner, the Runner walks to the site, and the
## structure is placed (and paid for) only once the Runner stands next to it. Unit drives the
## order on the host (Unit.server_build_tick); the geometry rules live here so the click,
## the host tick and the tests agree. Shift/Ctrl-click queues orders one after another.

## Gap (pixels) between the Runner's body and the footprint at which it builds: it must be
## touching distance, never inside the footprint (it would wall itself in).
const REACH := 40.0
## Extra stand-off beyond the body radius when choosing where to walk to. PathFollow stops
## within 12 px (+ a frame of overshoot), so 20 keeps the stop point in [~4, 32] px: always
## outside the footprint and inside REACH.
const STAND_OFF := 20.0
## Seconds the Runner waits at the site for another unit to clear the footprint before the
## order is dropped.
const BLOCKED_WAIT := 3.0
## Seconds between re-aims while walking (a straight order blocked by a structure never ends).
const REPATH_SECONDS := 0.5


## One build entry of Unit._command_queue. `key` is a ConstructionManager building key
## ("wall", "tower", ...); "type" tells it apart from {"type": "move"} waypoints.
static func make(building_key: String, anchor_cell: Vector2i) -> Dictionary:
	return {"type": "build", "key": building_key, "anchor": anchor_cell, "blocked_for": 0.0}


## Gap between a body of `body_radius` at `point` and the footprint rect (negative = overlap).
static func gap_to_rect(point: Vector2, body_radius: float, rect: Rect2) -> float:
	var closest := Vector2(
		clampf(point.x, rect.position.x, rect.end.x),
		clampf(point.y, rect.position.y, rect.end.y)
	)
	if rect.has_point(point):
		## Inside: negative distance to the nearest edge, minus the body.
		var to_edge := minf(
			minf(point.x - rect.position.x, rect.end.x - point.x),
			minf(point.y - rect.position.y, rect.end.y - point.y)
		)
		return -to_edge - body_radius
	return point.distance_to(closest) - body_radius


## True when the builder stands next to the footprint: not overlapping it, within REACH.
static func in_reach(point: Vector2, body_radius: float, rect: Rect2) -> bool:
	var gap := gap_to_rect(point, body_radius, rect)
	return gap >= 0.0 and gap <= REACH


## Where to walk: the nearest point just outside the footprint on the builder's side.
## From inside the footprint it steps out across the nearest edge.
static func approach_point(point: Vector2, body_radius: float, rect: Rect2) -> Vector2:
	var stand := body_radius + STAND_OFF
	if not rect.has_point(point):
		## Rounded ring: STAND_OFF from the nearest edge or corner (a square ring's corner
		## would sit ~1.4x further out and could leave a diagonal approach out of REACH).
		var closest := Vector2(
			clampf(point.x, rect.position.x, rect.end.x),
			clampf(point.y, rect.position.y, rect.end.y)
		)
		return closest + (point - closest).normalized() * stand
	var ring := rect.grow(stand)
	var left := point.x - ring.position.x
	var right := ring.end.x - point.x
	var top := point.y - ring.position.y
	var bottom := ring.end.y - point.y
	var nearest := minf(minf(left, right), minf(top, bottom))
	if nearest == left:
		return Vector2(ring.position.x, point.y)
	if nearest == right:
		return Vector2(ring.end.x, point.y)
	if nearest == top:
		return Vector2(point.x, ring.position.y)
	return Vector2(point.x, ring.end.y)

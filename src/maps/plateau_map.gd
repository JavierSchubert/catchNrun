@tool
class_name PlateauMap
extends RefCounted
## World bounds and spawn fallbacks of the match arena.
##
## The single source of truth for the map size: the camera, minimap, build grid, vision, fog and
## the unit clamp all read world_bounds(), the bounds of the map picked in MapCatalog. A map is
## authored at 0..size in its own scene and placed so that its middle is world (0, 0).
## Spawn points, the shop spot and the terrain come from the map scene itself (ArenaMap);
## the ring helpers below are only the fallback when no map is loaded (tests, old scenes).

## Fallback ring used when placing players near map center (see Match.spawn_ring_radius).
const SPAWN_RING_RADIUS := 220.0


static func world_bounds() -> Rect2:
	var size: Vector2 = MapCatalog.entry().size
	return Rect2(size * -0.5, size)


## World position of a point authored in the map scene's own coordinates (0..size).
static func map_to_world(map_position: Vector2) -> Vector2:
	return world_bounds().position + map_position


static func spawn_center() -> Vector2:
	return world_bounds().get_center()


## Evenly spaced positions on a ring around `center` (no stacking).
static func spawn_ring_positions(count: int, radius: float = SPAWN_RING_RADIUS, center := Vector2.INF) -> Array[Vector2]:
	var origin := spawn_center() if center == Vector2.INF else center
	var result: Array[Vector2] = []
	var n := maxi(count, 1)
	if n == 1:
		result.append(origin)
		return result
	for slot in n:
		var angle := TAU * float(slot) / float(n) - PI * 0.5
		result.append(origin + Vector2.from_angle(angle) * radius)
	return result


static func runner_spawn_positions() -> Array[Vector2]:
	return spawn_ring_positions(4)


static func hunter_spawn_position() -> Vector2:
	return spawn_center() + Vector2(0.0, -SPAWN_RING_RADIUS)

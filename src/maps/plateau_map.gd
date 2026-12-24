class_name PlateauMap
extends RefCounted
## World bounds and spawn fallbacks of the match arena (WP-38: the Volcano map,
## assets/maps/volcano_map/volcano_map.tscn, docs/volcano_map.README.md).
##
## The single source of truth for the map size: Unit.MAP_BOUNDS, the camera, minimap, build
## grid, vision and fog all read WORLD_BOUNDS. The map is authored at 0..SIZE in its own
## scene and instanced at MAP_ORIGIN, so the world stays centred on (0, 0).
## Spawn points, the shop spot and the terrain come from the map scene itself (VolcanoMap);
## the ring helpers below are only the fallback when no map is loaded (tests, old scenes).

const TILE := 128.0
## Scaled 2026-12-02 (art x2.5 instead of x4): smaller map, bigger figures, 2–3 Walls per gate.
## Widened 2026-12-06 by 1.2 (parts keep their size, they only move apart): more room between them.
const SIZE := Vector2(4608.0, 3072.0)
## Top-left corner of the map in world space (the map node's position in match.tscn).
const MAP_ORIGIN := Vector2(-2304.0, -1536.0)
const WORLD_BOUNDS := Rect2(-2304.0, -1536.0, 4608.0, 3072.0)
## Fallback ring used when placing players near map center (see Match.spawn_ring_radius).
const SPAWN_RING_RADIUS := 220.0


static func world_bounds() -> Rect2:
	return WORLD_BOUNDS


## World position of a point authored in the map scene's own coordinates (0..SIZE).
static func map_to_world(map_position: Vector2) -> Vector2:
	return MAP_ORIGIN + map_position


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

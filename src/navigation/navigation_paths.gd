class_name NavigationPaths
extends RefCounted
## The way to a world position for a body: straight, or around what is in between
## (NavigationMap). Without a body or without a map it is the straight line.


static func to_point(from: Vector2, to: Vector2, body: Node2D = null, radius := 0.0) -> PackedVector2Array:
	if from.is_equal_approx(to):
		return PackedVector2Array()
	var map := NavigationMap.for_body(body) if radius > 0.0 else null
	return map.way(from, to, radius) if map != null else PackedVector2Array([to])

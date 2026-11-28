class_name NavigationPaths
extends RefCounted
## Builds a path to a world position.
##
## When a ConstructionManager has registered its build grid with NavGrid (WP-19), the path is an
## A* path around structures and the Item Shop, smoothed by line of sight. Without a registered
## grid (headless tests, sandboxes without a ConstructionManager) the path is the straight line
## to the clicked point, as before.


static func to_point(from: Vector2, to: Vector2) -> PackedVector2Array:
	if from.is_equal_approx(to):
		return PackedVector2Array()
	var nav := NavGrid.active()
	if nav == null:
		return PackedVector2Array([to])
	return nav.find_path(from, to)

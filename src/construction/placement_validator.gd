class_name PlacementValidator
extends RefCounted
## Validates a grid footprint against build bounds and blocker physics layers.


var grid: BuildGrid
var blocker_mask := PhysicsLayers.BUILD_BLOCKERS
## No-build circles (WP-39 sanctuary): returns Array[Rect2] as Rect2(centre, Vector2(r, r)).
## Unset = no zones.
var no_build_zones: Callable


func _init(p_grid: BuildGrid = null) -> void:
	grid = p_grid if p_grid != null else BuildGrid.new()


func can_place(anchor_cell: Vector2i, footprint: Vector2i, space: PhysicsDirectSpaceState2D, exclude: Array[RID] = []) -> bool:
	if grid == null:
		return false
	if not grid.contains_footprint(anchor_cell, footprint):
		return false
	if _overlaps_no_build_zone(grid.footprint_world_rect(anchor_cell, footprint)):
		return false
	if space == null:
		return true
	return not _overlaps_blockers(anchor_cell, footprint, space, exclude)


## A footprint is rejected when any part of it lies inside a no-build circle.
func _overlaps_no_build_zone(rect: Rect2) -> bool:
	if not no_build_zones.is_valid():
		return false
	for zone in no_build_zones.call():
		var centre: Vector2 = zone.position
		var closest := centre.clamp(rect.position, rect.end)
		if closest.distance_to(centre) < zone.size.x:
			return true
	return false


func _overlaps_blockers(
	anchor_cell: Vector2i,
	footprint: Vector2i,
	space: PhysicsDirectSpaceState2D,
	exclude: Array[RID]
) -> bool:
	var on_slot := grid.is_slot(anchor_cell)
	var size := Vector2(BuildGrid.positive_footprint(footprint)) * grid.cell_size
	# Slight inset avoids touching adjacent colliders that only share an edge.
	var inset := BuildGrid.SLOT_INSET if on_slot else 0.5
	var query_size := Vector2(maxf(size.x - inset * 2.0, 1.0), maxf(size.y - inset * 2.0, 1.0))
	var shape := RectangleShape2D.new()
	shape.size = query_size

	var params := PhysicsShapeQueryParameters2D.new()
	params.shape = shape
	params.transform = Transform2D(
		grid.footprint_angle(anchor_cell), grid.footprint_center(anchor_cell, footprint)
	)
	params.collision_mask = blocker_mask
	params.collide_with_areas = true
	params.collide_with_bodies = true
	params.exclude = exclude

	var hits := space.intersect_shape(params, 8)
	return not hits.is_empty()

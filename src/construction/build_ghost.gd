class_name BuildGhost
extends Node2D
## Visual footprint preview snapped to the build grid, plus the builder's build-range ring
## (RoleConfig.build_range) so the player can see where placement is allowed.

const RANGE_FILL := Color(0.45, 0.8, 1.0, 0.06)
const RANGE_BORDER := Color(0.55, 0.85, 1.0, 0.55)
const RANGE_BORDER_OUT := Color(1.0, 0.45, 0.4, 0.7) ## Ring tint while the ghost is out of range.

var grid: BuildGrid
var footprint := Vector2i(1, 1)
var anchor_cell := Vector2i.ZERO
var valid := true

## Build-range ring around the builder, in world space. Radius <= 0 hides it.
var range_center := Vector2.ZERO
var range_radius := 0.0
var in_range := true


func _ready() -> void:
	z_index = 10


func set_placement(p_grid: BuildGrid, p_anchor: Vector2i, p_footprint: Vector2i, p_valid: bool) -> void:
	grid = p_grid
	anchor_cell = p_anchor
	footprint = BuildGrid.positive_footprint(p_footprint)
	valid = p_valid
	if grid != null:
		global_position = grid.footprint_center(anchor_cell, footprint)
	queue_redraw()


## `radius` <= 0 (no limit) hides the ring.
func set_build_range(center: Vector2, radius: float, p_in_range: bool) -> void:
	range_center = center
	range_radius = radius
	in_range = p_in_range
	queue_redraw()


func _draw() -> void:
	if range_radius > 0.0:
		## Drawn first so the footprint stays on top. The ring is measured to a structure's
		## nearest edge, so a footprint may poke out of the circle and still be valid.
		var local_center := range_center - global_position
		draw_circle(local_center, range_radius, RANGE_FILL)
		draw_arc(
			local_center, range_radius, 0.0, TAU, 96,
			RANGE_BORDER if in_range else RANGE_BORDER_OUT, 2.0, true
		)
	if grid == null:
		return
	var rect := grid.footprint_world_rect(anchor_cell, footprint)
	var local_rect := Rect2(rect.position - global_position, rect.size)
	var fill := Color(0.25, 0.9, 0.4, 0.28) if valid else Color(0.95, 0.25, 0.25, 0.32)
	var border := Color(0.35, 1.0, 0.5, 0.95) if valid else Color(1.0, 0.35, 0.35, 0.95)
	draw_rect(local_rect, fill, true)
	draw_rect(local_rect, border, false, 2.0)

class_name BuildGhost
extends Node2D
## Visual footprint preview snapped to the build grid.

## The 3D view finds the preview here.
const GROUP := &"build_ghost"

var grid: BuildGrid
## What is being placed (the 3D view shows its model).
var def: BuildingDef
## Level it will have (the tier of a Crystal Extractor).
var level := 1
var footprint := Vector2i(1, 1)
var anchor_cell := Vector2i.ZERO
var valid := true
## Effect radius drawn around the ghost (Heal Tower heal_radius); 0 = none.
var effect_radius := 0.0


func _ready() -> void:
	z_index = 10
	add_to_group(GROUP)


func set_placement(p_grid: BuildGrid, p_anchor: Vector2i, p_footprint: Vector2i, p_valid: bool) -> void:
	grid = p_grid
	anchor_cell = p_anchor
	footprint = BuildGrid.positive_footprint(p_footprint)
	valid = p_valid
	if grid != null:
		global_position = grid.footprint_center(anchor_cell, footprint)
	queue_redraw()


func set_effect_radius(radius: float) -> void:
	if is_equal_approx(radius, effect_radius):
		return
	effect_radius = maxf(radius, 0.0)
	queue_redraw()


func _draw() -> void:
	if grid == null:
		return
	## The effect radius is measured from the footprint centre (= this node's origin).
	RangeRing.draw_ring(self, Vector2.ZERO, effect_radius)
	var corners := Transform2D(0.0, -global_position) * grid.footprint_corners(anchor_cell, footprint)
	var fill := Color(0.25, 0.9, 0.4, 0.28) if valid else Color(0.95, 0.25, 0.25, 0.32)
	draw_colored_polygon(corners, fill)
	corners.append(corners[0])
	draw_polyline(corners, border_color(), 2.0)


func border_color() -> Color:
	return Color(0.35, 1.0, 0.5, 0.95) if valid else Color(1.0, 0.35, 0.35, 0.95)

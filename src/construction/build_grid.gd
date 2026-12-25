class_name BuildGrid
extends RefCounted
## Axis-aligned build grid. Footprint cells map 1:1 to the building hitbox rectangle.
##
## Slots are single-cell places off the raster, turned to fit the terrain (the Wall line across
## the top of a ramp, docs/construction.README.md §2.1). A slot has a key that looks like a cell
## outside the map, so orders, RPCs and spawn data carry it as a plain anchor cell.

## Slot keys start here; no real cell is ever this far left.
const SLOT_KEY_X := -100000
## Slack at each side of a slot against its neighbours and the cliffs it is fitted between.
const SLOT_INSET := 3.0


var cell_size := 32.0
var origin := Vector2.ZERO
var bounds_cells := Rect2i(-40, -25, 80, 50)
## Slot key -> Transform2D (centre and turn).
var slots: Dictionary = {}


func _init(p_cell_size := 32.0, p_origin := Vector2.ZERO, p_bounds_cells := Rect2i(-40, -25, 80, 50)) -> void:
	cell_size = maxf(p_cell_size, 1.0)
	origin = p_origin
	bounds_cells = p_bounds_cells


func world_to_cell(world_pos: Vector2) -> Vector2i:
	var local := world_pos - origin
	return Vector2i(floori(local.x / cell_size), floori(local.y / cell_size))


func cell_to_world_top_left(cell: Vector2i) -> Vector2:
	return origin + Vector2(cell) * cell_size


func cell_to_world_center(cell: Vector2i) -> Vector2:
	return cell_to_world_top_left(cell) + Vector2(cell_size, cell_size) * 0.5


func add_slot(group: int, index: int, centre: Vector2, angle: float) -> Vector2i:
	var key := Vector2i(SLOT_KEY_X - group, index)
	slots[key] = Transform2D(angle, centre)
	return key


func is_slot(anchor_cell: Vector2i) -> bool:
	return slots.has(anchor_cell)


## How far a structure on `anchor_cell` is turned (0 on the raster).
func footprint_angle(anchor_cell: Vector2i) -> float:
	return (slots[anchor_cell] as Transform2D).get_rotation() if is_slot(anchor_cell) else 0.0


## The slot whose centre is nearest to `world_pos`, at most `reach` away; else `fallback`.
func nearest_slot(world_pos: Vector2, reach: float, fallback: Vector2i) -> Vector2i:
	var best := fallback
	var nearest := reach
	for key: Vector2i in slots:
		var distance := (slots[key] as Transform2D).origin.distance_to(world_pos)
		if distance <= nearest:
			nearest = distance
			best = key
	return best


## The four corners of the footprint in world space.
func footprint_corners(anchor_cell: Vector2i, footprint: Vector2i) -> PackedVector2Array:
	var half := Vector2(positive_footprint(footprint)) * cell_size * 0.5
	return Transform2D(footprint_angle(anchor_cell), footprint_center(anchor_cell, footprint)) * PackedVector2Array([
		-half, Vector2(half.x, -half.y), half, Vector2(-half.x, half.y),
	])


## World box around the footprint (larger than the footprint on a turned slot).
func footprint_world_rect(anchor_cell: Vector2i, footprint: Vector2i) -> Rect2:
	if is_slot(anchor_cell):
		var turn := footprint_angle(anchor_cell)
		var span := cell_size * (absf(cos(turn)) + absf(sin(turn)))
		var centre := (slots[anchor_cell] as Transform2D).origin
		return Rect2(centre - Vector2.ONE * span * 0.5, Vector2.ONE * span)
	var size_cells := positive_footprint(footprint)
	return Rect2(cell_to_world_top_left(anchor_cell), Vector2(size_cells) * cell_size)


func footprint_center(anchor_cell: Vector2i, footprint: Vector2i) -> Vector2:
	return footprint_world_rect(anchor_cell, footprint).get_center()


func snap_anchor_cell(world_pos: Vector2, footprint: Vector2i) -> Vector2i:
	## Snaps so the footprint is centered near the cursor, then locked to integer cells.
	var size_cells := positive_footprint(footprint)
	var half_world := Vector2(size_cells) * cell_size * 0.5
	return world_to_cell(world_pos - half_world)


func contains_footprint(anchor_cell: Vector2i, footprint: Vector2i) -> bool:
	var size_cells := positive_footprint(footprint)
	if is_slot(anchor_cell):
		return size_cells == Vector2i.ONE
	var covered := Rect2i(anchor_cell, size_cells)
	return bounds_cells.encloses(covered)


func cells_in_footprint(anchor_cell: Vector2i, footprint: Vector2i) -> Array[Vector2i]:
	var size_cells := positive_footprint(footprint)
	var cells: Array[Vector2i] = []
	for y in size_cells.y:
		for x in size_cells.x:
			cells.append(anchor_cell + Vector2i(x, y))
	return cells


static func positive_footprint(footprint: Vector2i) -> Vector2i:
	return Vector2i(maxi(footprint.x, 1), maxi(footprint.y, 1))

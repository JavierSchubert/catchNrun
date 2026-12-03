class_name BuildGridOverlay
extends Node2D
## Build raster while a structure is armed for placement (local presentation only): the build
## cells around the cursor, green where a 1×1 footprint could go, red where terrain, lava, a
## structure or a unit blocks it (ConstructionManager.cell_buildable = the placement rules).
## It fades out towards its edge so it never covers the screen, and shows the real footprints:
## the art of Towers / Mines is narrower than their cells, so a visible gap between two of them
## can still be solid.
##
## Owned by the BuildingPanel next to its BuildGhost; drawn just below the ghost.

## Cells from the focus to the edge of the raster (a 13×13 block around the cursor).
const RADIUS := 6
## Seconds between re-checks while the cursor stays on the same cell (units move).
const REFRESH_SECONDS := 0.25
## The map is red lava rock, so "blocked" must not rely on red alone: blocked cells are darkened
## and hatched, free cells get a clear green.
const FREE_COLOR := Color(0.35, 1.0, 0.5)
const BLOCKED_COLOR := Color(1.0, 0.25, 0.2)
const BLOCKED_SHADE := Color(0.0, 0.0, 0.0)
const FREE_ALPHA := 0.3
const BLOCKED_SHADE_ALPHA := 0.35
const LINE_ALPHA := 0.7

var grid: BuildGrid
var _focus := Vector2i.ZERO
var _cells: Dictionary = {} ## Vector2i -> bool (buildable)
var _since_refresh := 0.0
var _checker: Callable


func _ready() -> void:
	z_index = 9


## Centres the raster on `focus` (a build cell). `checker` (cell -> bool) decides green / red.
func show_around(p_grid: BuildGrid, focus: Vector2i, checker: Callable) -> void:
	grid = p_grid
	_checker = checker
	visible = true
	if focus != _focus or _cells.is_empty():
		_focus = focus
		_rebuild()


func _process(delta: float) -> void:
	if not visible or grid == null:
		return
	_since_refresh += delta
	if _since_refresh >= REFRESH_SECONDS:
		_rebuild()


func is_cell_free(cell: Vector2i) -> bool:
	return bool(_cells.get(cell, false))


func has_cell(cell: Vector2i) -> bool:
	return _cells.has(cell)


func _rebuild() -> void:
	_since_refresh = 0.0
	_cells.clear()
	if grid == null or not _checker.is_valid():
		queue_redraw()
		return
	for dy in range(-RADIUS, RADIUS + 1):
		for dx in range(-RADIUS, RADIUS + 1):
			var cell := _focus + Vector2i(dx, dy)
			if not grid.bounds_cells.has_point(cell):
				continue
			if Vector2(dx, dy).length() > RADIUS + 0.5:
				continue
			_cells[cell] = bool(_checker.call(cell))
	queue_redraw()


func _draw() -> void:
	if grid == null:
		return
	for cell in _cells:
		var fade := 1.0 - clampf(Vector2(cell - _focus).length() / (RADIUS + 0.5), 0.0, 1.0)
		var strength := 0.35 + 0.65 * fade
		var rect := Rect2(grid.cell_to_world_top_left(cell) - global_position, Vector2.ONE * grid.cell_size).grow(-1.5)
		if _cells[cell]:
			draw_rect(rect, Color(FREE_COLOR, FREE_ALPHA * strength), true)
			draw_rect(rect, Color(FREE_COLOR, LINE_ALPHA * fade), false, 1.5)
		else:
			draw_rect(rect, Color(BLOCKED_SHADE, BLOCKED_SHADE_ALPHA * strength), true)
			_hatch(rect, Color(BLOCKED_COLOR, 0.55 * strength))
			draw_rect(rect, Color(BLOCKED_COLOR, LINE_ALPHA * fade), false, 1.5)


## Diagonal lines across a blocked cell (readable on the red ground).
func _hatch(rect: Rect2, color: Color) -> void:
	var step := rect.size.x / 4.0
	for i in range(1, 8):
		var t := i * step
		var a := rect.position + Vector2(minf(t, rect.size.x), maxf(t - rect.size.x, 0.0))
		var b := rect.position + Vector2(maxf(t - rect.size.y, 0.0), minf(t, rect.size.y))
		draw_line(a, b, color, 1.5)

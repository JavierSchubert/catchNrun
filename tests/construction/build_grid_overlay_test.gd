extends Node
## Build raster + footprint plates (2026-12-02 feedback):
##   - while placing, the cells around the cursor are green where PlacementValidator would allow a
##     1×1 footprint and red where terrain or a structure blocks it, limited to the map grid
##   - a structure with art draws a base plate exactly the size of its solid footprint, so a
##     visible gap between narrow art is not mistaken for a walkway
##   godot --headless --path . res://tests/construction/build_grid_overlay_test.tscn

const WALL_SCENE := preload("res://src/buildings/wall.tscn")
const TOWER_SCENE := preload("res://src/buildings/tower.tscn")

var _failures: PackedStringArray = PackedStringArray()


func _ready() -> void:
	GameManager.prepare_game_test()
	var cell := ConstructionManager.CELL_SIZE
	var grid := BuildGrid.new(cell, Vector2.ZERO, Rect2i(0, 0, 20, 20))
	var validator := PlacementValidator.new(grid)

	## A terrain obstacle on cell (5, 5) and a Wall on cell (7, 5).
	var rock := StaticBody2D.new()
	rock.collision_layer = PhysicsLayers.OBSTACLE
	var rock_shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2.ONE * (cell - 4.0)
	rock_shape.shape = rect
	rock.add_child(rock_shape)
	add_child(rock)
	rock.global_position = grid.cell_to_world_center(Vector2i(5, 5))
	var wall := WALL_SCENE.instantiate() as Building
	wall.grid = grid
	wall.anchor_cell = Vector2i(7, 5)
	add_child(wall)
	await get_tree().physics_frame
	await get_tree().physics_frame

	var space := get_viewport().world_2d.direct_space_state
	var checker := func(c: Vector2i) -> bool: return validator.can_place(c, Vector2i.ONE, space)
	var overlay := BuildGridOverlay.new()
	add_child(overlay)
	overlay.show_around(grid, Vector2i(6, 5), checker)
	_check(overlay.visible, "the raster shows while placing")
	_check(overlay.has_cell(Vector2i(5, 5)) and not overlay.is_cell_free(Vector2i(5, 5)), "terrain cell is red")
	_check(overlay.has_cell(Vector2i(7, 5)) and not overlay.is_cell_free(Vector2i(7, 5)), "the Wall's cell is red")
	_check(overlay.is_cell_free(Vector2i(6, 5)), "the free cell between them is green")
	_check(overlay.is_cell_free(Vector2i(6, 8)), "free ground further away is green")
	_check(not overlay.has_cell(Vector2i(-1, 5)), "cells outside the map grid are not drawn")
	_check(not overlay.has_cell(Vector2i(6 + BuildGridOverlay.RADIUS + 1, 5)), "the raster ends at its radius")
	overlay.show_around(grid, Vector2i(15, 15), checker)
	_check(overlay.has_cell(Vector2i(15, 15)) and not overlay.has_cell(Vector2i(5, 5)), "the raster follows the cursor")

	## Base plates: the solid footprint is visible under the art.
	var tower := TOWER_SCENE.instantiate() as Building
	tower.grid = grid
	tower.anchor_cell = Vector2i(10, 10)
	add_child(tower)
	await get_tree().process_frame
	var plate := tower.get_node_or_null("Visual") as Polygon2D
	_check(plate != null and plate.visible, "a Tower draws its footprint plate")
	if plate != null:
		var bounds := Rect2(plate.polygon[0], Vector2.ZERO)
		for point in plate.polygon:
			bounds = bounds.expand(point)
		_check(bounds.size.is_equal_approx(Vector2(tower.def.footprint) * cell),
			"the plate is exactly the 2x2 footprint (%s)" % bounds.size)
		_check(is_equal_approx(plate.color.a, Building.FOOTPRINT_PLATE_COLOR.a), "the plate is the dark base colour")
		var shape := tower.collision_shape.shape as RectangleShape2D
		_check(shape != null and shape.size.is_equal_approx(bounds.size), "plate and collider have the same size")

	if _failures.is_empty():
		print("PASS: build grid overlay")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)

extends Node
## WP-38 (docs/volcano_map.README.md): the Volcano map's terrain on real Godot physics.
##   - every obstacle body is on the obstacle layer, the ground covers Unit.MAP_BOUNDS
##   - the map is built from parts: moving / scaling one moves its data, the generated cliffs
##     match where the plateaus stand (else: run tools/volcano_map_terrain.py), minimap preview
##   - the shop spot and every spawn are free lowland (also for the big Hunter body)
##   - every gate cell is placeable for a Wall (PlacementValidator)
##   - reachability (flood fill over circle-shaped bodies, Runner r 22 / Hunter r 40):
##       open map               → both reach every plateau over its ramp
##       every gate fully built → the Hunter reaches no plateau (cliffs, bands, rails hold too)
##       gates built but the door cell left free (gate_door) → Runners reach every plateau,
##                                the Hunter none (the base can be left, not entered)
##   godot --headless --path . res://tests/maps/volcano_map_test.tscn

const MAP_SCENE := preload("res://assets/maps/volcano_map/volcano_map.tscn")
const WALL_SCENE := preload("res://src/buildings/wall.tscn")
const RUNNER_CONFIG: RoleConfig = preload("res://balance/units/runner.tres")
const HUNTER_CONFIG: RoleConfig = preload("res://balance/units/hunter.tres")
## Flood-fill sample spacing. Smaller than any obstacle can be jumped: two free samples on both
## sides of the thinnest collider (a 16 px rim) are >= 2 r + 16 px apart.
const STEP := 8.0
const MASK := PhysicsLayers.OBSTACLE | PhysicsLayers.BUILDING

var _failures: PackedStringArray = PackedStringArray()
var _map: VolcanoMap
var _grid: BuildGrid
var _walls: Array[Node] = []


func _ready() -> void:
	GameManager.prepare_game_test()
	_map = MAP_SCENE.instantiate() as VolcanoMap
	_map.position = PlateauMap.MAP_ORIGIN
	add_child(_map)
	_grid = BuildGrid.new(
		ConstructionManager.CELL_SIZE, Unit.MAP_BOUNDS.position,
		Rect2i(0, 0, int(Unit.MAP_BOUNDS.size.x / ConstructionManager.CELL_SIZE),
			int(Unit.MAP_BOUNDS.size.y / ConstructionManager.CELL_SIZE))
	)
	await get_tree().physics_frame
	await get_tree().physics_frame

	_test_layers_and_bounds()
	_test_generated_terrain_matches_plateaus()
	_test_parts_move_and_scale()
	_test_edge_surrounds_map()
	_test_body_sizes()
	_test_free_spots()
	_test_vision_levels()
	_test_gate_cells_placeable()
	_test_reachability("open map", [], true, true)
	await _build_gates(false)
	_test_reachability("all gates built", [], null, false)
	await _clear_walls()
	await _build_gates(true)
	_test_reachability("gates with their door left free", [], true, false)
	await _clear_walls()

	if _failures.is_empty():
		print("PASS: volcano map")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _test_layers_and_bounds() -> void:
	var bodies := _map.obstacle_bodies()
	_check(bodies.size() >= 13, "the map has its cliff, lava, border and generated bodies (%d)" % bodies.size())
	for body in bodies:
		_eq(body.collision_layer, PhysicsLayers.OBSTACLE, "%s is on the obstacle layer" % body.name)
		_eq(body.collision_mask, 0, "%s collides with nothing itself" % body.name)
	var art := _map.get_node("Ground") as Sprite2D
	_check(art.texture != null, "the ground art is assigned")
	var art_rect := Rect2(art.global_position, art.texture.get_size() * art.scale)
	_check(art_rect.is_equal_approx(Unit.MAP_BOUNDS), "the ground covers exactly Unit.MAP_BOUNDS (%s)" % art_rect)
	for group in ["Lava", "Props", "Plateaus"]:
		for part in _map.get_node(group).get_children():
			var part_art := part.get_node_or_null("Art") as Sprite2D
			_check(part_art != null and part_art.texture != null, "%s/%s has its art" % [group, part.name])
	_eq(_map.get_node("Lava").get_child_count(), 4, "four lava pools")
	_check(Unit.MAP_BOUNDS == PlateauMap.WORLD_BOUNDS, "Unit.MAP_BOUNDS comes from PlateauMap")
	_eq(_map.ramp_count(), 4, "four ramps")


## The cliff rim is generated in map space by tools/volcano_map_terrain.py: after a plateau part
## is moved or scaled, it must be regenerated. Every plateau outline edge (except the ramp mouth)
## must sit on an obstacle, or the Hunter could walk onto a plateau.
func _test_generated_terrain_matches_plateaus() -> void:
	var space := get_viewport().world_2d.direct_space_state
	var plateaus := _map.plateau_polygons()
	var ramps := _map.ramp_polygons()
	for i in plateaus.size():
		var top := plateaus[i]
		var missing := 0
		for j in top.size():
			var a := top[j]
			var b := top[(j + 1) % top.size()]
			if _on_polygon(a, ramps[i]) and _on_polygon(b, ramps[i]):
				continue ## the ramp mouth is open
			var params := PhysicsPointQueryParameters2D.new()
			params.position = (a + b) * 0.5
			params.collision_mask = PhysicsLayers.OBSTACLE
			if space.intersect_point(params, 1).is_empty():
				missing += 1
		_check(missing == 0, ("Plateau%d: %d outline edge(s) without a cliff rim, run "
			+ "tools/volcano_map_terrain.py after moving or scaling a plateau") % [i + 1, missing])


func _on_polygon(point: Vector2, polygon: PackedVector2Array) -> bool:
	for vertex in polygon:
		if vertex.distance_to(point) < 1.0:
			return true
	return false


## Parts are placed, not baked: moving or scaling a part moves its plateau / ramp data and its
## obstacle body, and the minimap preview is drawn from the parts where they stand.
func _test_parts_move_and_scale() -> void:
	var map := MAP_SCENE.instantiate() as VolcanoMap
	map.position = PlateauMap.MAP_ORIGIN
	add_child(map)
	var part := map.plateau_parts()[0]
	var before := map.plateau_point(1)
	part.position += Vector2(128.0, 64.0)
	_check(map.plateau_point(1).is_equal_approx(before + Vector2(128.0, 64.0)), "moving Plateau1 moves its top")
	_eq(map.plateau_at(before + Vector2(128.0, 64.0)), 1, "plateau_at follows the moved part")
	var width := _width(map.plateau_polygons()[0])
	part.scale = Vector2(1.25, 1.25)
	_near(_width(map.plateau_polygons()[0]), width * 1.25, "scaling Plateau1 scales its top")
	var lava := map.get_node("Lava").get_child(0) as Node2D
	var lava_shape := lava.get_node("Body/Shape") as CollisionPolygon2D
	var lava_before := lava_shape.global_position
	lava.position += Vector2(200.0, 0.0)
	_check(lava_shape.global_position.is_equal_approx(lava_before + Vector2(200.0, 0.0)), "a lava pool's body moves with it")
	var preview := map.preview_image(256)
	_check(preview != null and preview.get_width() == 256 and preview.get_height() == 171,
		"the minimap preview is composed from the parts (%s)" % [preview.get_size() if preview != null else null])
	map.free()


## The surroundings: the abyss (Edge, MapEdge) reaches further than the camera can look past an
## edge and leaves the map free; the painted border (Border) lies on every map edge.
func _test_edge_surrounds_map() -> void:
	var edge := _map.get_node_or_null("Edge") as MapEdge
	_check(edge != null, "the map has its abyss (Edge, MapEdge)")
	if edge == null:
		return
	_check(edge.get_child_count() == 4 and edge.material is ShaderMaterial, "Edge builds its four strips with the abyss shader")
	## Furthest the camera can look past an edge: its padding plus a HUD panel over half the
	## screen (1920 px logical width), at the furthest zoom.
	var camera: Camera2D = load("res://game/camera/match_camera.gd").new()
	var reach: float = (float(camera.get("bound_padding")) + 1920.0 * 0.5) / float(camera.get("zoom_min"))
	camera.free()
	_check(edge.margin >= reach, "the abyss reaches past what the camera shows (%.0f >= %.0f)" % [edge.margin, reach])
	var size := PlateauMap.SIZE
	for point in [Vector2(-reach, -reach), Vector2(size.x * 0.5, size.y + reach), Vector2(size.x + 10.0, size.y * 0.5),
			Vector2(-10.0, size.y * 0.3), Vector2(size.x * 0.7, -10.0)]:
		_check(edge.covers(point), "the abyss covers %s (map coordinates)" % point)
	for point in [size * 0.5, Vector2(5.0, 5.0), Vector2(size.x - 5.0, size.y - 5.0)]:
		_check(not edge.covers(point), "the map at %s stays free of the abyss" % point)
	_check(edge.z_index < (_map.get_node("Ground") as CanvasItem).z_index, "the abyss lies under the map")
	## The painted border covers the middle of every map edge (map coordinates).
	var border := _map.get_node_or_null("Border") as Node2D
	_check(border != null, "the map has its painted border (Border)")
	if border == null:
		return
	for point in [Vector2(size.x * 0.5, 0.0), Vector2(size.x * 0.5, size.y), Vector2(0.0, size.y * 0.5), Vector2(size.x, size.y * 0.5),
			Vector2(size.x * 0.5, size.y + 150.0)]:
		var covered := false
		for sprite in border.get_children():
			var art := sprite as Sprite2D
			var local := art.get_global_transform().affine_inverse() * _map.to_global(point)
			if Rect2(Vector2.ZERO, art.texture.get_size()).has_point(local):
				covered = true
		_check(covered, "the painted border covers the map edge at %s" % point)


func _width(polygon: PackedVector2Array) -> float:
	var lo := INF
	var hi := -INF
	for point in polygon:
		lo = minf(lo, point.x)
		hi = maxf(hi, point.x)
	return hi - lo


## Vision levels (docs/vision.README.md §3.1) read ramp i as the way onto plateau i: every ramp
## shares its mouth with its own plateau, and a VisionSystem on this map sees no plateau from
## the lowland.
func _test_vision_levels() -> void:
	var plateaus := _map.plateau_polygons()
	var ramps := _map.ramp_polygons()
	_eq(plateaus.size(), 4, "four plateau polygons")
	_eq(ramps.size(), plateaus.size(), "one ramp per plateau")
	for i in mini(ramps.size(), plateaus.size()):
		var nearest := INF
		for a in ramps[i]:
			for b in plateaus[i]:
				nearest = minf(nearest, a.distance_to(b))
		_check(nearest < 1.0, "Ramp%d touches Plateau%d (%.1f px)" % [i + 1, i + 1, nearest])
	var vision := VisionSystem.new()
	add_child(vision)
	vision.set_physics_process(false)
	vision.update_vision()
	var top := _map.plateau_point(1)
	_eq(vision.level_mask_at(top), 1 << 1, "the top of Plateau1 is level 1")
	_eq(vision.level_mask_at(_map.shop_position()), VisionSystem.LOWLAND_LEVEL, "the shop stands in the lowland")
	vision.free()


func _test_body_sizes() -> void:
	## Rescale 2026-12-02: 64 px cells, Runner 22, Hunter 40.
	_near(ConstructionManager.CELL_SIZE, 64.0, "build cells are 64 px")
	_near(RUNNER_CONFIG.body_radius, 22.0, "Runner body radius 22")
	_near(HUNTER_CONFIG.body_radius, 40.0, "Hunter body radius 40")
	var cell := ConstructionManager.CELL_SIZE
	_check(RUNNER_CONFIG.body_radius * 2.0 < cell, "a Runner fits through a one-cell door")
	_check(HUNTER_CONFIG.body_radius * 2.0 > cell, "the Hunter does not fit through a one-cell door")


func _test_free_spots() -> void:
	var shop_half := Vector2(ItemShop.FOOTPRINT) * ConstructionManager.CELL_SIZE * 0.5
	_check(not _rect_blocked(Rect2(_map.shop_position() - shop_half, shop_half * 2.0)),
		"the 3x3 Item Shop on ShopSpot overlaps no obstacle")
	_check(_map.plateau_at(_map.shop_position()) == 0, "the shop stands in the lowland")
	var spots := _map.runner_spawn_positions(4)
	spots.append(_map.hunter_spawn_position())
	for spot in spots:
		_check(_free(spot, HUNTER_CONFIG.body_radius), "spawn %s is free even for the Hunter" % spot)
		_check(_map.plateau_at(spot) == 0, "spawn %s is in the lowland" % spot)


func _test_gate_cells_placeable() -> void:
	var validator := PlacementValidator.new(_grid)
	var space := get_viewport().world_2d.direct_space_state
	for ramp in range(1, _map.ramp_count() + 1):
		var cells := _map.gate_cells(ramp)
		## Rescale 2026-12-02 (user decision): a ramp is sealed with 2–3 Walls.
		_check(cells.size() >= 2 and cells.size() <= 3,
			"ramp %d has a gate of 2–3 Walls (%d, %s)" % [ramp, cells.size(), _map.gate_axis(ramp)])
		for cell in cells:
			_check(validator.can_place(cell, Vector2i.ONE, space), "ramp %d gate cell %s is placeable" % [ramp, cell])


func _build_gates(leave_door: bool) -> void:
	for ramp in range(1, _map.ramp_count() + 1):
		var cells := _map.gate_cells(ramp)
		var door := _map.gate_door(ramp) if leave_door else Vector2i(-1, -1)
		for index in cells.size():
			if cells[index] == door:
				continue
			var wall := WALL_SCENE.instantiate() as Building
			wall.grid = _grid
			wall.anchor_cell = cells[index]
			add_child(wall)
			_walls.append(wall)
	await get_tree().physics_frame
	await get_tree().physics_frame


func _place_wall(cell: Vector2i) -> void:
	var wall := WALL_SCENE.instantiate() as Building
	wall.grid = _grid
	wall.anchor_cell = cell
	add_child(wall)
	_walls.append(wall)


func _clear_walls() -> void:
	for wall in _walls:
		wall.free()
	_walls.clear()
	await get_tree().physics_frame
	await get_tree().physics_frame


## Flood fill from the lowland (shop spot) over free sample points for both body sizes, then
## checks which plateau tops were reached.
## `runner_expected` null = only logged (Runners may pass the end gaps of a closed gate).
func _test_reachability(label: String, _unused: Array, runner_expected: Variant, hunter_expected: bool) -> void:
	for entry in [["Runner", RUNNER_CONFIG.body_radius, runner_expected], ["Hunter", HUNTER_CONFIG.body_radius, hunter_expected]]:
		var who: String = entry[0]
		var radius: float = entry[1]
		var expected: Variant = entry[2]
		var reached := _flood(_map.shop_position(), radius)
		print("[map] %s, %s: %d free samples reached" % [label, who, reached.size()])
		## The lowland alone is far bigger than this; a tiny fill would mean a broken start.
		_check(reached.size() > 30000, "%s: the %s flood covers the lowland (%d)" % [label, who, reached.size()])
		for plateau in range(1, _map.ramp_count() + 1):
			var target := _map.plateau_point(plateau)
			_check(_map.plateau_at(target) == plateau, "plateau %d test point lies on it" % plateau)
			var got := reached.has(_key(target))
			if expected == null:
				print("[map] %s: %s %s plateau %d" % [label, who, "reaches" if got else "does not reach", plateau])
				continue
			_check(got == bool(expected), "%s: %s %s plateau %d" % [
				label, who, "reaches" if expected else "does not reach", plateau
			])


func _flood(start: Vector2, radius: float) -> Dictionary:
	var bounds := Unit.MAP_BOUNDS
	var seen := {}
	var queue: Array[Vector2i] = []
	var first := _key(start)
	if not _free(_point(first), radius):
		_failures.append("flood start %s is blocked" % start)
		return seen
	seen[first] = true
	queue.append(first)
	var head := 0
	var cols := int(bounds.size.x / STEP)
	var rows := int(bounds.size.y / STEP)
	while head < queue.size():
		var at := queue[head]
		head += 1
		for offset in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var next: Vector2i = at + offset
			if next.x < 0 or next.y < 0 or next.x >= cols or next.y >= rows or seen.has(next):
				continue
			if not _free(_point(next), radius):
				continue
			seen[next] = true
			queue.append(next)
	return seen


func _key(world: Vector2) -> Vector2i:
	var local := (world - Unit.MAP_BOUNDS.position) / STEP
	return Vector2i(roundi(local.x), roundi(local.y))


func _point(key: Vector2i) -> Vector2:
	return Unit.MAP_BOUNDS.position + Vector2(key) * STEP


func _free(world: Vector2, radius: float) -> bool:
	var shape := CircleShape2D.new()
	shape.radius = radius
	var params := PhysicsShapeQueryParameters2D.new()
	params.shape = shape
	params.transform = Transform2D(0.0, world)
	params.collision_mask = MASK
	return get_viewport().world_2d.direct_space_state.intersect_shape(params, 1).is_empty()


func _rect_blocked(rect: Rect2) -> bool:
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	var params := PhysicsShapeQueryParameters2D.new()
	params.shape = shape
	params.transform = Transform2D(0.0, rect.get_center())
	params.collision_mask = PhysicsLayers.OBSTACLE
	return not get_viewport().world_2d.direct_space_state.intersect_shape(params, 1).is_empty()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _eq(actual: Variant, expected: Variant, message: String) -> void:
	if actual != expected:
		_failures.append("%s (got %s, expected %s)" % [message, actual, expected])


func _near(actual: float, expected: float, message: String) -> void:
	if absf(actual - expected) > 0.01:
		_failures.append("%s (got %s, expected %s)" % [message, actual, expected])

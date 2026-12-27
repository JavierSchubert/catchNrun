extends Node
## Every match map (MapCatalog, docs/maps.README.md) on real Godot physics:
##   - every obstacle body is on the obstacle layer
##   - the map is built from parts: moving / scaling one moves its data, the generated cliffs
##     match where the plateaus stand (else: run tools/map_terrain.py)
##   - the shop spot and every spawn are free lowland (also for the big Hunter body)
##   - every gate cell is placeable for a Wall (PlacementValidator)
##   - reachability (flood fill over circle-shaped bodies, Runner r 22 / Hunter r 40):
##       open map               → both reach every plateau over its ramp
##       every gate fully built → the Hunter reaches no plateau (cliffs, bands, rails hold too)
##       gates built but the door cell left free (gate_door) → Runners reach every plateau,
##                                the Hunter none (the base can be left, not entered)
##       only the Wall line across the ramp tops  → nobody passes; its middle left free → Runners only
##   - NavigationMap finds a way exactly when the flood fill gets there
##   godot --headless --path . res://tests/maps/arena_maps_test.tscn

const WALL_SCENE := preload("res://src/buildings/wall.tscn")
const RUNNER_CONFIG: RoleConfig = preload("res://balance/units/runner.tres")
const HUNTER_CONFIG: RoleConfig = preload("res://balance/units/hunter.tres")
## Flood-fill sample spacing. Smaller than any obstacle can be jumped: two free samples on both
## sides of the thinnest collider (a 16 px rim) are >= 2 r + 16 px apart.
const STEP := 8.0
const MASK := PhysicsLayers.OBSTACLE | PhysicsLayers.BUILDING

var _failures: PackedStringArray = PackedStringArray()
var _map: ArenaMap
var _grid: BuildGrid
var _walls: Array[Node] = []


func _ready() -> void:
	GameManager.prepare_game_test()
	for id in MapCatalog.ids():
		var before := _failures.size()
		await _test_map(id)
		for i in range(before, _failures.size()):
			_failures[i] = "%s: %s" % [id, _failures[i]]
	MapCatalog.current = MapCatalog.VOLCANO

	if _failures.is_empty():
		print("PASS: match maps (%d)" % MapCatalog.ids().size())
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _test_map(id: StringName) -> void:
	MapCatalog.current = id
	print("[map] == %s" % id)
	_map = MapCatalog.create()
	add_child(_map)
	_grid = BuildGrid.new(
		ConstructionManager.CELL_SIZE, PlateauMap.world_bounds().position,
		Rect2i(0, 0, int(PlateauMap.world_bounds().size.x / ConstructionManager.CELL_SIZE),
			int(PlateauMap.world_bounds().size.y / ConstructionManager.CELL_SIZE))
	)
	NavigationMap.for_body(_map)
	for i in NavigationMap.SETTLE_FRAMES + 2:
		await get_tree().physics_frame

	_test_layers_and_bounds()
	_test_generated_terrain_matches_plateaus()
	_test_parts_move_and_scale()
	_test_body_sizes()
	_test_free_spots()
	_test_vision_levels()
	_test_gate_cells_placeable()
	_test_reachability("open map", [], true, true)
	_test_cliff_jumps("open map")
	await _build_gates(false)
	_test_reachability("all gates built", [], null, false)
	await _clear_walls()
	await _build_gates(true)
	_test_reachability("gates with their door left free", [], true, false)
	await _clear_walls()

	_test_ramp_slots_placeable()
	await _build_ramp_tops(false)
	_test_reachability("ramp tops walled", [], false, false)
	_test_cliff_jumps("ramp tops walled")
	await _clear_walls()
	await _build_ramp_tops(true)
	_test_reachability("ramp tops with their middle left free", [], true, false)
	await _clear_walls()
	_map.free()


func _test_layers_and_bounds() -> void:
	var bodies := _map.obstacle_bodies()
	_check(bodies.size() >= 13, "the map has its cliff, lava, border and generated bodies (%d)" % bodies.size())
	for body in bodies:
		_eq(body.collision_layer, PhysicsLayers.OBSTACLE, "%s is on the obstacle layer" % body.name)
		_eq(body.collision_mask, 0, "%s collides with nothing itself" % body.name)
	_eq(_map.ramp_count(), _map.plateau_parts().size(), "one ramp per plateau")
	var bounds := PlateauMap.world_bounds()
	_eq(bounds.size, MapCatalog.entry().size as Vector2, "the world has the size of the chosen map")
	_eq(bounds.get_center(), Vector2.ZERO, "the middle of the map is the origin")
	_eq(bounds.size.posmod(ConstructionManager.CELL_SIZE), Vector2.ZERO, "the map is whole build cells")
	for place: Vector2 in _map.deposit_positions():
		_check(bounds.has_point(place) and _free(place, RUNNER_CONFIG.body_radius), "deposit %s can be reached" % place)


## The cliff rim is generated in map space by tools/map_terrain.py: after a plateau part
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
			+ "tools/map_terrain.py after moving or scaling a plateau") % [i + 1, missing])


func _on_polygon(point: Vector2, polygon: PackedVector2Array) -> bool:
	for vertex in polygon:
		if vertex.distance_to(point) < 1.0:
			return true
	return false


## Parts are placed, not baked: moving or scaling a part moves its plateau / ramp data and its
## obstacle body.
func _test_parts_move_and_scale() -> void:
	var map := MapCatalog.create()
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
	map.free()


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
	## A full lobby is one Hunter and Runners; each on a spawn of their own.
	var runners := NetworkManager.MAX_PLAYERS - 1
	var spots := _map.runner_spawn_positions(runners)
	_eq(spots.size(), runners, "a spawn for every Runner")
	for i in spots.size():
		for j in i:
			_check(spots[i].distance_to(spots[j]) >= RUNNER_CONFIG.body_radius * 2.0, "Runner spawns %d and %d are apart" % [i, j])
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


## The Wall places across the top of each ramp (docs/construction.README.md §2.1).
func _test_ramp_slots_placeable() -> void:
	var validator := PlacementValidator.new(_grid)
	var space := get_viewport().world_2d.direct_space_state
	for ramp in range(1, _map.ramp_count() + 1):
		var places := _map.ramp_top_slots(ramp, _grid.cell_size)
		_eq(places.size(), 3, "ramp %d has three places across its top" % ramp)
		for i in places.size():
			var key := _grid.add_slot(ramp, i, places[i].origin, places[i].get_rotation())
			_check(validator.can_place(key, Vector2i.ONE, space), "ramp %d: a Wall fits on place %d" % [ramp, i])
			_check(not _grid.contains_footprint(key, Vector2i(2, 2)), "only one-cell structures fit on a ramp place")
			_eq(_grid.nearest_slot(places[i].origin, 10.0, Vector2i.ZERO), key, "the place is found at its middle")
		_eq(_grid.nearest_slot(places[1].origin + Vector2(900, 0), 60.0, Vector2i.ZERO), Vector2i.ZERO,
			"far from the ramp the raster is used")


func _build_ramp_tops(leave_middle_free: bool) -> void:
	for ramp in range(1, _map.ramp_count() + 1):
		var places := _map.ramp_top_slots(ramp, _grid.cell_size)
		for i in places.size():
			if leave_middle_free and i == 1:
				continue
			var wall := WALL_SCENE.instantiate() as Building
			wall.grid = _grid
			wall.anchor_cell = Vector2i(BuildGrid.SLOT_KEY_X - ramp, i)
			add_child(wall)
			_walls.append(wall)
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
			_test_ways(label, radius, plateau, got)
			if expected == null:
				print("[map] %s: %s %s plateau %d" % [label, who, "reaches" if got else "does not reach", plateau])
				continue
			_check(got == bool(expected), "%s: %s %s plateau %d" % [
				label, who, "reaches" if expected else "does not reach", plateau
			])


## The way finder agrees with the flood fill: it ends on the plateau exactly when it can be reached,
## and the body fits along every leg.
func _test_ways(label: String, radius: float, plateau: int, reachable: bool) -> void:
	var from := _map.shop_position()
	var target := _map.plateau_point(plateau)
	var way := NavigationPaths.to_point(from, target, _map, radius)
	_check(not way.is_empty() and (way[-1].distance_to(target) < 1.0) == reachable,
		"%s: a body of %d px %s plateau %d (ends at %s)" % [label, radius, "finds the way to" if reachable else "stops below", plateau, way[-1]])
	for i in way.size():
		_check(_free(way[i], radius - NavigationMap.SQUEEZE), "%s: waypoint %d to plateau %d is free" % [label, i, plateau])


## A Runner gets onto every plateau and down again without needing the ramp. A jump starts and
## lands on free ground, is as short as a cliff is wide and never crosses lava, water or props.
func _test_cliff_jumps(label: String) -> void:
	var radius := RUNNER_CONFIG.body_radius
	var cliffs: Array[RID] = []
	for body in _map.cliff_bodies():
		cliffs.append(body.get_rid())
	_check(cliffs.size() >= _map.ramp_count(), "the map names its cliffs")
	var longest := 0.0
	for plateau in range(1, _map.ramp_count() + 1):
		var top := _map.plateau_point(plateau)
		for way: Array in [[_map.shop_position(), top], [top, _map.shop_position()]]:
			var route := NavigationPaths.climbing(way[0], way[1], _map, radius)
			var points: PackedVector2Array = route.points
			var jumps: PackedByteArray = route.jumps
			_eq(jumps.size(), points.size(), "one jump mark per waypoint")
			_check(points[-1].distance_to(way[1]) < 1.0, "%s: a Runner gets from %s to %s" % [label, way[0], way[1]])
			for i in points.size():
				_check(_free(points[i], radius - NavigationMap.SQUEEZE), "%s: he stands free at %s" % [label, points[i]])
				if jumps[i] == 0:
					continue
				_check(i > 0, "a jump has a take-off point")
				longest = maxf(longest, points[i].distance_to(points[i - 1]))
				var over := PhysicsRayQueryParameters2D.create(points[i - 1], points[i], PhysicsLayers.OBSTACLE, cliffs)
				_check(get_viewport().world_2d.direct_space_state.intersect_ray(over).is_empty(),
					"%s: the jump %s -> %s crosses only cliffs" % [label, points[i - 1], points[i]])
	print("[map] %s: longest cliff jump %.0f px" % [label, longest])
	_check(longest < 420.0, "%s: jumps are as short as the cliffs (longest %.0f px)" % [label, longest])


func _flood(start: Vector2, radius: float) -> Dictionary:
	var bounds := PlateauMap.world_bounds()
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
	var local := (world - PlateauMap.world_bounds().position) / STEP
	return Vector2i(roundi(local.x), roundi(local.y))


func _point(key: Vector2i) -> Vector2:
	return PlateauMap.world_bounds().position + Vector2(key) * STEP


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

extends Node
## The 3D view of a match: the models (assets/models, ModelView: every model opens, has its
## images, tiers and animations), ground heights, screen <-> world conversion, the match camera
## in 3D and switching between the 2D and the 3D view.
##   godot --headless --path . res://tests/world3d/world3d_test.tscn

const REQUIRED := {
	"hunter": [&"idle", &"walk", &"sprint", &"attack_a", &"attack_b", &"heavy", &"cast", &"hit", &"death", &"spawn"],
	"runner": [&"idle", &"move", &"dodge", &"build", &"hit", &"death", &"spawn"],
	"building": [&"idle", &"build", &"hit", &"destroy"],
}

const VIEW := Vector2(1920, 1080)
const MATCH := "res://game/match/match.tscn"

var _failed := 0


func _ready() -> void:
	_test_catalog()
	_test_models()
	_test_world_position()
	_test_ground_height()
	_test_screen_conversion()
	await _test_camera()
	await _test_switch()
	print("world3d_test: %s" % ("OK" if _failed == 0 else "%d FAILED" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
		push_error("FAILED: " + what)


func _names() -> Array:
	return ((load(ModelView.FOLDER + "models.json") as JSON).data as Dictionary).keys()


func _test_catalog() -> void:
	for prefix in ["hunter", "runner"]:
		var count := _names().filter(func(n: String) -> bool: return n.begins_with(prefix)).size()
		_check(count == Unit.SPRITE_COUNT, "%s: one model per selectable look" % prefix)
	for name in ["wall", "tower", "crystal_mine", "heal_tower", "research_center", "item_shop", "caldera_map"]:
		_check(_names().has(name), "catalog has " + name)


func _test_models() -> void:
	for text: String in _names():
		var view := ModelView.create(text)
		add_child(view)
		var meshes := view.find_children("*", "MeshInstance3D", true, false)
		_check(not meshes.is_empty(), text + " has meshes")
		if text == "caldera_map":
			for mesh: MeshInstance3D in meshes:
				for i in mesh.mesh.get_surface_count():
					_check(_image(mesh.get_surface_override_material(i), "color_image"), "map surface has its image")
			view.free()
			continue
		_check(meshes.size() == ModelView.tier_count(text), text + " has one mesh per tier")
		for tier in range(1, ModelView.tier_count(text) + 1):
			view.set_tier(tier)
			var shown := meshes.filter(func(m: MeshInstance3D) -> bool: return m.visible).size()
			_check(shown == tier, "%s tier %d shows %d parts" % [text, tier, shown])
		for image in ["color_image", "normal_image", "surface_image"]:
			_check(_image((meshes[0] as MeshInstance3D).material_override, image), "%s has %s" % [text, image])
		var group := text.get_slice("_", 0)
		for animation: StringName in REQUIRED.get(group, REQUIRED.building):
			view.play(animation)
			_check(view.current_animation() == animation, "%s plays %s" % [text, animation])
		view.free()


func _test_world_position() -> void:
	var place := ModelView.to_world(Vector2(ModelView.CELL, -2.0 * ModelView.CELL), 1.5)
	_check(place.is_equal_approx(Vector3(1.0, 1.5, -2.0)), "game x / y become 3D x / z, one unit per cell")


func _map() -> VolcanoMap:
	var map := (load("res://assets/maps/volcano_map/volcano_map.tscn") as PackedScene).instantiate() as VolcanoMap
	map.position = PlateauMap.MAP_ORIGIN
	add_child(map)
	return map


func _test_ground_height() -> void:
	var map := _map()
	var ground := GroundHeight.from_map(map)
	_check(ground.at(map.shop_position()) == 0.0, "the shop stands on the lowland")
	for i in range(1, map.ramp_count() + 1):
		_check(ground.at(map.plateau_point(i)) == ModelView.PLATEAU_HEIGHT, "plateau %d is high" % i)
		var ramp := map.ramp_polygons()[i - 1]
		var middle := (ramp[0] + ramp[1] + ramp[2] + ramp[3]) / 4.0
		var half := ground.at(middle) / ModelView.PLATEAU_HEIGHT
		_check(half > 0.35 and half < 0.65, "the middle of ramp %d is half way up (%.2f)" % [i, half])
		## Along the ramp from its foot the ground only rises.
		var up := (map.plateau_point(i) - middle).normalized()
		_check(ground.at(middle + up * 30.0) > ground.at(middle - up * 30.0), "ramp %d rises towards its plateau" % i)
	map.free()


func _test_screen_conversion() -> void:
	var map := _map()
	WorldView.is_3d = true
	WorldView.ground = GroundHeight.from_map(map)
	var ramp := map.ramp_polygons()[1]
	var places := {
		"lowland": map.shop_position(),
		"plateau": map.plateau_point(2),
		"ramp": (ramp[0] + ramp[1] + ramp[2] + ramp[3]) / 4.0,
	}
	var viewport := SubViewport.new()
	viewport.size = VIEW
	add_child(viewport)
	var camera := Camera3D.new()
	camera.fov = rad_to_deg(WorldView.FOV)
	viewport.add_child(camera)
	for zoom: float in [0.5, 1.0, 1.5]:
		for text: String in places:
			var place: Vector2 = places[text]
			for shift in [Vector2.ZERO, Vector2(300, 150), Vector2(-250, -180)]:
				var center: Vector2 = place + shift
				var height := WorldView.height_at(place)
				var screen := WorldView.project(place, height, VIEW, center, zoom)
				var back := WorldView.pick(screen, VIEW, center, zoom)
				_check(back.distance_to(place) < 1.0, "%s, zoom %.1f: screen and back (off by %s)" % [text, zoom, back - place])
				camera.transform = WorldView.camera_transform(VIEW, center, zoom)
				var seen := camera.unproject_position(ModelView.to_world(place, height))
				_check(seen.distance_to(screen) < 0.5, "%s, zoom %.1f: same place as the 3D camera shows" % [text, zoom])
	WorldView.is_3d = false
	WorldView.ground = null
	_check(WorldView.offset(VIEW, VIEW, 2.0) == VIEW * 0.25, "2D: plain zoomed screen distance")
	viewport.free()
	map.free()


func _test_camera() -> void:
	WorldView.is_3d = true
	var camera := Camera2D.new()
	camera.set_script(load("res://game/camera/match_camera.gd"))
	add_child(camera)
	await get_tree().process_frame
	var view := get_viewport().get_visible_rect().size
	camera.zoom_smoothing = 0.0
	camera.global_position = Vector2.ZERO
	var cursor := view * Vector2(0.7, 0.3)
	var before: Vector2 = camera.global_position + WorldView.offset(cursor, view, camera.zoom_factor)
	camera.zoom_by_wheel(2, cursor)
	var after: Vector2 = camera.global_position + WorldView.offset(cursor, view, camera.zoom_factor)
	_check(before.distance_to(after) < 0.5, "3D: the ground under the cursor stays while zooming")
	## Scrolled fully out, each map corner is on the screen, at least the padding away from its edges.
	camera.zoom_factor = 1.0
	for x in [-1.0, 1.0]:
		for y in [-1.0, 1.0]:
			camera.center_on(Vector2(x, y) * 1.0e5)
			var bounds := PlateauMap.world_bounds()
			var corner := bounds.get_center() + bounds.size * 0.5 * Vector2(x, y)
			var seen := WorldView.project(corner, 0.0, view, camera.global_position, 1.0)
			var room: float = camera.bound_padding - 1.0
			_check(Rect2(Vector2.ZERO, view).grow_individual(-room if x < 0 else 0.0, -room if y < 0 else 0.0,
				-room if x > 0 else 0.0, -room if y > 0 else 0.0).has_point(seen), "3D: map corner %s can be scrolled into view (%s)" % [Vector2(x, y), seen])
	camera.free()
	WorldView.is_3d = false


func _test_switch() -> void:
	GameManager.prepare_game_test()
	var game := (load(MATCH) as PackedScene).instantiate()
	add_child(game)
	await get_tree().process_frame
	var map := game.get_node("VolcanoMap") as VolcanoMap
	_check(not WorldView.is_3d and game.get_node_or_null("MatchView3D") == null, "a match starts in 2D")
	game._show_3d(true)
	await get_tree().process_frame
	_check(WorldView.is_3d and not map.visible, "3D replaces the 2D map art")
	_check(get_viewport().canvas_cull_mask & game.visibility_layer == 0, "3D takes the 2D world off the screen")
	_check(get_viewport().canvas_cull_mask & 1 == 1, "the HUD stays on the screen")
	game._show_3d(false)
	await get_tree().process_frame
	_check(not WorldView.is_3d and map.visible and get_viewport().get_camera_3d() == null, "back to 2D")
	_check(get_viewport().canvas_cull_mask & game.visibility_layer != 0, "the 2D world is back on the screen")
	game._show_3d(true)
	game.free()
	_check(not WorldView.is_3d, "leaving the match ends the 3D view")


func _image(material: Material, parameter: String) -> bool:
	return material is ShaderMaterial and (material as ShaderMaterial).get_shader_parameter(parameter) is Texture2D

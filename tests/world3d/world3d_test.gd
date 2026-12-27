extends Node
## The 3D view of a match: the models (assets/models, ModelView: every model opens, has its
## images, tiers and animations), ground heights, screen <-> world conversion, the match camera
## in 3D, its quality levels, and the models that follow units and structures.
##   godot --headless --path . res://tests/world3d/world3d_test.tscn

const REQUIRED := {
	"hunter": [&"idle", &"walk", &"sprint", &"attack_a", &"attack_b", &"heavy", &"cast", &"hit", &"death", &"spawn"],
	"runner": [&"idle", &"move", &"dodge", &"build", &"hit", &"death", &"spawn"],
	"collector": [&"idle"],
	"building": [&"idle", &"build", &"hit", &"destroy"],
}

const VIEW := Vector2(1920, 1080)
const MATCH := "res://game/match/match.tscn"

var _failed := 0


func _ready() -> void:
	_test_catalog()
	_test_models()
	_test_shader_values()
	_test_world_position()
	_test_ground_height()
	_test_screen_conversion()
	await _test_camera()
	_test_quality()
	await _test_view()
	await _test_entity_models()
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
		_check(count == SkinProgress.MODELS, "%s: one model per level" % prefix)
	for name in ["wall", "tower", "crystal_mine", "heal_tower", "research_center", "crystal_extractor", "collector_hub", "collector_drone", "item_shop"]:
		_check(_names().has(name), "catalog has " + name)
	for map in MapCatalog.ids():
		_check(_names().has(String(MapCatalog.entry(map).model)), "catalog has the map %s" % map)


## The HUD shows pictures of the very model that stands in the match.
func _test_pictures() -> void:
	for i in Unit.SPRITE_COUNT:
		## The file without a suffix shows the colours of <name>_color.webp.
		var dark := SkinProgress.is_dark(i)
		_check(_file(ModelPictures.portrait(i, RoleConfig.Role.HUNTER)) == UnitModel.model_name(i, RoleConfig.Role.HUNTER) + ("" if dark else "_light"), "Hunter portrait %d" % i)
		_check(_file(ModelPictures.portrait(i, RoleConfig.Role.RUNNER)) == UnitModel.model_name(i, RoleConfig.Role.RUNNER) + ("_dark" if dark else ""), "Runner portrait %d" % i)
	for kind: BuildingDef.Kind in StructureModel.MODELS:
		var def := ConstructionManager.def_for(BuildingIcons.key_for_kind(kind))
		for level in range(1, def.max_level + 1):
			var model: StringName = StructureModel.MODELS[kind]
			var picture := "%s_%d" % [model, StructureModel.tier_for(model, level, def.max_level)] if ModelView.tier_count(model) > 1 else String(model)
			_check(_file(BuildingIcons.icon_for_def(def, level)) == picture,
				"%s level %d shows its parts" % [model, level])


## Minimap picture: plateaus are the bright areas. Fails when the map moved but not the picture.
func _test_minimap(id: StringName) -> void:
	var picture := MapCatalog.picture(id).get_image()
	if picture.is_compressed():
		picture.decompress()
	var map := MapCatalog.create(id)
	add_child(map)
	var bounds := Rect2(map.position, MapCatalog.entry(id).size)
	_check(absf(float(picture.get_width()) / picture.get_height() - bounds.size.x / bounds.size.y) < 0.01, "%s: minimap picture has the shape of the map" % id)
	var middle_grey := _brightness(picture)
	for i in range(1, map.plateau_parts().size() + 1):
		var at := (map.plateau_point(i) - bounds.position) / bounds.size * Vector2(picture.get_size())
		var part := picture.get_region(Rect2i(Vector2i(at) - Vector2i(8, 8), Vector2i(16, 16)))
		_check(_brightness(part) > middle_grey * 1.1, "%s: minimap picture has plateau %d" % [id, i])
	map.free()


## Average brightness of a picture, 0..1.
func _brightness(picture: Image) -> float:
	var grey := picture.duplicate() as Image
	grey.clear_mipmaps()
	grey.convert(Image.FORMAT_L8)
	var sum := 0
	for value in grey.get_data():
		sum += value
	return sum / 255.0 / grey.get_data_size()


func _file(texture: Texture2D) -> String:
	return texture.resource_path.get_file().get_basename()


## Web builds draw only 16 meshes with instance uniforms, so no shader may have one; two models of
## one kind still have values of their own, also after a change of skin.
func _test_shader_values() -> void:
	for folder in ["res://src/world3d/", "res://src/vision/"]:
		for file in DirAccess.get_files_at(folder):
			if file.get_extension() in ["gdshader", "gdshaderinc"]:
				for line in FileAccess.get_file_as_string(folder + file).split("\n"):
					_check(not line.begins_with("instance uniform"), "%s has no instance uniform" % file)
	var red := ModelView.create(&"runner_core")
	var plain := ModelView.create(&"runner_core")
	red.set_shader_value(&"tint", Color.RED)
	red.set_shader_value(&"team_color", Color.BLUE)
	red.wear(&"dark")
	var meshes := [red, plain].map(func(view: ModelView) -> ShaderMaterial:
		return (view.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).material_override)
	_check(meshes[0].get_shader_parameter("tint") == Color.RED and meshes[1].get_shader_parameter("tint") != Color.RED,
		"a value belongs to one model")
	_check((meshes[0].next_pass as ShaderMaterial).get_shader_parameter("team_color") == Color.BLUE, "the outline gets its value too")
	red.free()
	plain.free()


func _test_models() -> void:
	for text: String in _names():
		var view := ModelView.create(text)
		add_child(view)
		var meshes := view.find_children("*", "MeshInstance3D", true, false)
		_check(not meshes.is_empty(), text + " has meshes")
		if ModelView.is_map(text):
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


func _map() -> ArenaMap:
	var map := (load("res://assets/maps/volcano_map/volcano_map.tscn") as PackedScene).instantiate() as ArenaMap
	map.position = PlateauMap.world_bounds().position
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
	_check(WorldView.offset(VIEW, VIEW, 2.0) == VIEW * 0.25, "without the view: plain zoomed screen distance")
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
	_check(before.distance_to(after) < 0.5, "the ground under the cursor stays while zooming")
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
				-room if x > 0 else 0.0, -room if y > 0 else 0.0).has_point(seen), "map corner %s can be scrolled into view (%s)" % [Vector2(x, y), seen])
	camera.free()
	WorldView.is_3d = false


func _test_view() -> void:
	GameManager.prepare_game_test()
	var game := (load(MATCH) as PackedScene).instantiate()
	add_child(game)
	await get_tree().process_frame
	_check(not WorldView.is_3d and game.get_node_or_null("MatchView3D") == null, "a headless match runs without the view")
	game.show_3d()
	await get_tree().process_frame
	_check(WorldView.is_3d and get_viewport().get_camera_3d() != null, "the view shows the match in 3D")
	_check(get_viewport().canvas_cull_mask & game.visibility_layer == 0, "what lies flat is taken off the screen")
	_check(get_viewport().canvas_cull_mask & 1 == 1, "the HUD stays on the screen")
	_check(game.get_node("Map") is ArenaMap, "the match has its map")
	var field := get_tree().get_first_node_in_group(MineralField.GROUP) as MineralField
	_check(field.deposits().size() == (game.get_node("Map") as ArenaMap).deposit_positions().size(), "a deposit on every marker of the map")
	_check(field.wanted() > 0 and field.filled().size() == field.wanted(), "the match starts with Minerals")
	var few := field.wanted()
	MapCatalog.current = MapCatalog.WINTER
	_check(field.wanted() > few or few == field.deposits().size(), "a bigger map holds more deposits")
	MapCatalog.current = MapCatalog.VOLCANO
	_test_pictures()
	for map in MapCatalog.ids():
		_test_minimap(map)

	## The player's quality setting reaches the picture.
	var kept := SettingsManager.graphics
	var picture := game.get_node("MatchView3D/WorldPicture") as SubViewport
	SettingsManager.graphics = ViewQuality.Setting.HIGH
	SettingsManager.graphics_changed.emit()
	var fine := picture.size
	_check(get_viewport().msaa_3d != Viewport.MSAA_DISABLED and _sun(game).shadow_enabled, "high: smooth edges and shadows")
	SettingsManager.graphics = ViewQuality.Setting.LOW
	SettingsManager.graphics_changed.emit()
	_check(get_viewport().msaa_3d == Viewport.MSAA_DISABLED and not _sun(game).shadow_enabled, "low: neither")
	_check(get_viewport().scaling_3d_scale < 1.0 and picture.size.x < fine.x, "low: fewer pixels")
	SettingsManager.graphics = kept
	game.free()
	_check(not WorldView.is_3d and get_viewport().canvas_cull_mask & WorldView.WORLD_LAYER != 0 \
		and is_equal_approx(get_viewport().scaling_3d_scale, 1.0), "leaving the match ends the view")


func _sun(game: Node) -> DirectionalLight3D:
	return game.find_children("*", "DirectionalLight3D", true, false)[0] as DirectionalLight3D


## AUTO: down while the game is slow, back up when that does not help.
func _test_quality() -> void:
	var slow := ViewQuality.SLOW_FPS * 0.5
	var fast := ViewQuality.SLOW_FPS * 1.5
	var quality := ViewQuality.new()
	_run(quality, fast, 60.0)
	_check(quality.level == ViewQuality.Level.HIGH, "a fast game stays at high")

	quality = ViewQuality.new()
	_run(quality, slow, ViewQuality.WARM_UP)
	_check(quality.level == ViewQuality.Level.HIGH, "a slow start does not count")
	_run(quality, slow, ViewQuality.WINDOW * 1.2)
	_run(quality, fast, 60.0)
	_check(quality.level == ViewQuality.Level.HIGH, "nor does a short dip")
	_run(quality, slow, ViewQuality.WINDOW * (ViewQuality.SLOW_WINDOWS + 1))
	_check(quality.level == ViewQuality.Level.MEDIUM, "a slow game steps down")
	_run(quality, fast, 60.0)
	_check(quality.level == ViewQuality.Level.MEDIUM, "and stays where it is fast enough")

	quality = ViewQuality.new()
	_run(quality, slow, 60.0)
	_check(quality.level == ViewQuality.Level.HIGH, "no gain at low: something else is slow, back to high")
	_run(quality, slow, 60.0)
	_check(quality.level == ViewQuality.Level.HIGH, "for good")

	quality = ViewQuality.new()
	_run(quality, slow * 0.5, ViewQuality.WARM_UP + ViewQuality.WINDOW * (ViewQuality.SLOW_WINDOWS + 1))
	_run(quality, slow, 60.0)
	_check(quality.level == ViewQuality.Level.LOW, "low stays when it is clearly faster, even if still slow")


func _run(quality: ViewQuality, fps: float, seconds: float) -> void:
	for i in int(seconds * fps):
		quality.measure(1.0 / fps)


func _test_entity_models() -> void:
	GameManager.prepare_sandbox()
	var game := (load(MATCH) as PackedScene).instantiate()
	add_child(game)
	await _frames(20)
	var runner: Unit
	var hunter: Unit
	for unit: Unit in get_tree().get_nodes_in_group("units"):
		if unit.role() == RoleConfig.Role.RUNNER:
			runner = unit
		else:
			hunter = unit
	var name_home := runner.name_label.position
	## Headless matches run without a camera.
	var camera := game.get_node("MatchCamera") as Camera2D
	camera.enabled = true
	camera.make_current()
	camera.set_process(false)
	game.show_3d()
	await _frames(2)
	var models := game.get_node("MatchView3D/EntityModels") as EntityModels
	var shop := get_tree().get_first_node_in_group("item_shop") as ItemShop
	_check(models.model_of(runner) != null and models.model_of(hunter) != null and models.model_of(shop) != null,
		"units and the shop have models")
	var picture := game.get_node("MatchView3D/WorldPicture") as SubViewport
	for art: CanvasItem in [runner.name_label, runner.health_bar, hunter.name_label]:
		_check(picture.canvas_cull_mask & art.visibility_layer == 0, "%s is not drawn on the ground" % art.name)

	## A Runner on the move: place, facing, animation.
	var start := runner.global_position
	for i in 12:
		runner.position += Vector2(4, 0)
		runner.sync_position = runner.position
		await get_tree().process_frame
	var runner_model := models.model_of(runner) as UnitModel
	_check(runner.global_position.x > start.x and runner_model.position.is_equal_approx(
		ModelView.to_world(runner.global_position, WorldView.height_at(runner.global_position))), "the model is where the unit is")
	camera.global_position = runner.global_position
	await _frames(2)
	var view := get_viewport().get_visible_rect().size
	var head := WorldView.project(runner.global_position, runner_model.position.y + runner_model.top, view,
		camera.global_position, camera.zoom.x)
	var bar := runner.health_bar as Control
	var bar_bottom := get_viewport().canvas_transform * (bar.position + Vector2(bar.size.x * bar.scale.x * 0.5, bar.size.y * bar.scale.y))
	_check(absf(bar_bottom.x - head.x) < 25.0 and bar_bottom.y < head.y and bar_bottom.y > head.y - 40.0,
		"the bars stand right above the model on the screen (%s, head %s)" % [bar_bottom, head])
	_check(runner_model.view.current_animation() == &"move", "a moving Runner plays move")
	_check(runner_model.view.basis.z.normalized().x > 0.85, "it faces its way")

	## The Hunter is visible only while the local team sees him.
	hunter.position = runner.position + Vector2(110, 0)
	hunter.sync_position = hunter.position
	await _frames(20)
	var hunter_model := models.model_of(hunter) as UnitModel
	_check(hunter.visible and hunter_model.visible, "the Hunter next to the Runner is shown")
	_check(_picked(models, hunter_model) == hunter, "his body can be clicked")
	hunter.call("_broadcast_swing", runner.global_position)
	var strikes := [hunter_model.view.current_animation()]
	hunter.skill_loadout[0] = HunterSkills.Index.BREAKER
	for i in 5:
		## Interrupted, with Breaker, or after a pause: the other blade is always next.
		hunter.skill_active[0] = 5.0 if i == 2 else 0.0
		await _frames(4 if i < 3 else 60)
		hunter.call("_broadcast_swing", runner.global_position)
		strikes.append(hunter_model.view.current_animation())
	hunter.skill_active[0] = 0.0
	_check(strikes == [&"attack_b", &"attack_a", &"attack_b", &"attack_a", &"attack_b", &"attack_a"], "strikes go left, right, left, right (%s)" % [strikes])
	var arc := false
	for i in 30:
		await get_tree().process_frame
		arc = arc or hunter_model.effects.is_slashing()
	_check(arc, "a strike leaves an arc of light")
	await _frames(40)
	_check(not hunter_model.effects.is_slashing(), "the arc is gone after the strike")
	await _frames(20)
	_check(hunter_model.view.basis.z.normalized().x < -0.85, "he turns to his target")
	hunter.position = _hidden_place()
	hunter.sync_position = hunter.position
	await _frames(20)
	_check(not hunter.visible and not hunter_model.visible, "a Hunter out of sight has no visible model")
	_check(_picked(models, hunter_model) == null, "and cannot be clicked")

	await _test_structure_models(game, models, runner, hunter)
	await _test_heal_beam(game, models, runner)
	await _test_effects(models, camera, runner, hunter)

	_check(runner.name_label.top_level and runner.name_label.position.distance_to(name_home) > 1.0, "the name is placed above the model")
	game.free()


func _test_structure_models(game: Node, models: EntityModels, runner: Unit, hunter: Unit) -> void:
	GameManager.players[1].crystals = 100000.0
	var construction := game.get_node("ConstructionManager") as ConstructionManager
	for i in 24:
		var spot := runner.global_position + Vector2.from_angle(i * 0.8) * (150.0 + i * 12.0)
		construction.place_now(1, "tower", construction.grid.snap_anchor_cell(spot, Vector2i(2, 2)))
		if not get_tree().get_nodes_in_group("buildings").is_empty():
			break
	await _frames(4)
	var tower: Building
	for node in get_tree().get_nodes_in_group("buildings"):
		tower = node
	if tower == null:
		_check(false, "a tower was placed")
		return
	var model := models.model_of(tower) as StructureModel
	_check(model != null and model.view.current_animation() == &"build", "a structure going up shows its construction")
	await _test_build_beam(models, runner, tower)
	GameManager.debug_instant_build = true
	tower.call("_begin_construction", 1)
	await _frames(20)
	GameManager.debug_instant_build = false
	_check(model.view.current_animation() == &"idle", "a finished structure stands")
	var before := _visible_parts(model)
	GameManager.debug_instant_build = true
	tower.call("_begin_construction", tower.def.max_level)
	await _frames(5)
	GameManager.debug_instant_build = false
	_check(_visible_parts(model) > before, "a higher level shows more parts")
	tower.fired.emit(hunter)
	_check(model.view.current_animation() == &"fire", "a shot plays fire")
	_check(_picked(models, model) == tower, "a structure can be clicked on its body")

	var known := VisionKnowledge.LastKnownBuilding.new()
	known.kind = BuildingDef.Kind.WALL
	known.level = 1
	known.position = runner.global_position
	var ghost := StructureModel.create_ghost(known)
	_check(ghost.building == null and ghost.view != null, "a remembered structure is a model without a structure")
	ghost.free()

	## The mouse asks before the view has noticed: this crashed the game.
	tower.free()
	_check(_picked(models, model) == null, "a destroyed structure cannot be clicked")
	await _frames(3)
	_check(is_instance_valid(model) and model.view.current_animation() == &"destroy", "a removed structure sinks first")
	await get_tree().create_timer(model.view.length_of(&"destroy") + 0.3).timeout
	_check(not is_instance_valid(model), "then its model is gone")

	for kind: BuildingDef.Kind in StructureModel.MODELS:
		var def := ConstructionManager.def_for(BuildingIcons.key_for_kind(kind))
		var name: StringName = StructureModel.MODELS[kind]
		_check(StructureModel.tier_for(name, 1, def.max_level) == 1, "%s starts with its first part" % name)
		_check(StructureModel.tier_for(name, def.max_level, def.max_level) == ModelView.tier_count(name), "%s ends complete" % name)


## The Runner's beam runs to what he is building, from next to it only.
func _test_build_beam(models: EntityModels, runner: Unit, site: Building) -> void:
	var home := runner.position
	var model := models.model_of(runner) as UnitModel
	runner.position = site.world_rect().get_center() + Vector2(site.world_rect().size.x * 0.5 + runner.config.body_radius + BuildOrder.REACH * 0.5, 0)
	runner.sync_position = runner.position
	## The jump there looks like a Dodge Roll.
	await _frames(60)
	_check(model.beam.is_on() and model.view.current_animation() == &"build", "a Runner next to his site builds it with a beam (%s, %s)" % [model.beam.is_on(), model.view.current_animation()])
	var end := model.beam.to_global(Vector3.RIGHT)
	_check(site.world_rect().has_point(Vector2(end.x, end.z) * ModelView.CELL), "the beam ends at the site")
	runner.position += Vector2(BuildOrder.REACH * 3.0, 0)
	runner.sync_position = runner.position
	await _frames(20)
	_check(not model.beam.is_on(), "too far away: no beam")
	runner.position = home
	runner.sync_position = home
	await _frames(20)


## Plasma from the Heal Tower to what it heals, for as long as there is something to heal.
func _test_heal_beam(game: Node, models: EntityModels, runner: Unit) -> void:
	var construction := game.get_node("ConstructionManager") as ConstructionManager
	GameManager.debug_instant_build = true
	for key: String in ["heal_tower", "wall"]:
		var known := get_tree().get_nodes_in_group("buildings").size()
		for i in 24:
			var spot := runner.global_position + Vector2.from_angle(i * 0.8) * (100.0 + i * 6.0)
			construction.place_now(1, key, construction.grid.snap_anchor_cell(spot, ConstructionManager.def_for(key).footprint))
			if get_tree().get_nodes_in_group("buildings").size() > known:
				break
	await _frames(10)
	var healer: Building
	var wall: Building
	for node: Building in get_tree().get_nodes_in_group("buildings"):
		if node.is_heal_tower():
			healer = node
		elif node.def.kind == BuildingDef.Kind.WALL:
			wall = node
	if healer == null or wall == null:
		_check(false, "a Heal Tower and a Wall were placed")
		return
	var model := models.model_of(healer) as StructureModel
	_check(not model.beam.is_on(), "nothing to heal: no beam")
	wall.health.take_damage(wall.max_health * 0.5, wall.max_health)
	var steady := true
	for i in 90:
		await get_tree().process_frame
		if i > 20 and wall.is_damaged() and not model.beam.is_on():
			steady = false
	_check(steady, "the beam runs without a break while it heals")
	var end := model.beam.to_global(Vector3.RIGHT)
	_check(wall.world_rect().has_point(Vector2(end.x, end.z) * ModelView.CELL), "it ends at the healed structure")
	_check(not (models.model_of(wall) as StructureModel).is_being_repaired(), "being healed is not a repair by the Runner")
	wall.health.heal(wall.max_health, wall.max_health)
	await _frames(30)
	_check(not model.beam.is_on(), "healed: the beam ends")
	var first := StructureModel.plasma_color(1, healer.def.max_level)
	var last := StructureModel.plasma_color(healer.def.max_level, healer.def.max_level)
	_check(first.g > first.r and last.r > last.g, "green at the first level, orange at the last")
	GameManager.debug_instant_build = false
	healer.queue_free()
	wall.queue_free()
	await _frames(90)


func _test_effects(models: EntityModels, camera: Camera2D, runner: Unit, hunter: Unit) -> void:
	hunter.position = runner.position + Vector2(200, 0)
	hunter.sync_position = hunter.position
	camera.global_position = runner.position
	await _frames(20)
	var hunter_model := models.model_of(hunter) as UnitModel

	## A shot: from the gun down to the body, then it is gone.
	var shot := (load("res://src/combat/projectile.tscn") as PackedScene).instantiate() as Projectile
	runner.get_parent().add_child(shot)
	shot.setup(runner.global_position, hunter, 600.0)
	await _frames(3)
	_check(models.shots().size() == 1, "a shot has a bolt")
	var bolt := models.shots()[0] as ShotModel
	var first := bolt.position
	await _frames(6)
	_check(bolt.position.x > first.x and bolt.position.y < first.y, "it flies to the target and down from the gun")
	_check(absf(bolt.height_on_way(hunter.global_position) - (hunter_model.position.y + hunter_model.top * 0.5)) < 0.05,
		"it ends at the middle of the body")
	await _frames(60)
	_check(models.shots().is_empty() and not is_instance_valid(bolt), "a landed shot leaves nothing behind")

	## Damage numbers: on the screen above the one who was hit, and they follow and rise.
	var number := FloatingNumber.spawn(runner.get_parent(), hunter.global_position, 12.0)
	number.over = hunter
	await _frames(2)
	var view := get_viewport().get_visible_rect().size
	var screen := get_viewport().canvas_transform * number.position
	var head := WorldView.project(hunter_model.entity.global_position, hunter_model.position.y + hunter_model.top, view,
		camera.global_position, camera.zoom.x)
	var reach := (EntityModels.NUMBER_SIDE + FloatingNumber.OFFSET_RADIUS) * camera.zoom.x + 2.0
	_check(number.top_level and absf(screen.x - head.x) < reach and absf(screen.y - head.y) < 60.0, "a number is drawn at the model (%s, head %s)" % [screen, head])
	var bar := hunter_model.entity.get_node("HealthBar") as Control
	_check(number.position.x - 12.0 > bar.global_position.x + bar.size.x * bar.scale.x, "and beside the health bar, not over it")
	var low := number.position.y
	await _frames(20)
	_check(number.position.y < low - 5.0, "it rises")

	## Skills on the model.
	var none: float = _shader_value(hunter_model, &"charge").a
	_check(is_zero_approx(none) and hunter_model.effects.crystal_count() == 0, "no skill: no effect")
	hunter.skill_loadout[0] = HunterSkills.Index.BREAKER
	hunter.skill_loadout[1] = HunterSkills.Index.PLUNDER
	hunter.skill_loadout[2] = HunterSkills.Index.SPRINT
	for slot in 3:
		hunter.skill_active[slot] = 5.0
	for i in 8:
		hunter.position += Vector2(5, 0)
		hunter.sync_position = hunter.position
		await get_tree().process_frame
	_check(_shader_value(hunter_model, &"charge").a > 0.5, "Breaker: the blades glow")
	_check(hunter_model.effects.crystal_count() == UnitEffects.CRYSTAL_COUNT, "Plunder: crystals circle him")
	_check(hunter_model.effects.is_streaking(), "Sprint: a streak of light")
	for slot in 3:
		hunter.skill_active[slot] = 0.0
	await _frames(40)
	_check(is_zero_approx(_shader_value(hunter_model, &"charge").a) and hunter_model.effects.crystal_count() == 0 \
		and not hunter_model.effects.is_streaking(), "all effects end with the skill")

	## The structure under the cursor before it is placed.
	var ghost := BuildGhost.new()
	runner.get_parent().add_child(ghost)
	ghost.def = ConstructionManager.def_for("tower")
	ghost.set_placement(BuildGrid.new(), Vector2i(3, 3), ghost.def.footprint, true)
	await _frames(2)
	_check(models.preview() != null and models.preview().view.model == &"tower", "placing shows the structure")
	ghost.visible = false
	await _frames(2)
	_check(models.preview() == null, "until it is put away")
	ghost.free()


func _shader_value(model: EntityModel, parameter: StringName) -> Color:
	return model.view.shader_value(parameter)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


## What a click from straight in front of the model's middle hits.
func _picked(models: EntityModels, model: EntityModel) -> Node2D:
	var middle := model.position + Vector3(0, model.top * 0.5, 0)
	var eye := middle + Vector3(0, 8, 5)
	return models.pick(eye, (middle - eye).normalized())


func _visible_parts(model: EntityModel) -> int:
	return model.view.find_children("*", "MeshInstance3D", true, false).filter(
		func(m: MeshInstance3D) -> bool: return m.visible).size()


## A corner of the map that nobody of the local team sees.
func _hidden_place() -> Vector2:
	var vision := VisionSystem.find_in(get_tree())
	var bounds := vision.world_bounds().grow(-150.0)
	for corner: Vector2 in [bounds.position, bounds.end, Vector2(bounds.end.x, bounds.position.y), Vector2(bounds.position.x, bounds.end.y)]:
		if not vision.is_world_visible(corner):
			return corner
	return bounds.position


func _image(material: Material, parameter: String) -> bool:
	return material is ShaderMaterial and (material as ShaderMaterial).get_shader_parameter(parameter) is Texture2D

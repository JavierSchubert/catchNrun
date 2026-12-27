extends Node
## Takes the HUD pictures of the 3D models: portraits, structure icons per part level, the shop and
## the minimap. Writes them to assets/pictures, where ModelPictures finds them. Run it again after a
## model or the map changed (needs a display):
##   godot --path . res://tests/world3d/hud_pictures_playground.tscn
## Options after `--`: --only=TEXT takes only pictures whose name contains TEXT.

const FOLDER := "res://assets/pictures/"
const SIZE := 256
const MINIMAP_WIDTH := 768
## Rendered larger and scaled down: smooth edges.
const OVERSAMPLE := 3
const FOV := 20.0
## Free edge around a model, share of its size.
const EDGE := 0.03

var _studio := SubViewport.new()
var _camera := Camera3D.new()


func _ready() -> void:
	var only := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--only="):
			only = argument.trim_prefix("--only=")
	DirAccess.make_dir_recursive_absolute(FOLDER)
	_studio.own_world_3d = true
	_studio.transparent_bg = true
	_studio.msaa_3d = Viewport.MSAA_4X
	_studio.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_studio)
	var light := _add_light(MapCatalog.VOLCANO, 1.15)
	_studio.add_child(_camera)
	var names := (load(ModelView.FOLDER + "models.json") as JSON).data as Dictionary
	for key: String in names:
		if ModelView.is_map(key):
			continue
		var tiers := ModelView.tier_count(key)
		for tier in range(1, tiers + 1):
			var file := key if tiers == 1 else "%s_%d" % [key, tier]
			if only.is_empty() or file.contains(only):
				await _take_model(key, tier, file)
		## The skin that is not in <name>_color.webp (ModelView.wear).
		if key.begins_with("hunter") or key.begins_with("runner"):
			var other := &"light" if key.begins_with("hunter") else &"dark"
			if only.is_empty() or ("%s_%s" % [key, other]).contains(only):
				await _take_model(key, 1, "%s_%s" % [key, other], other)
	light.free()
	for map in MapCatalog.ids():
		if only.is_empty() or ("minimap_%s" % map).contains(only):
			await _take_minimap(map)
	print("pictures are in ", FOLDER)
	get_tree().quit()


## No background, and a little more light than in the match: the pictures are small.
func _add_light(map: StringName, ambient_energy: float) -> Node:
	var light := Node.new()
	_studio.add_child(light)
	MatchView3D.add_light(light, map)
	for world: WorldEnvironment in light.find_children("*", "WorldEnvironment", true, false):
		world.environment.background_mode = Environment.BG_CLEAR_COLOR
		world.environment.ambient_light_energy = ambient_energy
	return light


func _take_model(key: String, tier: int, file: String, color_set := &"") -> void:
	var view := ModelView.create(key)
	if color_set != &"":
		view.wear(color_set)
	_studio.add_child(view)
	view.set_tier(tier)
	view.set_shader_value(&"energy", StructureModel.energy_color(key, tier, ModelView.tier_count(key)))
	view.hold(&"idle", 0.0)
	_studio.size = Vector2i(SIZE, SIZE) * OVERSAMPLE
	_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	_camera.fov = FOV
	var box := AABB()
	for mesh: MeshInstance3D in view.find_children("*", "MeshInstance3D", true, false):
		if mesh.visible:
			box = mesh.get_aabb() if not box.has_volume() else box.merge(mesh.get_aabb())
	if key.begins_with("hunter"):
		## Head and chest from the front.
		var top := box.end.y
		_look(Vector3(0, top * 0.77, 0), top * 0.56, 18.0, 6.0)
	elif key.begins_with("runner"):
		_look(box.get_center() + Vector3(0, 0.05, 0), maxf(box.size.x, box.size.y) * 1.12, 22.0, 14.0)
	else:
		_look(box.get_center(), box.size.length() * 0.96, 24.0, 32.0)
	await _save(file, Vector2i(SIZE, SIZE), not key.begins_with("hunter"))
	view.free()


## Camera on `target` so that `height` cells fill the picture; angles in degrees.
func _look(target: Vector3, height: float, yaw: float, pitch: float) -> void:
	var distance := height * 0.5 / tan(deg_to_rad(FOV * 0.5))
	var direction := Vector3.BACK.rotated(Vector3.RIGHT, -deg_to_rad(pitch)).rotated(Vector3.UP, deg_to_rad(yaw))
	_camera.look_at_from_position(target + direction * distance, target)


func _take_minimap(id: StringName) -> void:
	MapCatalog.current = id
	## The dark lava stone needs more light than snow and sand.
	var light := _add_light(id, 1.15 if id == MapCatalog.VOLCANO else float(MapCatalog.entry().ambient_energy))
	var map := ModelView.create(MapCatalog.entry().model)
	_studio.add_child(map)
	var bounds := PlateauMap.world_bounds()
	var size := Vector2i(MINIMAP_WIDTH, roundi(MINIMAP_WIDTH * bounds.size.y / bounds.size.x))
	_studio.size = size * 2
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = bounds.size.y / ModelView.CELL
	_camera.look_at_from_position(ModelView.to_world(bounds.get_center(), 40.0), ModelView.to_world(bounds.get_center()), Vector3.FORWARD)
	await _save("minimap_%s" % id, size)
	map.free()
	light.free()


## `trim` cuts the empty border off (stays square).
func _save(file: String, size: Vector2i, trim := false) -> void:
	for i in 3:
		await RenderingServer.frame_post_draw
	var image := _studio.get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	if trim:
		var used := image.get_used_rect()
		var side := ceili(maxi(used.size.x, used.size.y) * (1.0 + EDGE * 2.0))
		var square := Image.create_empty(side, side, false, Image.FORMAT_RGBA8)
		square.blit_rect(image, used, (Vector2i(side, side) - used.size) / 2)
		image = square
	image.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
	image.save_webp(FOLDER + file + ".webp", true, 0.92)

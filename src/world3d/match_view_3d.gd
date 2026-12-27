class_name MatchView3D
extends Node
## Shows the running match in 3D. Child of the match scene. Rules, input and vision do not know
## about it; servers, bots and headless tests run without it.
##
## The rules stay flat (2D). What the match draws flat goes into a picture instead of onto the
## screen, and the 3D ground shows that picture: fog, build grid, rings and click markers lie on
## ramps and plateaus. Units and structures are models on top (EntityModels).

const BACKGROUND := Color.BLACK
## Size of the 2D world picture at full size: about one texel per screen pixel at 1920 x 1080.
const PICTURE_SIZE := Vector2i(2432, 1408)
## Extra game px around the visible ground, so nothing is missing at the screen edges.
const PICTURE_MARGIN := 32.0

var _camera := Camera3D.new()
var _sun: DirectionalLight3D
var _snow: Snowfall
var _picture := SubViewport.new()
var _last_frame := Time.get_ticks_usec()


func _init() -> void:
	name = "MatchView3D"
	## After the match camera moved.
	process_priority = 100


func _enter_tree() -> void:
	var map := ArenaMap.find_in(get_tree())
	WorldView.is_3d = true
	WorldView.ground = GroundHeight.from_map(map) if map != null else null
	var viewport := get_viewport()
	viewport.canvas_cull_mask &= ~WorldView.WORLD_LAYER
	ViewQuality.auto.restart()
	SettingsManager.graphics_changed.connect(_apply_quality)
	get_window().size_changed.connect(_apply_quality)


func _exit_tree() -> void:
	WorldView.is_3d = false
	WorldView.ground = null
	var viewport := get_viewport()
	viewport.canvas_cull_mask |= WorldView.WORLD_LAYER
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.scaling_3d_scale = 1.0
	SettingsManager.graphics_changed.disconnect(_apply_quality)
	get_window().size_changed.disconnect(_apply_quality)
	ModelView.set_ground_parameter("overlay_image", null)


func _ready() -> void:
	_sun = add_light(self, MapCatalog.current)
	add_child(ModelView.create(MapCatalog.entry().model))
	if MapCatalog.entry().snow:
		_snow = Snowfall.new()
		add_child(_snow)
	_camera.fov = rad_to_deg(WorldView.FOV)
	add_child(_camera)
	_camera.make_current()
	_picture.name = "WorldPicture"
	_picture.transparent_bg = true
	_picture.canvas_cull_mask &= ~WorldView.CHROME_LAYER
	_picture.disable_3d = true
	_picture.world_2d = get_viewport().world_2d
	_picture.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_picture)
	ModelView.set_ground_parameter("overlay_image", _picture.get_texture())
	var bounds := PlateauMap.world_bounds()
	ModelView.set_ground_parameter("map_bounds", Vector4(bounds.position.x, bounds.position.y, bounds.end.x, bounds.end.y))
	_apply_quality()
	_follow_camera()
	add_child(EntityModels.new())
	for model: StringName in StructureModel.MODELS.values():
		ModelView.prepare(model)


func _process(_delta: float) -> void:
	_adjust_quality()
	_follow_camera()


## By the real clock: Godot caps `delta` when the game is very slow.
func _adjust_quality() -> void:
	var now := Time.get_ticks_usec()
	var seconds := (now - _last_frame) / 1.0e6
	_last_frame = now
	if SettingsManager.graphics == ViewQuality.Setting.AUTO and get_window().has_focus() \
			and ViewQuality.auto.measure(seconds):
		print("Graphics (auto): %s" % ViewQuality.Level.find_key(ViewQuality.auto.level))
		_apply_quality()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN:
		ViewQuality.auto.restart()


func _apply_quality() -> void:
	if _sun == null:
		return
	var values: Dictionary = ViewQuality.LEVELS[ViewQuality.level_for(SettingsManager.graphics)]
	var viewport := get_viewport()
	viewport.msaa_3d = values["msaa"]
	viewport.scaling_3d_scale = ViewQuality.scale_for(values, get_window().size)
	_sun.shadow_enabled = values["shadow"] > 0
	if _sun.shadow_enabled:
		RenderingServer.directional_shadow_atlas_set_size(values["shadow"], true)
	_picture.size = Vector2i(Vector2(PICTURE_SIZE) * float(values["picture"]))


func _follow_camera() -> void:
	var steering := get_viewport().get_camera_2d()
	if steering == null:
		return
	var view := get_viewport().get_visible_rect().size
	var center := steering.global_position
	var zoom := steering.zoom.x
	_camera.transform = WorldView.camera_transform(view, center, zoom)
	_sun.directional_shadow_max_distance = _camera.position.y * 1.7
	if _snow != null:
		_snow.follow(ModelView.to_world(center))
	var area := visible_ground(view, zoom)
	var scale := minf(_picture.size.x / area.size.x, _picture.size.y / area.size.y)
	## Whole texels only: the picture must not shimmer while the camera moves.
	var corner := ((center + area.position) * scale).floor() / scale
	_picture.canvas_transform = Transform2D(0.0, Vector2(scale, scale), 0.0, -corner * scale)
	ModelView.set_ground_parameter("overlay_rect",
		Vector4(corner.x, corner.y, _picture.size.x / scale, _picture.size.y / scale))


## Ground the camera can see (game px, relative to the point it looks at).
static func visible_ground(view: Vector2, zoom: float) -> Rect2:
	var area := Rect2(WorldView.offset(Vector2.ZERO, view, zoom), Vector2.ZERO)
	for corner in [Vector2.ZERO, Vector2(view.x, 0.0), view, Vector2(0.0, view.y)]:
		for height in [0.0, ModelView.PLATEAU_HEIGHT]:
			area = area.expand(WorldView.offset(corner, view, zoom, height))
	return area.grow(PICTURE_MARGIN)


## Sun and ambient light of the game, also used by the benchmark. Returns the sun.
static func add_light(parent: Node, map: StringName = MapCatalog.VOLCANO) -> DirectionalLight3D:
	var look := MapCatalog.entry(map)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = BACKGROUND
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = look.ambient
	environment.ambient_light_energy = look.ambient_energy
	var world := WorldEnvironment.new()
	world.environment = environment
	parent.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -38, 0)
	sun.light_color = look.sun
	sun.light_energy = look.sun_energy
	sun.shadow_enabled = true
	## One shadow picture for the whole view: four (the default) would draw everything four times.
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	parent.add_child(sun)
	return sun

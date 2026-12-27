class_name WorldFogOverlay
extends Node2D
## World-space fog of war for the local player's team (docs/vision.README.md §4, §10).
##
## One rect covers the whole map; fog_overlay.gdshader draws it per pixel:
##  - Currently lit: computed in the shader from VisionSystem.live_moving_sources() every frame,
##    so vision circles are round, soft at the rim and follow units smoothly. The light of the
##    structures is a texture that is only drawn when one of them changes (fog_lit).
##  - Terrain levels: a level texture (plateau / ramp polygons rasterised once in a SubViewport)
##    makes the lit area stop exactly at plateau cliffs (§3.1).
##  - Explored: a never-cleared SubViewport accumulates every lit pixel (fog_explored_stamp),
##    so previously seen terrain is dimmed and never-seen terrain is darker, but never black.
## It draws above units, buildings and ghosts (but below command markers, floating numbers and
## HUD), so fogged entities are darkened with the ground under them while the player's own click
## feedback stays visible.
##
## Presentation only. It never decides what is hidden; the entity presenter and ghost layer
## do that. With fog disabled or no VisionSystem the overlay hides itself.

const FOG_SHADER := preload("res://src/vision/fog_overlay.gdshader")
const STAMP_SHADER := preload("res://src/vision/fog_explored_stamp.gdshader")
## Must match MAX_FOG_SOURCES in fog_vision.gdshaderinc.
const MAX_SOURCES := 96
## World pixels per texel of the terrain level texture (cliff precision).
const LEVEL_TEXEL := 2.0
## World pixels per texel of the explored texture (sampled with linear filtering).
const EXPLORED_TEXEL := 16.0
const LIT_SHADER := preload("res://src/vision/fog_lit.gdshader")
## World pixels per texel of the light of the structures (sampled with linear filtering).
const LIT_TEXEL := 4.0

## Fog opacity of never-explored terrain. Dark, but the map stays readable (like the minimap).
@export_range(0.0, 1.0, 0.01) var unexplored_alpha := 0.72
## Fog opacity of terrain that was seen once but is not visible now.
@export_range(0.0, 1.0, 0.01) var previously_seen_alpha := 0.5
@export var fog_color := Color(0.015, 0.02, 0.035, 1.0)
## Width in pixels of the soft rim just inside a vision circle.
@export var edge_feather := 56.0
## Above Unit (1) and projectiles (6); below move chain / click markers (11-12, a command into
## the fog stays visible) and FloatingNumber (20).
@export var fog_z_index := 10

var _vision: VisionSystem
var _bounds := Rect2()
var _fog_rect: ColorRect
var _fog_material: ShaderMaterial
var _stamp_material: ShaderMaterial
var _level_viewport: SubViewport
var _explored_viewport: SubViewport
var _lit_viewport: SubViewport
var _lit_material: ShaderMaterial
var _standing: Array[Vector4] = []
var _levels_version := -1
var _sources := PackedVector4Array()


func _ready() -> void:
	z_index = fog_z_index
	_bounds = PlateauMap.world_bounds()
	_build_level_viewport()
	_build_explored_viewport()
	_build_lit_viewport()
	_fog_material = ShaderMaterial.new()
	_fog_material.shader = FOG_SHADER
	_fog_material.set_shader_parameter("fog_color", fog_color)
	_fog_material.set_shader_parameter("unexplored_alpha", unexplored_alpha)
	_fog_material.set_shader_parameter("seen_alpha", previously_seen_alpha)
	_fog_material.set_shader_parameter("explored_tex", _explored_viewport.get_texture())
	_fog_rect = ColorRect.new()
	_fog_rect.name = "FogRect"
	_fog_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fog_rect.position = _bounds.position
	_fog_rect.size = _bounds.size
	_fog_rect.material = _fog_material
	add_child(_fog_rect)
	for material in [_fog_material, _stamp_material, _lit_material]:
		_init_vision_params(material)
	for material in [_fog_material, _stamp_material]:
		material.set_shader_parameter("lit_tex", _lit_viewport.get_texture())
	_sources.resize(MAX_SOURCES)
	_bind_vision()


func _exit_tree() -> void:
	_unbind_vision()


func _process(_delta: float) -> void:
	if _vision == null or not is_instance_valid(_vision) or not visible:
		return
	if _vision.terrain_levels_version != _levels_version:
		_rebuild_levels()
	var live := _vision.live_moving_sources()
	for material in [_fog_material, _stamp_material]:
		_set_sources(material, live)


func _set_sources(material: ShaderMaterial, sources: Array[Vector4]) -> void:
	var count := mini(sources.size(), MAX_SOURCES)
	for i in count:
		_sources[i] = sources[i]
	material.set_shader_parameter("sources", _sources)
	material.set_shader_parameter("source_count", count)


## After every vision refresh (10 per second): the light of the structures is drawn again only when
## it changed, and what is lit now is added to the explored ground.
func _on_vision_updated() -> void:
	if not visible:
		return
	var standing := _vision.live_standing_sources()
	if standing != _standing:
		_standing = standing
		_set_sources(_lit_material, standing)
		_lit_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_explored_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _init_vision_params(material: ShaderMaterial) -> void:
	material.set_shader_parameter("world_rect",
		Vector4(_bounds.position.x, _bounds.position.y, _bounds.size.x, _bounds.size.y))
	material.set_shader_parameter("level_tex", _level_viewport.get_texture())
	material.set_shader_parameter("edge_feather", edge_feather)
	material.set_shader_parameter("source_count", 0)


# --- Render targets ---------------------------------------------------------------------------


func _texel_size(texel: float) -> Vector2i:
	return Vector2i(maxi(ceili(_bounds.size.x / texel), 1), maxi(ceili(_bounds.size.y / texel), 1))


## Terrain level per texel (red = level mask / 255), drawn from the VisionSystem's level areas.
func _build_level_viewport() -> void:
	_level_viewport = SubViewport.new()
	_level_viewport.name = "LevelViewport"
	_level_viewport.size = _texel_size(LEVEL_TEXEL)
	_level_viewport.disable_3d = true
	_level_viewport.transparent_bg = false
	_level_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_level_viewport)
	## After add_child: the viewport needs its canvas before it takes a canvas transform.
	var texel_scale := 1.0 / LEVEL_TEXEL
	_level_viewport.canvas_transform = Transform2D(0.0, Vector2(texel_scale, texel_scale), 0.0,
		-_bounds.position * texel_scale)


## Explored terrain: alpha 1 wherever a source ever lit a texel. Never cleared except on a
## knowledge reset (the viewing team changed).
func _build_explored_viewport() -> void:
	_explored_viewport = SubViewport.new()
	_explored_viewport.name = "ExploredViewport"
	_explored_viewport.size = _texel_size(EXPLORED_TEXEL)
	_explored_viewport.disable_3d = true
	_explored_viewport.transparent_bg = true
	_explored_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	_explored_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_stamp_material = ShaderMaterial.new()
	_stamp_material.shader = STAMP_SHADER
	var stamp := ColorRect.new()
	stamp.name = "Stamp"
	stamp.size = Vector2(_explored_viewport.size)
	stamp.material = _stamp_material
	_explored_viewport.add_child(stamp)
	add_child(_explored_viewport)


func _build_lit_viewport() -> void:
	_lit_viewport = SubViewport.new()
	_lit_viewport.name = "LitViewport"
	_lit_viewport.size = _texel_size(LIT_TEXEL)
	_lit_viewport.disable_3d = true
	_lit_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_lit_material = ShaderMaterial.new()
	_lit_material.shader = LIT_SHADER
	var light := ColorRect.new()
	light.name = "Light"
	light.size = Vector2(_lit_viewport.size)
	light.material = _lit_material
	_lit_viewport.add_child(light)
	add_child(_lit_viewport)


func _rebuild_levels() -> void:
	_levels_version = _vision.terrain_levels_version
	for child in _level_viewport.get_children():
		_level_viewport.remove_child(child)
		child.queue_free()
	var areas := _vision.terrain_level_areas()
	## Flat map: level 0 everywhere (every source sees everything).
	var ground := VisionSystem.LOWLAND_LEVEL if not areas.is_empty() else 0
	_level_viewport.add_child(_level_polygon(_rect_polygon(_bounds), ground))
	## Lookup order is ramps first, so draw in reverse: ramps end up on top of plateaus.
	for i in range(areas.size() - 1, -1, -1):
		_level_viewport.add_child(_level_polygon(areas[i]["polygon"], int(areas[i]["mask"])))
	_level_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	## Drawn with the old levels: once more at the next refresh.
	_standing = [Vector4.ZERO]


static func _level_polygon(points: PackedVector2Array, mask: int) -> Polygon2D:
	var polygon := Polygon2D.new()
	polygon.polygon = points
	polygon.color = Color(float(mask) / 255.0, 0.0, 0.0, 1.0)
	polygon.antialiased = false
	return polygon


static func _rect_polygon(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
		Vector2(rect.position.x, rect.end.y)])


# --- Vision binding ---------------------------------------------------------------------------


func _bind_vision() -> void:
	_vision = VisionSystem.find_in(get_tree())
	if _vision == null:
		_set_fog_visible(false)
		return
	_vision.fog_enabled_changed.connect(_on_fog_enabled_changed)
	_vision.knowledge_reset.connect(_on_knowledge_reset)
	_vision.vision_updated.connect(_on_vision_updated)
	_on_fog_enabled_changed(_vision.fog_enabled)


func _unbind_vision() -> void:
	if _vision != null and is_instance_valid(_vision):
		if _vision.fog_enabled_changed.is_connected(_on_fog_enabled_changed):
			_vision.fog_enabled_changed.disconnect(_on_fog_enabled_changed)
		if _vision.vision_updated.is_connected(_on_vision_updated):
			_vision.vision_updated.disconnect(_on_vision_updated)
		if _vision.knowledge_reset.is_connected(_on_knowledge_reset):
			_vision.knowledge_reset.disconnect(_on_knowledge_reset)
	_vision = null


func _on_fog_enabled_changed(enabled: bool) -> void:
	_set_fog_visible(enabled)


func _set_fog_visible(enabled: bool) -> void:
	visible = enabled
	## No stamping (and no GPU cost) while the fog is off: fog off gathers no knowledge (§7).
	if _explored_viewport != null and not enabled:
		_explored_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _on_knowledge_reset() -> void:
	_explored_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE

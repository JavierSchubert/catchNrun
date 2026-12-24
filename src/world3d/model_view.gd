class_name ModelView
extends Node3D
## One 3D model of a unit, a structure or the map (assets/models). Pure presentation: it never
## reads or changes game state. 1 unit = 1 build cell (64 px); models face +Z.
##
##   var view := ModelView.create(&"tower")
##   view.set_tier(3)
##   view.play(&"fire")

const CELL := 64.0
## Height of a plateau above the lowland, in cells (art/blender/terrain.py, H).
const PLATEAU_HEIGHT := 1.1
const FOLDER := "res://assets/models/"
const BLEND_SECONDS := 0.12
const MODEL_SHADER := preload("res://src/world3d/model.gdshader")
const GROUND_SHADER := preload("res://src/world3d/ground.gdshader")

var model := &""

var _player: AnimationPlayer
var _tiers: Array[MeshInstance3D] = []

## Loaded once and shared by all views: model name -> scene, model / map surface -> material.
static var _catalog := {}
static var _scenes := {}
static var _materials := {}


static func create(model_name: StringName) -> ModelView:
	var view := ModelView.new()
	view.model = model_name
	view.name = String(model_name).to_pascal_case()
	var root := _scene(model_name).instantiate()
	view.add_child(root)
	for node in root.find_children("*", "AnimationPlayer", true, false):
		view._player = node
	for node: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if model_name == &"caldera_map":
			for i in node.mesh.get_surface_count():
				node.set_surface_override_material(i, _ground_material(node.mesh.surface_get_material(i).resource_name))
		else:
			node.material_override = _material(model_name)
			view._tiers.append(node)
	view.set_tier(1)
	return view


## 2D game position (px) -> place in the 3D world.
static func to_world(position_2d: Vector2, height := 0.0) -> Vector3:
	return Vector3(position_2d.x / CELL, height, position_2d.y / CELL)


static func animations(model_name: StringName) -> Dictionary:
	return _entry(model_name).animations


## Highest set of parts the model has (structures: 3-4, units: 1).
static func tier_count(model_name: StringName) -> int:
	return (_entry(model_name).triangles as Dictionary).size()


## Shows the parts of all tiers up to `tier`.
func set_tier(tier: int) -> void:
	for mesh in _tiers:
		mesh.visible = int(String(mesh.name).trim_prefix("tier")) <= tier


func play(animation: StringName, speed := 1.0) -> void:
	if _player != null and _player.has_animation(animation):
		_player.play(animation, BLEND_SECONDS, speed)


func current_animation() -> StringName:
	return _player.current_animation if _player != null else &""


static func _entry(model_name: StringName) -> Dictionary:
	if _catalog.is_empty():
		_catalog = (load(FOLDER + "models.json") as JSON).data
	return _catalog[String(model_name)]


static func _folder(model_name: StringName) -> String:
	var text := String(model_name)
	if text == "caldera_map":
		return FOLDER + "map/"
	return FOLDER + ("units/" if text.begins_with("hunter") or text.begins_with("runner") else "buildings/")


static func _scene(model_name: StringName) -> PackedScene:
	if not _scenes.has(model_name):
		var scene := load(_folder(model_name) + model_name + ".glb") as PackedScene
		_scenes[model_name] = scene
		## Animations are shared resources: marking the loops once is enough.
		var probe := scene.instantiate()
		for player: AnimationPlayer in probe.find_children("*", "AnimationPlayer", true, false):
			var loops := animations(model_name)
			for key: String in loops:
				if loops[key]:
					player.get_animation(key).loop_mode = Animation.LOOP_LINEAR
		probe.free()
	return _scenes[model_name]


static func _material(model_name: StringName) -> ShaderMaterial:
	if not _materials.has(model_name):
		var base := _folder(model_name) + "textures/" + model_name
		var material := ShaderMaterial.new()
		material.shader = MODEL_SHADER
		material.set_shader_parameter("color_image", load(base + "_color.webp"))
		material.set_shader_parameter("normal_image", load(base + "_normal.webp"))
		material.set_shader_parameter("surface_image", load(base + "_surface.webp"))
		_materials[model_name] = material
	return _materials[model_name]



## Sets a shader parameter on every surface of the map.
static func set_ground_parameter(parameter: StringName, value: Variant) -> void:
	for key: String in _materials:
		if key.begins_with("map/"):
			(_materials[key] as ShaderMaterial).set_shader_parameter(parameter, value)


static func _ground_material(surface: String) -> ShaderMaterial:
	var key := "map/" + surface
	if not _materials.has(key):
		var base := FOLDER + "map/textures/" + surface
		var material := ShaderMaterial.new()
		material.shader = GROUND_SHADER
		material.set_shader_parameter("color_image", load(base + ".webp"))
		if ResourceLoader.exists(base + "_normal.webp"):
			material.set_shader_parameter("normal_image", load(base + "_normal.webp"))
		_materials[key] = material
	return _materials[key]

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
const UNIT_SHADER := preload("res://src/world3d/unit.gdshader")
const OUTLINE_SHADER := preload("res://src/world3d/unit_outline.gdshader")
const HOLOGRAM_SHADER := preload("res://src/world3d/hologram.gdshader")
const GROUND_SHADER := preload("res://src/world3d/ground.gdshader")

var model := &""

var _player: AnimationPlayer
var _animated := true
var _tiers: Array[MeshInstance3D] = []
var _skeleton: Skeleton3D
## Shader values of this view, and its own copy of the material that holds them.
var _values := {}
var _own: ShaderMaterial

## Loaded once and shared by all views: model name -> scene, model / map surface -> material.
static var _catalog := {}
static var _scenes := {}
static var _materials := {}
static var _outline: ShaderMaterial
static var _hologram: ShaderMaterial


static func create(model_name: StringName) -> ModelView:
	var view := ModelView.new()
	view.model = model_name
	view.name = String(model_name).to_pascal_case()
	var root := _scene(model_name).instantiate()
	view.add_child(root)
	for node in root.find_children("*", "AnimationPlayer", true, false):
		view._player = node
	for node in root.find_children("*", "Skeleton3D", true, false):
		view._skeleton = node
	for node: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if is_map(model_name):
			for i in node.mesh.get_surface_count():
				node.set_surface_override_material(i, _ground_material(node.mesh.surface_get_material(i).resource_name))
		else:
			node.material_override = _material(model_name)
			view._tiers.append(node)
	view.set_tier(1)
	return view


## A view of a mesh made in code (no file, no animations).
static func from_mesh(mesh: Mesh, material: Material) -> ModelView:
	var view := ModelView.new()
	var shape := MeshInstance3D.new()
	shape.name = "tier1"
	shape.mesh = mesh
	shape.material_override = material
	view.add_child(shape)
	view._tiers.append(shape)
	return view


## Units: puts on the "light" or the "dark" skin.
func wear(color_set: StringName) -> void:
	_dress(_material(model, color_set))


## Loads a model before it is needed, so that the first one does not stop the game.
static func prepare(model_name: StringName) -> void:
	_scene(model_name)
	_material(model_name)


## Draws the model as light only (placement preview).
func make_hologram() -> void:
	if _hologram == null:
		_hologram = ShaderMaterial.new()
		_hologram.shader = HOLOGRAM_SHADER
	_dress(_hologram)
	for mesh in _tiers:
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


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


## `restart`: from the beginning, also when it already runs.
func play(animation: StringName, speed := 1.0, restart := false) -> void:
	if _player == null or not _player.has_animation(animation):
		return
	if not restart and _player.assigned_animation == animation and _player.is_playing() \
			and is_equal_approx(_player.get_playing_speed(), speed):
		return
	if restart and _player.current_animation == animation:
		_player.stop(true)
	_player.play(animation, BLEND_SECONDS, speed)


## Shows one moment of an animation: `share` 0 = start, 1 = end (a structure being built).
func hold(animation: StringName, share: float) -> void:
	if _player == null or not _player.has_animation(animation):
		return
	if _player.assigned_animation != animation:
		_player.play(animation, 0.0)
		_player.pause()
	_player.seek(clampf(share, 0.0, 1.0) * length_of(animation), true)


func length_of(animation: StringName) -> float:
	return _player.get_animation(animation).length if _player != null and _player.has_animation(animation) else 0.0


## Turns one bone to a world direction (yaw), on top of the running animation.
func aim_bone(bone_name: String, yaw: float) -> void:
	var bone := _skeleton.find_bone(bone_name) if _skeleton != null else -1
	if bone < 0:
		return
	var pose := _skeleton.get_bone_global_pose(bone)
	pose.basis = Basis(Vector3.UP, yaw) * _skeleton.get_bone_global_rest(bone).basis
	_skeleton.set_bone_global_pose(bone, pose)


## Animation costs time even off the screen: switch it off there.
func set_animated(on: bool) -> void:
	_animated = on


## From now on the animation only moves with advance().
func drive_by_hand() -> void:
	if _player != null:
		_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL


## Moves the animation on. The owner decides how often: a calm structure needs few pictures per second.
func advance(delta: float) -> void:
	if _animated and delta > 0.0 and _player != null and _player.is_playing():
		_player.advance(delta)


## A value for this view only. Not an instance uniform: in web builds only the first 16 meshes that
## have some are drawn right, all others turn black.
func set_shader_value(parameter: StringName, value: Variant) -> void:
	_values[parameter] = value
	if _own == null:
		if not _tiers.is_empty():
			_dress(_tiers[0].material_override as ShaderMaterial)
		return
	_own.set_shader_parameter(parameter, value)
	if _own.next_pass != null:
		(_own.next_pass as ShaderMaterial).set_shader_parameter(parameter, value)


func shader_value(parameter: StringName) -> Variant:
	return _values.get(parameter)


## Puts a shared material on; with values of its own the view gets a copy (the images stay shared).
func _dress(material: ShaderMaterial) -> void:
	_own = null
	if not _values.is_empty():
		_own = material.duplicate() as ShaderMaterial
		if material.next_pass != null:
			_own.next_pass = material.next_pass.duplicate() as ShaderMaterial
		for parameter: StringName in _values:
			_own.set_shader_parameter(parameter, _values[parameter])
			if _own.next_pass != null:
				(_own.next_pass as ShaderMaterial).set_shader_parameter(parameter, _values[parameter])
	for mesh in _tiers:
		mesh.material_override = _own if _own != null else material


## Size in cells of the parts that are shown at tier 1.
func box() -> AABB:
	return _tiers[0].get_aabb() if not _tiers.is_empty() else AABB()


## The running, held or just finished animation.
func current_animation() -> StringName:
	return _player.assigned_animation if _player != null else &""


static func is_map(model_name: StringName) -> bool:
	return String(model_name).ends_with("_map")


static func _entry(model_name: StringName) -> Dictionary:
	if _catalog.is_empty():
		_catalog = (load(FOLDER + "models.json") as JSON).data
	return _catalog[String(model_name)]


static func _folder(model_name: StringName) -> String:
	var text := String(model_name)
	if is_map(model_name):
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


## The images hold the colours of one skin; the other one is an extra colour image
## (<name>_color_light / _dark, art/game/skins.py).
static func _material(model_name: StringName, color_set := &"") -> ShaderMaterial:
	var key := "%s/%s" % [model_name, color_set]
	if not _materials.has(key):
		var base := _folder(model_name) + "textures/" + model_name
		var material := ShaderMaterial.new()
		var is_unit := _folder(model_name).ends_with("units/")
		material.shader = UNIT_SHADER if is_unit else MODEL_SHADER
		if is_unit:
			if _outline == null:
				_outline = ShaderMaterial.new()
				_outline.shader = OUTLINE_SHADER
			material.next_pass = _outline
		var colors := "%s_color_%s.webp" % [base, color_set]
		material.set_shader_parameter("color_image", load(colors if ResourceLoader.exists(colors) else base + "_color.webp"))
		material.set_shader_parameter("normal_image", load(base + "_normal.webp"))
		material.set_shader_parameter("surface_image", load(base + "_surface.webp"))
		_materials[key] = material
	return _materials[key]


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
		if surface == "rock":
			material.set_shader_parameter("twinkle", 0.45)
		elif surface.ends_with("water"):
			material.set_shader_parameter("flow", 0.012)
		_materials[key] = material
	return _materials[key]

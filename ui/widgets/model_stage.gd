class_name ModelStage
extends SubViewportContainer
## One unit model in the light of the match, for menus. Without a screen (tests, servers) it stays
## empty. `blend`: which edges fade out, so the figure melts into the panel behind it.

const STAGE_FOV := 24.0
const BLEND_SHADER := preload("res://ui/widgets/model_stage.gdshader")

## Radians per second; 0 = the model keeps `yaw`.
var turn_speed := 0.0
## 1 = the whole model fits; larger = closer.
var zoom := 1.0
var yaw := 0.4
## Share of the model's height the camera looks at.
var look_height := 0.5

var _stage: SubViewport
var _camera: Camera3D
var _model: ModelView
var _shown := ""


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_stage = SubViewport.new()
	_stage.own_world_3d = true
	_stage.transparent_bg = true
	_stage.msaa_3d = Viewport.MSAA_4X
	add_child(_stage)
	MatchView3D.add_light(_stage)
	for world: WorldEnvironment in _stage.find_children("*", "WorldEnvironment", true, false):
		world.environment.background_mode = Environment.BG_CLEAR_COLOR
		world.environment.ambient_light_energy = 1.15
	_camera = Camera3D.new()
	_camera.fov = STAGE_FOV
	_stage.add_child(_camera)
	resized.connect(_aim)


## Share of the size over which each edge fades out: left, top, right, bottom.
func blend(edges: Vector4) -> void:
	var look := ShaderMaterial.new()
	look.shader = BLEND_SHADER
	look.set_shader_parameter(&"edges", edges)
	material = look


## `look`: SkinProgress. `animation` starts again even when the figure stays the same.
func show_unit(role: int, look: int, animation := &"idle") -> void:
	if _stage == null:
		return
	var key := "%d/%d" % [role, look]
	if key != _shown:
		_shown = key
		if _model != null:
			yaw = _model.rotation.y
			_model.free()
		_model = ModelView.create(UnitModel.model_name(look, role))
		_model.wear(UnitModel.color_set(look))
		_model.rotation.y = yaw
		_stage.add_child(_model)
		_aim()
	_model.play(animation)


## 1 = full light, 0 = black. Call it after show_unit.
func set_shade(brightness: float) -> void:
	if _model != null:
		_model.set_shader_value(&"tint", Color(brightness, brightness, brightness, 1.0))


func _aim() -> void:
	if _model == null or size.y <= 0.0:
		return
	var box := _model.box()
	var middle := Vector3(0.0, lerpf(box.position.y, box.end.y, look_height), 0.0)
	var reach := maxf(box.size.y, Vector2(box.size.x, box.size.z).length() / minf(size.x / size.y, 1.0)) * 1.12 / zoom
	var distance := reach * 0.5 / tan(deg_to_rad(STAGE_FOV * 0.5))
	_camera.position = middle + Vector3(0.0, 0.28, 1.0).normalized() * distance
	_camera.look_at(middle)


func _process(delta: float) -> void:
	if _model != null and turn_speed != 0.0:
		_model.rotation.y += turn_speed * delta

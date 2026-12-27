class_name EnergyBeam
extends MeshInstance3D
## A line of energy from one place to another, with a glow at both ends: the Runner's build beam,
## the Heal Tower's plasma and the Tower's shots. Always faces the camera (energy_beam.gdshader).

const SHADER := preload("res://src/world3d/energy_beam.gdshader")
## Seconds until a held beam is fully there, or gone.
const FADE_SECONDS := 0.18

## Cells: half width of the line, radius of the glow at the start and at the end.
var width := 0.05
var start_glow := 0.1
var end_glow := 0.15
## The start runs to a point: the tail of a shot.
var pointed := false
## 0 = straight and steady.
var waving := 1.0

var _strength := 0.0
var _last_color := Color.WHITE
## Its own copy: see ModelView.set_shader_value.
var _material: ShaderMaterial

static var _shape: Mesh
static var _shared: ShaderMaterial


func _init() -> void:
	if _shape == null:
		var quad := QuadMesh.new()
		quad.size = Vector2(2.0, 2.0)
		_shape = quad
		_shared = ShaderMaterial.new()
		_shared.shader = SHADER
		_shared.render_priority = 1
	mesh = _shape
	_material = _shared.duplicate() as ShaderMaterial
	material_override = _material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_level = true
	visible = false
	## The shader spreads the square between both ends: size for the camera's visibility check.
	custom_aabb = AABB(Vector3(-0.5, -1.0, -1.0), Vector3(2.0, 2.0, 2.0))


## Both ends in the 3D world. `color` alpha = strength.
func draw_between(from: Vector3, to: Vector3, color: Color) -> void:
	var way := to - from
	var length := maxf(way.length(), 0.0001)
	var x := way / length if way.length() > 0.0001 else Vector3.RIGHT
	var y := (Vector3.UP if absf(x.y) < 0.95 else Vector3.RIGHT).cross(x).normalized()
	global_transform = Transform3D(Basis(x * length, y, x.cross(y)), from)
	_material.set_shader_parameter(&"color", color)
	_material.set_shader_parameter(&"shape", Vector4(width, start_glow, end_glow, 1.0 if pointed else 0.0))
	_material.set_shader_parameter(&"motion", Vector2(waving, float(get_instance_id() % 97)))
	visible = color.a > 0.0


## A beam that stays on: call every frame. While `on` it runs between the given ends, afterwards
## it fades where it was.
func hold(delta: float, on: bool, from := Vector3.ZERO, to := Vector3.ZERO, color := Color.WHITE) -> void:
	_strength = move_toward(_strength, 1.0 if on else 0.0, delta / FADE_SECONDS)
	if on:
		draw_between(from, to, Color(color, color.a * _strength))
		_last_color = color
	elif visible:
		_material.set_shader_parameter(&"color", Color(_last_color, _last_color.a * _strength))
		visible = _strength > 0.0


func is_on() -> bool:
	return visible and _strength > 0.0


## Plain light without a shape of its own (trails, arcs).
static func glow_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	material.albedo_color = color
	return material

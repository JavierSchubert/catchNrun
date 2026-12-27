class_name Snowfall
extends MultiMeshInstance3D
## Falling snow around the point the match camera looks at (MapCatalog, "snow"). The shader moves
## the flakes and wraps them around the view, so nothing is computed here per frame.

const SHADER := preload("res://src/world3d/snowfall.gdshader")
const FLAKES := 2600

var _material := ShaderMaterial.new()


func _init() -> void:
	name = "Snowfall"
	_material.shader = SHADER
	var quad := QuadMesh.new()
	quad.material = _material
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = quad
	multimesh.instance_count = FLAKES
	var random := RandomNumberGenerator.new()
	random.seed = 24
	for i in FLAKES:
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(random.randf(), random.randf(), random.randf())))
	## The flakes are placed in the shader: never judged by where the node stands.
	custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func follow(center: Vector3) -> void:
	_material.set_shader_parameter("center", center)

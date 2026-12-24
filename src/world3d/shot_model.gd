class_name ShotModel
extends Node3D
## A Tower shot in 3D: a glowing bolt from the gun to the body of its target, then a short flash.
## Follows the 2D Projectile, which alone decides where the shot is and when it lands.

## Height of the Tower's gun above its ground (cells; art/blender/buildings.py).
const GUN_HEIGHT := 1.55
const COLOR := Color(0.25, 0.8, 1.0)
const FLASH_SECONDS := 0.2
const FLASH_SIZE := 0.75

var projectile: Projectile

var _start := Vector2.ZERO
var _start_height := 0.0
## Height of the target's middle; kept when the target is gone.
var _end_height := 0.6
var _bolt := MeshInstance3D.new()
var _flash_left := -1.0
var _material: StandardMaterial3D

static var _bolt_mesh: Mesh
static var _flash_mesh: Mesh


func setup(p_projectile: Projectile) -> void:
	projectile = p_projectile
	projectile.sprite.visibility_layer = WorldView.ART_LAYER
	_start = projectile.global_position
	_start_height = WorldView.height_at(_start) + GUN_HEIGHT
	if _bolt_mesh == null:
		var bolt := SphereMesh.new()
		bolt.radius = 0.075
		bolt.height = 0.15
		bolt.radial_segments = 10
		bolt.rings = 5
		_bolt_mesh = bolt
		var flash := SphereMesh.new()
		flash.radius = 0.5
		flash.height = 1.0
		flash.radial_segments = 16
		flash.rings = 8
		_flash_mesh = flash
	_material = glow_material(COLOR)
	## Solid while it flies: added light would turn white on bright ground.
	_material.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	_bolt.mesh = _bolt_mesh
	_bolt.material_override = _material
	_bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bolt.scale = Vector3(1.0, 1.0, 4.0)
	add_child(_bolt)


static func glow_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	material.albedo_color = color
	return material


## `target_middle`: height of the target model's middle, INF when it has none. `light`: fog.
func follow(target_middle: float, light: float) -> void:
	if target_middle < INF:
		_end_height = target_middle
	var place := projectile.global_position
	var next := ModelView.to_world(place, height_on_way(place))
	var way := next - position
	position = next
	if way.length_squared() > 0.0001:
		look_at(next + way, Vector3.UP if absf(way.normalized().y) < 0.99 else Vector3.RIGHT)
	_material.albedo_color = Color(COLOR.r * light, COLOR.g * light, COLOR.b * light)


## From the gun's height down (or up) to the target's middle, in step with the way flown.
func height_on_way(place: Vector2) -> float:
	var flown := _start.distance_to(place)
	var left := place.distance_to(projectile.target.global_position) if is_instance_valid(projectile.target) else 0.0
	return lerpf(_start_height, _end_height, flown / maxf(flown + left, 1.0))


## The shot is over.
func land() -> void:
	_flash_left = FLASH_SECONDS
	_bolt.mesh = _flash_mesh
	_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD


## False when the flash is over.
func fade(delta: float) -> bool:
	_flash_left -= delta
	var share := clampf(1.0 - _flash_left / FLASH_SECONDS, 0.0, 1.0)
	_bolt.scale = Vector3.ONE * FLASH_SIZE * lerpf(0.35, 1.0, sqrt(share))
	_material.albedo_color.a = (1.0 - share) * 0.8
	return _flash_left > 0.0

class_name UnitEffects
extends Node3D
## The Hunter's running skills on his 3D model; rings and icons are SkillEffects. Child of a
## UnitModel, so it is hidden with it. Reads only Unit.skill_effect_left.
##
##   Sprint   a fading streak of light behind him
##   Breaker  blades and crystals blaze orange until the strike is used
##   Frenzy   a pulsing red edge, plus the red ring on the ground
##   Plunder  blue crystals circling him
##   Strike   a thin arc of light behind the blade, from the side it comes from
##   Phase    a pale edge, plus the see-through pattern (unit.gdshader) and the pale ring

const EDGE_COLOR := Color(0.78, 0.8, 0.95, 0.5)
const STREAK_COLOR := Color(1.0, 0.22, 0.16)
const STREAK_SECONDS := 0.4
const STREAK_WIDTH := 0.55
const STREAK_HEIGHT := 0.75
const BREAKER_COLOR := Color(1.0, 0.5, 0.1)
const CRYSTAL_COLOR := Color(0.45, 0.88, 1.0)
const CRYSTAL_COUNT := 4
const CRYSTAL_ORBIT := 1.0
const SLASH_COLOR := Color(1.0, 0.3, 0.34, 0.75)
## When the blade cuts, as shares of the attack animation (art/blender/hunters.py), and how long
## the arc stays behind it.
const SLASH_START := 0.33
const SLASH_END := 0.52
const SLASH_TAIL := 0.2
## The arc in cells and radians: 0 = straight ahead, minus = the side the blade comes from.
const SLASH_ANGLES := Vector2(-1.75, 0.95)
const SLASH_RADII := Vector2(1.1, 1.85)
const SLASH_HEIGHTS := Vector2(1.5, 0.95)
const SLASH_STEPS := 14

var unit: Unit
var view: ModelView

var _time := 0.0
var _streak: MeshInstance3D
## x, y, z = place, w = age in seconds; newest last.
var _path := PackedVector4Array()
var _crystals: Array[MeshInstance3D] = []
var _slash: MeshInstance3D
var _slash_left := false
var _slash_seconds := 1.0
## Share of the attack animation that has passed; above 1 = no strike.
var _slash_time := 2.0


func setup(p_unit: Unit, p_view: ModelView) -> void:
	unit = p_unit
	view = p_view


func running(skill: int) -> bool:
	return unit.skill_effect_left(skill) > 0.0


func follow(delta: float) -> void:
	_time += delta
	var pulse := 0.5 + 0.5 * sin(_time * 9.0)
	var charge := Color(0.0, 0.0, 0.0, 0.0)
	if running(HunterSkills.Index.BREAKER):
		charge = Color(BREAKER_COLOR, 0.7 + 0.3 * pulse)
	view.set_shader_value(&"charge", charge)
	var edge := EDGE_COLOR
	if running(HunterSkills.Index.FRENZY):
		edge = Color(SkillEffects.FRENZY_COLOR, 1.1 + 0.9 * pulse)
	elif running(HunterSkills.Index.PHASE):
		edge = Color(SkillEffects.PHASE_COLOR, 0.9 + 0.5 * pulse)
	view.set_shader_value(&"edge", edge)
	_follow_streak(delta, running(HunterSkills.Index.SPRINT))
	_follow_crystals(running(HunterSkills.Index.PLUNDER))
	_follow_slash(delta)


## A strike with the left or right blade begins; its animation takes `seconds`.
func slash(left: bool, seconds: float) -> void:
	_slash_left = left
	_slash_seconds = maxf(seconds, 0.05)
	_slash_time = 0.0


func is_slashing() -> bool:
	return _slash != null and _slash.visible


func is_streaking() -> bool:
	return _path.size() > 1


func crystal_count() -> int:
	return _crystals.filter(func(c: MeshInstance3D) -> bool: return c.visible).size()


## A flat ribbon along the last places of the Hunter, fading with age.
func _follow_streak(delta: float, on: bool) -> void:
	if not on and _path.is_empty():
		return
	var kept := PackedVector4Array()
	for point in _path:
		if point.w + delta < STREAK_SECONDS:
			kept.append(Vector4(point.x, point.y, point.z, point.w + delta))
	_path = kept
	if on:
		var here := global_position + Vector3(0.0, STREAK_HEIGHT, 0.0)
		if not _path.is_empty():
			var last := _path[-1]
			var step := here.distance_to(Vector3(last.x, last.y, last.z))
			if step * ModelView.CELL > Unit.SNAP_DISTANCE:
				_path.clear()
			elif step < 0.02:
				_path.remove_at(_path.size() - 1)
		_path.append(Vector4(here.x, here.y, here.z, 0.0))
	if _streak == null:
		_streak = MeshInstance3D.new()
		_streak.mesh = ImmediateMesh.new()
		_streak.material_override = EnergyBeam.glow_material(Color.WHITE)
		_streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_streak.top_level = true
		add_child(_streak)
		_streak.global_transform = Transform3D.IDENTITY
	var mesh := _streak.mesh as ImmediateMesh
	mesh.clear_surfaces()
	if _path.size() < 2:
		return
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in _path.size():
		var point := Vector3(_path[i].x, _path[i].y, _path[i].z)
		var before := _path[maxi(i - 1, 0)]
		var after := _path[mini(i + 1, _path.size() - 1)]
		var way := Vector2(after.x - before.x, after.z - before.z).normalized()
		var fresh := 1.0 - _path[i].w / STREAK_SECONDS
		var side := Vector3(-way.y, 0.0, way.x) * STREAK_WIDTH * (0.3 + 0.7 * fresh)
		mesh.surface_set_color(Color(STREAK_COLOR, fresh * 0.6))
		mesh.surface_add_vertex(point - side)
		mesh.surface_set_color(Color(STREAK_COLOR, fresh * 0.6))
		mesh.surface_add_vertex(point + side)
	mesh.surface_end()


func _follow_crystals(on: bool) -> void:
	if on and _crystals.is_empty():
		var shape := SphereMesh.new()
		shape.radius = 0.1
		shape.height = 0.34
		shape.radial_segments = 4
		shape.rings = 1
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = CRYSTAL_COLOR
		for i in CRYSTAL_COUNT:
			var crystal := MeshInstance3D.new()
			crystal.mesh = shape
			crystal.material_override = material
			crystal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(crystal)
			_crystals.append(crystal)
	for i in _crystals.size():
		_crystals[i].visible = on
		var angle := _time * 2.4 + TAU * i / _crystals.size()
		_crystals[i].position = Vector3(cos(angle), 1.1 + 0.18 * sin(_time * 3.0 + i * 1.7), sin(angle)) * Vector3(CRYSTAL_ORBIT, 1.0, CRYSTAL_ORBIT)


## A crescent in front of him that follows the cutting blade and thins out behind it.
func _follow_slash(delta: float) -> void:
	_slash_time += delta / _slash_seconds
	var cutting := _slash_time > SLASH_START and _slash_time < SLASH_END + SLASH_TAIL
	if _slash != null:
		_slash.visible = cutting
	if not cutting:
		return
	if _slash == null:
		_slash = MeshInstance3D.new()
		_slash.mesh = ImmediateMesh.new()
		var material := EnergyBeam.glow_material(Color.WHITE)
		material.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
		_slash.material_override = material
		_slash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.add_child(_slash)
	var head := smoothstep(SLASH_START, SLASH_END, _slash_time)
	var tail := smoothstep(SLASH_START, SLASH_END, _slash_time - SLASH_TAIL)
	var color := BREAKER_COLOR if running(HunterSkills.Index.BREAKER) else SLASH_COLOR
	var mesh := _slash.mesh as ImmediateMesh
	mesh.clear_surfaces()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in SLASH_STEPS + 1:
		var fresh := float(i) / SLASH_STEPS
		var share := lerpf(tail, head, fresh)
		var angle := lerpf(SLASH_ANGLES.x, SLASH_ANGLES.y, share) * (-1.0 if _slash_left else 1.0)
		var way := Vector3(sin(angle), 0.0, cos(angle))
		var height := Vector3(0.0, lerpf(SLASH_HEIGHTS.x, SLASH_HEIGHTS.y, share), 0.0)
		mesh.surface_set_color(Color(color, 0.0))
		mesh.surface_add_vertex(way * lerpf(SLASH_RADII.y, SLASH_RADII.x, fresh) + height)
		mesh.surface_set_color(Color(color, SLASH_COLOR.a * fresh))
		mesh.surface_add_vertex(way * SLASH_RADII.y + height)
	mesh.surface_end()

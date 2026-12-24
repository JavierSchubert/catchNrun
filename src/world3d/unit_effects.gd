class_name UnitEffects
extends Node3D
## The Hunter's running skills on his 3D model (2D: SkillEffects). Child of a UnitModel, so it is
## hidden with it. Reads only Unit.skill_effect_left.
##
##   Sprint   a fading streak of light behind him
##   Breaker  blades and crystals blaze orange until the strike is used
##   Frenzy   a pulsing red edge, plus the red ring on the ground
##   Plunder  blue crystals circling him
##   Phase    a pale edge, plus the see-through pattern (unit.gdshader) and the pale ring

const EDGE_COLOR := Color(0.78, 0.8, 0.95, 0.5)
const STREAK_COLOR := Color(1.0, 0.22, 0.16)
const STREAK_SECONDS := 0.4
const STREAK_WIDTH := 0.55
const STREAK_HEIGHT := 0.75
const CRYSTAL_ORBIT := 1.0
## The rings on the ground must reach out from under the model.
const RING_SCALE := 2.0

var unit: Unit
var view: ModelView

var _time := 0.0
var _streak: MeshInstance3D
## x, y, z = place, w = age in seconds; newest last.
var _path := PackedVector4Array()
var _crystals: Array[MeshInstance3D] = []


func setup(p_unit: Unit, p_view: ModelView) -> void:
	unit = p_unit
	view = p_view
	for kind in [SkillEffects.Kind.SPRINT, SkillEffects.Kind.PLUNDER]:
		var layer := _flat_layer(kind)
		if layer != null:
			layer.visibility_layer = WorldView.ART_LAYER
	for kind in [SkillEffects.Kind.FRENZY, SkillEffects.Kind.PHASE]:
		var ring := _flat_layer(kind)
		if ring != null:
			ring.scale = Vector2.ONE * RING_SCALE


func release() -> void:
	for kind in [SkillEffects.Kind.FRENZY, SkillEffects.Kind.PHASE]:
		var ring := _flat_layer(kind)
		if ring != null:
			ring.scale = Vector2.ONE


func _flat_layer(kind: SkillEffects.Kind) -> Node2D:
	return unit.get_node_or_null("SkillEffects/Layer%s" % SkillEffects.Kind.keys()[kind].capitalize()) as Node2D


func running(skill: int) -> bool:
	return unit.skill_effect_left(skill) > 0.0


func follow(delta: float) -> void:
	_time += delta
	var pulse := 0.5 + 0.5 * sin(_time * 9.0)
	var charge := Color(0.0, 0.0, 0.0, 0.0)
	if running(HunterSkills.Index.BREAKER):
		charge = Color(HunterWeapon.GLOW_COLOR, 0.7 + 0.3 * pulse)
	view.set_shader_value(&"charge", charge)
	var edge := EDGE_COLOR
	if running(HunterSkills.Index.FRENZY):
		edge = Color(SkillEffects.FRENZY_COLOR, 1.1 + 0.9 * pulse)
	elif running(HunterSkills.Index.PHASE):
		edge = Color(SkillEffects.PHASE_COLOR, 0.9 + 0.5 * pulse)
	view.set_shader_value(&"edge", edge)
	_follow_streak(delta, running(HunterSkills.Index.SPRINT))
	_follow_crystals(running(HunterSkills.Index.PLUNDER))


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
		_streak.material_override = ShotModel.glow_material(Color.WHITE)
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
		material.albedo_color = SkillEffects.PLUNDER_COLOR
		for i in SkillEffects.SPARK_COUNT:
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

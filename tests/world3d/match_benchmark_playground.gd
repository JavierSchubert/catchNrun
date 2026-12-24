extends Node3D
## Speed check for the 3D models: a full match (1 Hunter, 7 Runners, 60 structures, whole map),
## every model animated. Four views run one after the other, then a table stays on screen.
##   godot --path . res://tests/world3d/match_benchmark_playground.tscn
## Options after `--`: --seconds=6 per view, --shot=PATH saves a picture per view and quits.

const STRUCTURES := {&"wall": 24, &"tower": 14, &"crystal_mine": 12, &"heal_tower": 6, &"research_center": 4}
const HUNTERS: Array[StringName] = [&"hunter_guardian", &"hunter_specter", &"hunter_archon", &"hunter_phaseblade", &"hunter_conduit"]
const RUNNERS: Array[StringName] = [&"runner_core", &"runner_arc", &"runner_shield", &"runner_orbit", &"runner_spire"]
const BUSY := {&"tower": &"fire", &"crystal_mine": &"income", &"heal_tower": &"heal", &"research_center": &"working"}
const PITCH := deg_to_rad(58.0)
const VIEWS: Array[Dictionary] = [
	{"name": "Base, normal zoom", "cells": 30.0, "shadows": true},
	{"name": "Base, normal zoom, no shadows", "cells": 30.0, "shadows": false},
	{"name": "Far zoom", "cells": 60.0, "shadows": true},
	{"name": "Far zoom, no shadows", "cells": 60.0, "shadows": false},
]

var _camera := Camera3D.new()
var _sun := DirectionalLight3D.new()
var _label := Label.new()
var _center := Vector3.ZERO
var _seconds := 6.0
var _shot := ""
var _view := -1
var _time := 0.0
var _last_usec := 0
## Sum of the CPU milliseconds per frame (animation, scripts, preparing the drawing).
var _cpu := 0.0
var _frames: PackedFloat32Array = []
var _lines: PackedStringArray = []
var _busy: Array[ModelView] = []


func _ready() -> void:
	for option in OS.get_cmdline_user_args():
		if option.begins_with("--seconds="):
			_seconds = float(option.get_slice("=", 1))
		elif option.begins_with("--shot="):
			_shot = option.get_slice("=", 1)
	get_viewport().msaa_3d = Viewport.MSAA_4X
	var started := Time.get_ticks_msec()
	_build_world()
	_build_match()
	_lines.append("Models ready after %.1f s" % ((Time.get_ticks_msec() - started) / 1000.0))
	var layer := CanvasLayer.new()
	add_child(layer)
	_label.position = Vector2(24, 20)
	_label.add_theme_font_size_override("font_size", 26)
	_label.add_theme_constant_override("outline_size", 10)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	layer.add_child(_label)
	_next_view()


func _build_world() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("0a0a10")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("8fa3c8")
	environment.ambient_light_energy = 0.75
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	_sun.rotation_degrees = Vector3(-52, -38, 0)
	_sun.light_color = Color("ffe9cf")
	_sun.light_energy = 1.5
	## One shadow picture for the whole view: four (the default) would draw everything four times.
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(_sun)
	_camera.fov = 30.0
	add_child(_camera)
	_camera.make_current()
	add_child(ModelView.create(&"caldera_map"))


func _build_match() -> void:
	## The game's own 2D map tells where the plateaus are.
	var map := (load("res://assets/maps/volcano_map/volcano_map.tscn") as PackedScene).instantiate() as VolcanoMap
	map.position = Vector2(-2304, -1536)
	map.visible = false
	add_child(map)
	var polygon := map.plateau_polygons()[1]
	var area := Rect2(polygon[0], Vector2.ZERO)
	for point in polygon:
		area = area.expand(point)
	_center = ModelView.to_world(area.get_center(), ModelView.PLATEAU_HEIGHT)
	var spots: Array[Vector2] = []
	var step := ModelView.CELL * 2.2
	for y in range(int(area.size.y / step) + 1):
		for x in range(int(area.size.x / step) + 1):
			spots.append(area.position + Vector2(x, y) * step)
	var left := spots.filter(func(p: Vector2) -> bool: return Geometry2D.is_point_in_polygon(p, polygon))
	## What does not fit on the plateau stands in rows in front of it.
	var row := 0
	while left.size() < 70:
		left.append(Vector2(area.position.x + (row % 10) * step, area.end.y + 160.0 + floorf(row / 10.0) * step))
		row += 1
	var index := 0
	for kind: StringName in STRUCTURES:
		for i: int in STRUCTURES[kind]:
			var spot: Vector2 = left[(index * 7) % 60]
			var view := _place(kind, spot, _height(polygon, spot))
			view.set_tier(1 + i % ModelView.tier_count(kind))
			if BUSY.has(kind) and i % 2 == 0:
				_busy.append(view)
				view.play(BUSY[kind])
			index += 1
	_place(HUNTERS[0], left[60], _height(polygon, left[60])).play(&"sprint")
	for i in 7:
		var view := _place(RUNNERS[i % 5], left[61 + i], _height(polygon, left[61 + i]))
		view.rotation.y = i
		view.play(&"move" if i % 2 == 0 else &"build")
	_place(&"item_shop", map.shop_position(), 0.0)


func _height(polygon: PackedVector2Array, spot: Vector2) -> float:
	return ModelView.PLATEAU_HEIGHT if Geometry2D.is_point_in_polygon(spot, polygon) else 0.0


func _place(kind: StringName, spot: Vector2, height: float) -> ModelView:
	var view := ModelView.create(kind)
	view.position = ModelView.to_world(spot, height)
	add_child(view)
	view.play(&"idle")
	return view


func _process(_delta: float) -> void:
	if _view >= VIEWS.size():
		return
	## Real time: the engine caps `delta` at slow frame rates.
	var now := Time.get_ticks_usec()
	var delta := (now - _last_usec) / 1.0e6
	_last_usec = now
	_time += delta
	for view in _busy:
		if view.current_animation() == &"":
			view.play(BUSY[view.model])
	var cells: float = VIEWS[_view].cells
	var size := get_viewport().get_visible_rect().size
	var distance := cells / (2.0 * tan(deg_to_rad(_camera.fov) / 2.0) * size.x / size.y)
	var target := _center + Vector3(sin(_time * 0.8) * 3.0, 0, 2.0 + cos(_time * 0.8) * 1.5)
	_camera.look_at_from_position(target + Vector3(0, sin(PITCH), cos(PITCH)) * distance, target)
	## The first second of each view still loads shaders.
	if _time > 1.0:
		_frames.append(delta)
		_cpu += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	_label.text = "%s\n%s ...  %d fps" % ["\n".join(_lines), VIEWS[_view].name, Engine.get_frames_per_second()]
	if _time > _seconds + 1.0:
		_finish_view()


func _finish_view() -> void:
	var total := 0.0
	for frame in _frames:
		total += frame
	_frames.sort()
	var slow := _frames[int(_frames.size() * 0.99) - 1] if _frames.size() > 1 else 0.0
	var line := "%s: %.0f fps, slowest 1%% %.0f ms, CPU %.1f ms, %d k triangles, %d draw calls" % [
		VIEWS[_view].name, _frames.size() / maxf(total, 0.001), slow * 1000.0, _cpu / maxi(_frames.size(), 1),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
	]
	_lines.append(line)
	print(line)
	if not _shot.is_empty() and DisplayServer.get_name() != "headless":
		get_viewport().get_texture().get_image().save_png("%s%d.png" % [_shot, _view])
	_next_view()


func _next_view() -> void:
	_view += 1
	_time = 0.0
	_last_usec = Time.get_ticks_usec()
	_cpu = 0.0
	_frames.clear()
	if _view < VIEWS.size():
		_sun.shadow_enabled = VIEWS[_view].shadows
		_sun.directional_shadow_max_distance = VIEWS[_view].cells * 2.4
		return
	var size := DisplayServer.window_get_size()
	_lines.append("%s, %d x %d, texture memory %d MB" % [RenderingServer.get_video_adapter_name(), size.x, size.y,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576])
	_label.text = "Done\n" + "\n".join(_lines)
	print(_lines[-1])
	if not _shot.is_empty():
		get_tree().quit()

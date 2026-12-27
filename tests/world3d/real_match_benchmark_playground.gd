extends Node
## Speed check of a whole match: rules, vision, HUD and the 3D view together, with a large base
## (match_benchmark_playground only draws models). Prints frame rate and where the time goes.
##   godot --path . res://tests/world3d/real_match_benchmark_playground.tscn
## Options after `--`: --seconds=8, --structures=60, --quality=high|medium|low, --shot=PATH,
## --scripts lists what every script costs per frame and per physics tick,
## --no-draw measures only the game code (no picture is drawn),
## --off=NAME,... leaves parts out to see their share: hud, models, fog, picture, sun, map,
## msaa, animation, material.

const KEYS: Array[String] = ["wall", "wall", "wall", "tower", "tower", "heal_tower", "wall", "tower"]

var _seconds := 8.0
var _structures := 60
var _shot := ""
var _off: PackedStringArray = []
var _draw := true
var _scripts := false


func _ready() -> void:
	SettingsManager.graphics = ViewQuality.Setting.HIGH
	for option in OS.get_cmdline_user_args():
		var value := option.get_slice("=", 1)
		if option == "--no-draw":
			_draw = false
		elif option == "--scripts":
			_scripts = true
		elif option.begins_with("--seconds="):
			_seconds = float(value)
		elif option.begins_with("--structures="):
			_structures = int(value)
		elif option.begins_with("--shot="):
			_shot = value
		elif option.begins_with("--off="):
			_off = value.split(",")
		elif option.begins_with("--quality="):
			SettingsManager.graphics = ViewQuality.SETTING_NAMES.find(value.capitalize())
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	GameManager.prepare_sandbox(SandboxScenarios.FREE)
	GameManager.players[1].crystals = 1.0e9
	GameManager.players[1].minerals = 1.0e6
	GameManager.debug_instant_build = true
	var game := (load("res://game/match/match.tscn") as PackedScene).instantiate()
	add_child(game)
	RenderingServer.render_loop_enabled = false
	await _frames(10)
	var runner := SelectionQueries.unit_for_peer(get_tree(), 1)
	print("%d structures" % _build(game.get_node("ConstructionManager"), runner.global_position))
	await _frames(20)
	_leave_out(game)
	RenderingServer.render_loop_enabled = _draw
	await _frames(10)
	await _measure()
	if _scripts:
		_measure_scripts()
	if not _shot.is_empty():
		get_viewport().get_texture().get_image().save_png(_shot)
	get_tree().quit()


func _build(construction: ConstructionManager, around: Vector2) -> int:
	var placed := 0
	for i in 2000:
		if placed >= _structures:
			break
		var key := KEYS[placed % KEYS.size()]
		var spot := around + Vector2.from_angle(i * 2.4) * (120.0 + 14.0 * sqrt(i) * 3.0)
		var cell := construction.grid.snap_anchor_cell(spot, ConstructionManager.def_for(key).footprint)
		if construction.place_now(1, key, cell) == ConstructionManager.PlaceResult.PLACED:
			placed += 1
	return placed


func _leave_out(game: Node) -> void:
	for part in _off:
		match part:
			"hud":
				game.get_node("HUD").free()
			"models":
				game.get_node("MatchView3D/EntityModels").free()
			"fog":
				VisionSystem.find_in(get_tree()).set_fog_enabled(false)
			"picture":
				(game.get_node("MatchView3D/WorldPicture") as SubViewport).render_target_update_mode = SubViewport.UPDATE_DISABLED
			"sun":
				game.find_children("*", "DirectionalLight3D", true, false)[0].shadow_enabled = false
			"msaa":
				get_viewport().msaa_3d = Viewport.MSAA_DISABLED
			"msaa4":
				get_viewport().msaa_3d = Viewport.MSAA_2X
			"lod":
				get_viewport().mesh_lod_threshold = 4.0
			"animation":
				for player: AnimationPlayer in game.find_children("*", "AnimationPlayer", true, false):
					player.queue_free()
			"material":
				for mesh: MeshInstance3D in game.find_children("*", "MeshInstance3D", true, false):
					mesh.material_override = StandardMaterial3D.new()
			"map":
				game.get_node("MatchView3D").get_child(2).visible = false


func _measure() -> void:
	var frames := 0
	var process := 0.0
	var physics := 0.0
	var draw := 0.0
	var root := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(root, true)
	var start := Time.get_ticks_usec()
	while Time.get_ticks_usec() - start < _seconds * 1.0e6:
		await get_tree().process_frame
		frames += 1
		process += Performance.get_monitor(Performance.TIME_PROCESS)
		physics += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
		draw += RenderingServer.viewport_get_measured_render_time_cpu(root) + RenderingServer.get_frame_setup_time_cpu()
	var seconds := (Time.get_ticks_usec() - start) / 1.0e6
	print("%.1f fps = %.1f ms per frame; process %.2f ms, one physics tick %.2f ms, preparing the drawing %.2f ms; %d k triangles, %d draw calls  [off: %s]" % [
		frames / seconds, seconds / frames * 1000.0, process / frames * 1000.0, physics / frames * 1000.0, draw / frames,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), ",".join(_off)])


## Calls every script's frame functions a few times by hand and prints the most expensive ones.
func _measure_scripts() -> void:
	const CALLS := 20
	for method: StringName in [&"_process", &"_physics_process"]:
		var cost := {}
		var count := {}
		for node in get_tree().root.find_children("*", "", true, false):
			var script := node.get_script() as Script
			if script == null or node == self or not node.has_method(method) \
					or not (node.is_processing() if method == &"_process" else node.is_physics_processing()):
				continue
			var start := Time.get_ticks_usec()
			for i in CALLS:
				node.call(method, 1.0 / 60.0)
			var file := script.resource_path.get_file()
			cost[file] = float(cost.get(file, 0.0)) + (Time.get_ticks_usec() - start) / 1000.0 / CALLS
			count[file] = int(count.get(file, 0)) + 1
		var files := cost.keys()
		files.sort_custom(func(a: String, b: String) -> bool: return cost[a] > cost[b])
		print("%s:" % method)
		for file: String in files.slice(0, 14):
			print("  %6.3f ms  %s x%d" % [cost[file], file, count[file]])


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame

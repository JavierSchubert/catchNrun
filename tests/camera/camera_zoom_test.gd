extends Node
## Mouse-wheel zoom of the match camera (2026-12-02): 10 % per notch between 0.5 (far out)
## and 1.5 (close), anchored at the cursor (the world point under it stays under it), easing
## to the target, and the camera's bounds clamp still applies.
##   godot --headless --path . res://tests/camera/camera_zoom_test.tscn

const CAMERA_SCRIPT := preload("res://game/camera/match_camera.gd")

var _failures: PackedStringArray = PackedStringArray()


func _ready() -> void:
	GameManager.prepare_game_test()
	var camera := Camera2D.new()
	camera.set_script(CAMERA_SCRIPT)
	add_child(camera)
	await get_tree().process_frame
	_near(camera.zoom_min, 0.5, "zoom out down to 0.5")
	_near(camera.zoom_max, 1.5, "zoom in up to 1.5")

	camera.zoom_smoothing = 0.0
	camera.zoom_factor = 1.0
	camera.zoom_by_wheel(0, Vector2.ZERO)
	camera.global_position = Vector2.ZERO
	var view := get_viewport().get_visible_rect().size
	var cursor := view * 0.5 + Vector2(300.0, -200.0)
	var world_before: Vector2 = camera.global_position + (cursor - view * 0.5) / camera.zoom_factor
	camera.zoom_by_wheel(1, cursor)
	_near(camera.zoom_factor, 1.1, "one notch up zooms in by 10 %")
	var world_after: Vector2 = camera.global_position + (cursor - view * 0.5) / camera.zoom_factor
	_check(world_after.distance_to(world_before) < 0.5, "the point under the cursor stays put (%s -> %s)" % [world_before, world_after])
	camera.zoom_by_wheel(-2, cursor)
	_near(camera.zoom_factor, 1.1 / 1.21, "two notches down zoom out again")
	for i in 30:
		camera.zoom_by_wheel(-1, cursor)
	_near(camera.zoom_factor, 0.5, "zooming out stops at zoom_min")
	for i in 30:
		camera.zoom_by_wheel(1, cursor)
	_near(camera.zoom_factor, 1.5, "zooming in stops at zoom_max")
	_check(PlateauMap.world_bounds().has_point(camera.global_position), "the camera stays over the map")

	## Easing: the target jumps, the zoom follows over a few frames.
	camera.zoom_smoothing = 14.0
	camera.zoom_by_wheel(-5, view * 0.5)
	var target: float = camera.zoom_target()
	_check(camera.zoom_factor > target, "with smoothing the zoom does not jump")
	for i in 60:
		camera._ease_zoom(1.0 / 60.0)
	_near(camera.zoom_factor, target, "after a second the zoom has eased to its target")

	## A zoom set from outside (editor / scripts) sticks: the easing does not undo it.
	camera.zoom_factor = 0.7
	for i in 30:
		camera._ease_zoom(1.0 / 60.0)
	_near(camera.zoom_factor, 0.7, "an externally set zoom is kept")

	if _failures.is_empty():
		print("PASS: camera zoom")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _near(actual: float, expected: float, message: String) -> void:
	if absf(actual - expected) > 0.002:
		_failures.append("%s (got %s, expected %s)" % [message, actual, expected])

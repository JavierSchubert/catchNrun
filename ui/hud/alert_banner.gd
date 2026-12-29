class_name AlertBanner
extends Button
## One-line warning below the objective ("Your Wall is under attack"). A click moves the camera to
## the place. Fades by itself; a new warning replaces the old one.

const HOLD_SECONDS := 4.0
const FADE_SECONDS := 0.6
const DANGER := Color(0.75, 0.16, 0.12, 0.94)
const NEWS := Color(0.14, 0.2, 0.3, 0.94)

var _place := Vector2.INF
var _tween: Tween


func _init() -> void:
	name = "AlertBanner"
	visible = false
	focus_mode = FOCUS_NONE
	add_theme_font_size_override("font_size", 19)
	pressed.connect(_look)


## `place` = Vector2.INF: nothing to look at.
func warn(message: String, place := Vector2.INF, danger := true) -> void:
	_place = place
	text = message if place == Vector2.INF else "%s  ·  click to look" % message
	mouse_filter = MOUSE_FILTER_IGNORE if place == Vector2.INF else MOUSE_FILTER_STOP
	for state: String in ["normal", "hover", "pressed"]:
		var box := StyleBoxFlat.new()
		box.bg_color = DANGER if danger else NEWS
		if state == "hover":
			box.bg_color = box.bg_color.lightened(0.12)
		box.set_corner_radius_all(8)
		box.content_margin_left = 20.0
		box.content_margin_right = 20.0
		box.content_margin_top = 7.0
		box.content_margin_bottom = 7.0
		add_theme_stylebox_override(state, box)
	reset_size()
	visible = true
	modulate.a = 1.0
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_interval(HOLD_SECONDS)
	_tween.tween_property(self, "modulate:a", 0.0, FADE_SECONDS)
	_tween.tween_callback(hide)


func _look() -> void:
	var camera := get_viewport().get_camera_2d()
	if camera != null and camera.has_method("center_on") and _place != Vector2.INF:
		camera.call("center_on", _place)
	hide()

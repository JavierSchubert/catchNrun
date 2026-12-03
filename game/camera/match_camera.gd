extends Camera2D
## Free match camera. Edge scrolling moves the view.
## Middle-mouse drag pans until the button is released.
## F tap centers on the local player's own unit (never on a foreign selection); holding F
## follows the local unit every frame (edge scroll and MMB drag are suspended while following). Release leaves the camera where it is (WP-20 C).
## Dead local players keep this camera as observers.
##
## Bound padding lets the view scroll a bit past the map edge so map corners are never
## glued to screen corners — units at the map edge stay inset and readable.
## Mouse wheel zooms between zoom_min (far out) and zoom_max (close) towards the cursor: the
## world point under the mouse stays where it is. Wheel over UI (scroll lists) never zooms,
## because the camera only reads unhandled wheel events.

## How close the cursor must be to a viewport edge (screen px) to start edge-scroll.
## Smaller = trigger zone nearer the screen edge.
@export var edge_margin := 48.0
## Edge-scroll velocity in world units per second.
@export var camera_speed := 1600.0
@export var bounds := Unit.MAP_BOUNDS
## How far the map edge sits inside the viewport when the camera is fully scrolled.
## This value is in screen pixels and remains consistent at every zoom level.
## Larger = more empty space beyond the map, units stay farther from screen corners.
@export var bound_padding := 360.0
## Setting it from outside (editor, tests, scripts) also moves the wheel-zoom target, so the
## easing never pulls the camera back to an old zoom.
@export_range(0.25, 8.0, 0.05) var zoom_factor := 1.0:
	set(value):
		zoom_factor = maxf(value, 0.01)
		zoom = Vector2.ONE * zoom_factor
		if not _easing:
			_zoom_target = zoom_factor
@export_group("Wheel zoom")
## Smallest zoom (furthest out): a whole plateau with its surroundings.
@export var zoom_min := 0.5
@export var zoom_max := 1.5
## Each wheel notch multiplies / divides the zoom by this factor (1.1 = 10 %).
@export var zoom_step := 1.1
## How fast the zoom eases to its target (per second); 0 = jump at once.
@export var zoom_smoothing := 14.0
@export_group("")

var _zoom_target := 1.0
## True while _set_zoom_anchored eases towards _zoom_target (keeps the target).
var _easing := false
## Screen position the current zoom is anchored to (the cursor of the last wheel notch).
var _zoom_anchor_screen := Vector2.ZERO
var _follow_peer_id := -1
var _mmb_dragging := false
var _mmb_last_screen := Vector2.ZERO
## True while F is held and a local living unit exists (WP-20 C).
var _f_following := false


func _ready() -> void:
	zoom = Vector2.ONE * zoom_factor
	_zoom_target = zoom_factor
	enabled = LaunchOptions.bot_role.is_empty() and DisplayServer.get_name() != "headless"
	if enabled:
		make_current()
	_follow_peer_id = GameManager.local_peer_id()
	GameManager.players_changed.connect(_on_roster_changed)
	GameManager.phase_changed.connect(func(_phase: GameManager.Phase) -> void: _on_roster_changed())
	## Initial center only — kills / roster updates must not yank a free camera back.
	_snap_to_local_unit()


func _unhandled_input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if (event as InputEventKey).physical_keycode == KEY_F:
			## F: tap = center on own unit, hold = follow (see _process). Never while typing.
			## C is NOT a camera key (it is the Crystal Mine build / upgrade hotkey only).
			if _text_input_focused():
				return
			if _local_unit() == null:
				return
			_snap_to_local_unit()
			_f_following = true
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		var wheel := event as InputEventMouseButton
		var notches := 0
		if wheel.button_index == MOUSE_BUTTON_WHEEL_UP:
			notches = 1
		elif wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			notches = -1
		if notches != 0:
			zoom_by_wheel(notches, wheel.position)
			get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	## MMB pan uses _input so drag keeps working across the whole window (including UI edges).
	if not enabled:
		return
	if event is InputEventMouseButton:
		var click := event as InputEventMouseButton
		if click.button_index != MOUSE_BUTTON_MIDDLE:
			return
		if click.pressed:
			_mmb_dragging = true
			_mmb_last_screen = click.position
		else:
			_mmb_dragging = false
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion and _mmb_dragging:
		var motion := event as InputEventMouseMotion
		var delta_screen := motion.position - _mmb_last_screen
		_mmb_last_screen = motion.position
		## Holding F locks the view on the local unit — no MMB pan while following.
		if _f_following:
			get_viewport().set_input_as_handled()
			return
		var zoom_x := maxf(absf(zoom.x), 0.001)
		var zoom_y := maxf(absf(zoom.y), 0.001)
		## Drag the map with the cursor (camera moves opposite to mouse delta).
		global_position -= Vector2(delta_screen.x / zoom_x, delta_screen.y / zoom_y)
		_clamp_to_bounds()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not enabled:
		return
	_ease_zoom(delta)
	if _update_follow():
		return
	if _mmb_dragging:
		return
	var direction := _edge_direction()
	if direction != Vector2.ZERO:
		global_position += direction * camera_speed * delta
		_clamp_to_bounds()


## F-hold follow: re-centers on the local unit while F stays pressed. Returns true while
## following so _process skips edge scroll. Stops on release, typing, or no living unit.
func _update_follow() -> bool:
	if not _f_following:
		return false
	if not Input.is_physical_key_pressed(KEY_F) or _text_input_focused():
		_f_following = false
		return false
	if _local_unit() == null:
		_f_following = false
		return false
	_snap_to_local_unit()
	return true


func _text_input_focused() -> bool:
	var viewport := get_viewport()
	if viewport == null:
		return false
	var focus := viewport.gui_get_focus_owner()
	return focus is LineEdit or focus is TextEdit


## Wheel: `notches` > 0 zooms in, < 0 out, anchored at `screen_position` (the cursor).
func zoom_by_wheel(notches: int, screen_position: Vector2) -> void:
	var step := maxf(zoom_step, 1.0001)
	_zoom_target = clampf(_zoom_target * pow(step, float(notches)), zoom_min, zoom_max)
	_zoom_anchor_screen = screen_position
	if zoom_smoothing <= 0.0:
		_set_zoom_anchored(_zoom_target)


func zoom_target() -> float:
	return _zoom_target


func _ease_zoom(delta: float) -> void:
	if is_equal_approx(zoom_factor, _zoom_target):
		return
	var weight := 1.0
	if zoom_smoothing > 0.0:
		weight = 1.0 - exp(-zoom_smoothing * delta)
	var next := lerpf(zoom_factor, _zoom_target, weight)
	if absf(next - _zoom_target) < 0.001:
		next = _zoom_target
	_set_zoom_anchored(next)


## Changes the zoom while the world point under the anchor (cursor) stays under it.
func _set_zoom_anchored(next_zoom: float) -> void:
	var viewport := get_viewport()
	var half := viewport.get_visible_rect().size * 0.5 if viewport != null else Vector2.ZERO
	var offset := _zoom_anchor_screen - half
	var world_under := global_position + offset / zoom_factor
	_easing = true
	zoom_factor = next_zoom
	_easing = false
	global_position = world_under - offset / zoom_factor
	_clamp_to_bounds()


func center_on(world_pos: Vector2) -> void:
	global_position = world_pos
	_clamp_to_bounds()


func _edge_direction() -> Vector2:
	var viewport := get_viewport()
	if viewport == null:
		return Vector2.ZERO
	var size := viewport.get_visible_rect().size
	var mouse := viewport.get_mouse_position()
	# Ignore when the cursor is outside the window.
	if mouse.x < 0.0 or mouse.y < 0.0 or mouse.x > size.x or mouse.y > size.y:
		return Vector2.ZERO
	# Settings dock, minimap, sandbox bar, etc. — no edge scroll while over UI.
	if viewport.gui_get_hovered_control() != null:
		return Vector2.ZERO

	var margin := maxf(edge_margin, 0.0)
	var direction := Vector2.ZERO
	if mouse.x <= margin:
		direction.x -= 1.0
	elif mouse.x >= size.x - margin:
		direction.x += 1.0
	if mouse.y <= margin:
		direction.y -= 1.0
	elif mouse.y >= size.y - margin:
		direction.y += 1.0
	return direction.normalized()


func _on_roster_changed() -> void:
	## Keep tracking who we are; never auto-recenter on eliminations or roster noise.
	## Explicit recenter: F key, minimap click, or the initial _ready snap.
	_follow_peer_id = GameManager.local_peer_id()


func _snap_to_local_unit() -> void:
	var unit := _local_unit()
	if unit == null:
		return
	global_position = unit.global_position
	_clamp_to_bounds()


func _local_unit() -> Node2D:
	## Own player only — never the currently selected foreign entity.
	var id := GameManager.local_peer_id()
	for node in get_tree().get_nodes_in_group("units"):
		if node is Unit and (node as Unit).peer_id == id:
			var unit := node as Unit
			if not unit.is_alive():
				return null
			return unit
		if node.name == str(id) and node is Node2D:
			if node.has_method("is_alive") and not bool(node.call("is_alive")):
				return null
			return node as Node2D
	return null

func _clamp_to_bounds() -> void:
	var viewport := get_viewport()
	if viewport == null:
		return

	var viewport_size := viewport.get_visible_rect().size
	var zoom_x := absf(zoom.x)
	var zoom_y := absf(zoom.y)
	if zoom_x <= 0.001 or zoom_y <= 0.001:
		return

	var half_view := Vector2(viewport_size.x / zoom_x, viewport_size.y / zoom_y) * 0.5
	var pad := maxf(bound_padding, 0.0)
	var pad_world := Vector2(pad / zoom_x, pad / zoom_y)

	# Allow the view to cross the map edge, but keep the edge inset by bound_padding
	# on screen. If the view is wider than the map, center it on the map.
	var min_center := bounds.position + half_view - pad_world
	var max_center := bounds.end - half_view + pad_world

	if min_center.x > max_center.x:
		global_position.x = bounds.get_center().x
	else:
		global_position.x = clampf(global_position.x, min_center.x, max_center.x)
	if min_center.y > max_center.y:
		global_position.y = bounds.get_center().y
	else:
		global_position.y = clampf(global_position.y, min_center.y, max_center.y)

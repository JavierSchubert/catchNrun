extends Control
class_name SettingsMenu
## Top-right settings gear that toggles the audio overlay.
## Kept clear of the bottom-right Runner build/manage panel.

const SETTINGS_SCENE := "res://ui/widgets/settings_menu/settings_menu.tscn"

## Gear dock offsets (anchored top-right). Other top-right chrome (sandbox Tests / Stats /
## SandboxControls) must stay clear of this rect — read the constants below, never copy them.
const DOCK_OFFSET_LEFT := -88.0
const DOCK_OFFSET_TOP := 12.0
const DOCK_OFFSET_RIGHT := -16.0
const DOCK_OFFSET_BOTTOM := 92.0
## Gap kept between the gear dock and anything placed to its left.
const DOCK_GAP := 12.0
## Right-edge offset for PRESET_TOP_RIGHT panels that sit LEFT of the gear:
## -(88 + 12) = -100. Used as `offset_right`, so a panel never covers the gear, expanded
## or collapsed (WP-20 A).
const DOCK_RESERVED_RIGHT := DOCK_OFFSET_LEFT - DOCK_GAP
## Gap between the gear's left edge and the audio overlay that opens beside it (WP-20 B).
const OVERLAY_GAP := 8.0
## Screen margin the audio overlay is clamped into.
const OVERLAY_SCREEN_MARGIN := 16.0
## The overlay opens left of the gear, exactly where the sandbox Tests panel / SandboxControls
## sit (sandbox CanvasLayer 100). It lives on its own CanvasLayer above that, so it is always
## drawn on top and receives its clicks first.
const OVERLAY_CANVAS_LAYER := 110

@onready var settings: AnimatedButton = %settings
@onready var audio_overlay: Control = %audio_overlay
@onready var _button_dock: Control = $ButtonDock

var _open := false


static func attach(parent: Node) -> SettingsMenu:
	var menu := (load(SETTINGS_SCENE) as PackedScene).instantiate() as SettingsMenu
	parent.add_child(menu)
	return menu


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dock_top_right()
	_lift_overlay_above_sandbox()
	settings.activated.connect(_on_settings_activated)
	audio_overlay.visible = false
	_open = false


func _lift_overlay_above_sandbox() -> void:
	if audio_overlay == null or audio_overlay.get_parent() is CanvasLayer:
		return
	var layer := CanvasLayer.new()
	layer.name = "AudioOverlayLayer"
	layer.layer = OVERLAY_CANVAS_LAYER
	add_child(layer)
	audio_overlay.get_parent().remove_child(audio_overlay)
	layer.add_child(audio_overlay)


## Force top-right even if a stale .tscn still had mid-right anchors.
func _dock_top_right() -> void:
	if _button_dock == null:
		return
	_button_dock.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_button_dock.anchor_left = 1.0
	_button_dock.anchor_top = 0.0
	_button_dock.anchor_right = 1.0
	_button_dock.anchor_bottom = 0.0
	_button_dock.offset_left = DOCK_OFFSET_LEFT
	_button_dock.offset_top = DOCK_OFFSET_TOP
	_button_dock.offset_right = DOCK_OFFSET_RIGHT
	_button_dock.offset_bottom = DOCK_OFFSET_BOTTOM
	_button_dock.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_button_dock.grow_vertical = Control.GROW_DIRECTION_BEGIN


func _on_settings_activated(_sender: AnimatedButton) -> void:
	_open = not _open
	audio_overlay.visible = _open
	if _open:
		call_deferred("_place_overlay")


func _place_overlay() -> void:
	if not is_instance_valid(audio_overlay) or not audio_overlay.visible:
		return
	var btn_rect := settings.get_global_rect()
	var overlay_size := audio_overlay.get_combined_minimum_size()
	if overlay_size == Vector2.ZERO:
		overlay_size = audio_overlay.size
	if btn_rect.size == Vector2.ZERO or overlay_size == Vector2.ZERO:
		call_deferred("_place_overlay")
		return
	var screen := get_viewport_rect().size
	var margin := OVERLAY_SCREEN_MARGIN
	## Open to the LEFT of the gear, top-aligned with it (WP-20 B), then clamp into the screen.
	var overlay_x := btn_rect.position.x - overlay_size.x - OVERLAY_GAP
	var overlay_y := btn_rect.position.y
	overlay_x = clampf(overlay_x, margin, maxf(margin, screen.x - margin - overlay_size.x))
	overlay_y = clampf(overlay_y, margin, maxf(margin, screen.y - margin - overlay_size.y))
	audio_overlay.global_position = Vector2(overlay_x, overlay_y)


func _input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var mouse := get_global_mouse_position()
		if audio_overlay.get_global_rect().has_point(mouse):
			return
		if settings.get_global_rect().has_point(mouse):
			return
		_open = false
		audio_overlay.visible = false

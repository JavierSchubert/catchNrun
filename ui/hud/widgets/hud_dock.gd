extends RefCounted
## Left HUD dock shared by the Item Shop and the Research panel (WP-41, docs/ui_audio.README.md).
## Like the League of Legends shop: a slim column on the left screen edge, between the top
## status line and the match timer / minimap, with no full-screen dim, so the world stays
## visible and clickable. Only one dock is open at a time.
##
## No class_name on purpose: the panels preload this script, so they do not depend on the
## global class cache.

const GROUP := "hud_dock"
const LEFT := 16.0
## With the debug sandbox chrome (left column x 16–476 on CanvasLayer 100, ui_audio.README.md
## §6) the dock moves right of it, so the god-mode panels never cover it.
const SANDBOX_LEFT := 488.0
const WIDTH := 360.0
## Below the phase status line (HUD STATUS_TOP 72 + STATUS_HEIGHT 56) plus a gap.
const TOP := 136.0
## Above the match timer: margin 16 + minimap 146 + gap 12 + timer 36 + gap 12.
const BOTTOM_INSET := 222.0


## Group of the sandbox chrome column (game/sandbox/sandbox_layout.gd GROUP).
const SANDBOX_LAYOUT_GROUP := "sandbox_layout"


## Left edge of the dock: the HUD margin, or right of the sandbox chrome while it is visible.
static func left_edge(context: Node) -> float:
	if context == null or not context.is_inside_tree():
		return LEFT
	for node in context.get_tree().get_nodes_in_group(SANDBOX_LAYOUT_GROUP):
		if node is CanvasItem and (node as CanvasItem).is_visible_in_tree():
			return SANDBOX_LEFT
	return LEFT


## Anchors `frame` as the left dock column (top / bottom follow the screen height). Called
## again on every open, so the sandbox shift follows the chrome being shown or hidden.
static func apply_layout(frame: Control) -> void:
	if frame == null:
		return
	var left := left_edge(frame)
	frame.anchor_left = 0.0
	frame.anchor_right = 0.0
	frame.anchor_top = 0.0
	frame.anchor_bottom = 1.0
	frame.offset_left = left
	frame.offset_right = left + WIDTH
	frame.offset_top = TOP
	frame.offset_bottom = -BOTTOM_INSET


## Closes every other open dock, so the shop and the research panel never stack.
static func close_others(keep: Node) -> void:
	if keep == null or not keep.is_inside_tree():
		return
	for node in keep.get_tree().get_nodes_in_group(GROUP):
		if node != keep and node.has_method("close_dock"):
			node.call("close_dock")


## True when the mouse press lands on `frame` (the visible dock column).
static func press_inside(frame: Control, event: InputEventMouseButton) -> bool:
	if frame == null or not frame.is_visible_in_tree():
		return false
	var local := frame.make_input_local(event) as InputEventMouseButton
	return Rect2(Vector2.ZERO, frame.size).has_point(local.position)


## Left / right mouse press (the clicks that can open, close or command).
static func is_command_press(event: InputEvent) -> bool:
	if not event is InputEventMouseButton:
		return false
	var click := event as InputEventMouseButton
	return click.pressed and (click.button_index == MOUSE_BUTTON_LEFT or click.button_index == MOUSE_BUTTON_RIGHT)

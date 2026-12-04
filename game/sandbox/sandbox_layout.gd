extends RefCounted
## Placement of the god-mode chrome: the single tabbed panel built by
## `game/sandbox/sandbox_panel.gd`. The start-menu `SandboxControls` (match HUD) dock into that
## panel's Sandbox tab (SANDBOX_PAGE_GROUP); only without the god-mode panel (a release build
## started without --sandbox) do they use a slot of their own copy of this layout.
## Loaded with `preload` (no class_name), so it needs no global-class cache refresh.
##
## The position lives in the scene `game/sandbox/sandbox_layout.tscn`, so it can be moved by
## hand in the editor: one slot ("GodMode", a MarginContainer) in the "LeftColumn" VBox flush
## with the left screen edge. The yellow "EditorOutline" boxes are editor-only helpers; they are
## removed at runtime. Units are logical pixels of the 1920x1080 base viewport.

enum Slot { GOD_MODE }

const SCENE := preload("res://game/sandbox/sandbox_layout.tscn")
## Node name of each slot inside sandbox_layout.tscn (searched recursively).
const SLOT_NODES := {
	Slot.GOD_MODE: "GodMode",
}
const EDITOR_HELPER := "EditorOutline"
## Group of the layout instance owned by the god-mode panel (autoload).
const GROUP := "sandbox_layout"
## Group of the god-mode panel's Sandbox tab page; SandboxControls dock into it.
const SANDBOX_PAGE_GROUP := "god_mode_sandbox_page"

## Panel width inside the column (the All values tab widens it, see sandbox_panel.gd).
const COLUMN_WIDTH := 460.0


## A fresh layout instance with the editor-only helpers stripped.
static func instantiate() -> Control:
	var layout := SCENE.instantiate() as Control
	for helper in layout.find_children(EDITOR_HELPER, "", true, false):
		helper.get_parent().remove_child(helper)
		helper.free()
	return layout


## The slot node for `slot` in `layout`, or null when the scene no longer has it.
static func slot_node(layout: Node, slot: Slot) -> Control:
	if layout == null:
		return null
	return layout.find_child(SLOT_NODES[slot], true, false) as Control


## Adds `control` into its slot. Without that slot it goes onto the layout root, top-left.
static func place(control: Control, layout: Control, slot: Slot) -> void:
	var target: Control = slot_node(layout, slot)
	if target == null:
		target = layout
	if control.get_parent() != null:
		control.reparent(target, false)
	else:
		target.add_child(control)

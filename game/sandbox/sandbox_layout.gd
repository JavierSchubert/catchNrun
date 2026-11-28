extends RefCounted
## Placement of the god-mode (sandbox / debug) chrome: the debug panels built by
## `game/sandbox/sandbox_panel.gd` and the start-menu `SandboxControls` in the match HUD.
## Loaded with `preload` (no class_name), so it needs no global-class cache refresh.
##
## The positions live in the scene `game/sandbox/sandbox_layout.tscn`, so they can be moved by
## hand in the editor. Every slot (Controls, Stack, Stats, Tests) is a MarginContainer; the
## real panel is added into it at runtime. By default all slots sit in one VBox ("LeftColumn")
## flush with the left screen edge, so minimizing / expanding a panel moves the ones below it.
## Drag the column to move everything, reorder its children to change the order, or move a
## slot out of the column (and give it anchors / offsets) to place that panel on its own.
## The yellow "EditorOutline" boxes are editor-only helpers; they are removed at runtime.
## Units are logical pixels of the 1920x1080 base viewport (`canvas_items` stretch).

enum Slot { STACK, TESTS, STATS, CONTROLS }

const SCENE := preload("res://game/sandbox/sandbox_layout.tscn")
## Node name of each slot inside sandbox_layout.tscn (searched recursively).
const SLOT_NODES := {
	Slot.STACK: "Stack",
	Slot.TESTS: "Tests",
	Slot.STATS: "Stats",
	Slot.CONTROLS: "Controls",
}
const EDITOR_HELPER := "EditorOutline"
## Group of the layout instance owned by the sandbox debug panel (autoload).
const GROUP := "sandbox_layout"

## Panel width inside the column.
const COLUMN_WIDTH := 260.0
## Separation of the action bar -> log VBox inside the Stack slot.
const STACK_SEPARATION := 8.0
## Width of a minimized stack panel (action bar / log).
const COLLAPSED_WIDTH := 200.0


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

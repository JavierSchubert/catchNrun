extends RefCounted
## Shared geometry for the god-mode (sandbox / debug) chrome: the debug panels built by
## `game/sandbox/sandbox_panel.gd` and the start-menu `SandboxControls` in the match HUD.
## Loaded with `preload` (no class_name), so it needs no global-class cache refresh.
##
## Everything sits in the LEFT half of the screen and clear of the real HUD. Units are logical
## pixels of the 1920x1080 base viewport (`canvas_items` stretch, so 1280x720 and 1600x900
## windows lay out identically). Checked offline by tools/test/test_sandbox_left_half.py.
##
## * Column A (STACK + TESTS), anchored top-left at x = COLUMN_A_LEFT: action bar + game log
##   stack from the top, Tests below it. It stays left of the HUD status band (which starts at
##   hud.gd RESOURCE_CLEARANCE = 280) and above the match timer / minimap (bottom-left,
##   timer top at H - 210).
## * Column B (STATS + CONTROLS), right of column A, starting below the HUD status (y 72.., up to
##   4 lines = 168): Stats on top, SandboxControls below. It ends far above the bottom-center
##   selection strip and stays left of the screen center line.

enum Slot { STACK, TESTS, STATS, CONTROLS }

const GAP := 12.0

## Column A (anchored top-left).
const COLUMN_A_LEFT := 16.0
const COLUMN_WIDTH := 260.0
const COLUMN_A_TOP := 12.0

## Column B (anchored top-left), right of column A.
const COLUMN_B_LEFT := COLUMN_A_LEFT + COLUMN_WIDTH + GAP
## HUD status: hud.gd STATUS_TOP 72 + up to 4 lines of 24 px = 168, + GAP.
const COLUMN_B_TOP := 180.0
const DOCK_WIDTH := 260.0
const STATS_WIDTH := 270.0

## Expanded footprints (measured min sizes in brackets). The offsets reserve these heights;
## more content only grows away from the neighbours (see `apply`).
const ACTION_BAR_HEIGHT := 220.0 # [214]
const LOG_HEIGHT := 360.0 # [350 with the 2-character sandbox roster]
const TESTS_HEIGHT := 90.0 # [85]
const STATS_HEIGHT := 250.0 # [242]
const CONTROLS_HEIGHT := 180.0 # [178]
## Separation of the column-A VBox (action bar -> log).
const STACK_SEPARATION := 8.0
## Width of a minimized stack panel (action bar / log).
const COLLAPSED_WIDTH := 200.0

## Tests sit below the expanded stack (action bar + separation + log) in column A.
const TESTS_TOP := COLUMN_A_TOP + ACTION_BAR_HEIGHT + STACK_SEPARATION + LOG_HEIGHT + GAP
## SandboxControls sit below Stats in column B.
const CONTROLS_TOP := COLUMN_B_TOP + STATS_HEIGHT + GAP


## Anchors + offsets for `slot`: [anchor_left, anchor_top, anchor_right, anchor_bottom,
## offset_left, offset_top, offset_right, offset_bottom]. All slots are anchored top-left.
static func slot_rect(slot: Slot) -> Array[float]:
	match slot:
		Slot.STACK:
			return [0.0, 0.0, 0.0, 0.0,
				COLUMN_A_LEFT, COLUMN_A_TOP, COLUMN_A_LEFT + COLUMN_WIDTH, COLUMN_A_TOP]
		Slot.TESTS:
			return [0.0, 0.0, 0.0, 0.0,
				COLUMN_A_LEFT, TESTS_TOP, COLUMN_A_LEFT + COLUMN_WIDTH, TESTS_TOP + TESTS_HEIGHT]
		Slot.STATS:
			return [0.0, 0.0, 0.0, 0.0,
				COLUMN_B_LEFT, COLUMN_B_TOP, COLUMN_B_LEFT + STATS_WIDTH, COLUMN_B_TOP + STATS_HEIGHT]
		Slot.CONTROLS:
			return [0.0, 0.0, 0.0, 0.0,
				COLUMN_B_LEFT, CONTROLS_TOP, COLUMN_B_LEFT + DOCK_WIDTH, CONTROLS_TOP + CONTROLS_HEIGHT]
	return [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]


## Places `control` in `slot`. Overflow grows right / down (away from the screen's left / top
## edges); no slot is anchored to the right or bottom any more.
static func apply(control: Control, slot: Slot) -> void:
	var r := slot_rect(slot)
	control.anchor_left = r[0]
	control.anchor_top = r[1]
	control.anchor_right = r[2]
	control.anchor_bottom = r[3]
	control.offset_left = r[4]
	control.offset_top = r[5]
	control.offset_right = r[6]
	control.offset_bottom = r[7]
	control.grow_horizontal = Control.GROW_DIRECTION_END
	control.grow_vertical = Control.GROW_DIRECTION_END

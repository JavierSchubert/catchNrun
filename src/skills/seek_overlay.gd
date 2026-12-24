class_name SeekOverlay
extends Node2D
## Local-only Seek presentation for the casting Hunter (WP-43), child of the local Hunter unit
## but top level, so it draws in world coordinates:
##   - while aiming: a dashed ring of the reveal radius under the cursor
##   - while a reveal runs: a soft ring around the revealed area, fading out at the end
## Above the fog (WorldFogOverlay z 10) like the click markers, below floating numbers (20).

const Z_INDEX := 12
const AIM_COLOR := Color(0.55, 0.85, 1.0, 0.85)
const REVEAL_COLOR := Color(0.35, 0.7, 1.0, 0.7)
const REVEAL_FILL := Color(0.35, 0.7, 1.0, 0.06)
## The last seconds of a reveal fade the ring out.
const FADE_SECONDS := 1.0


func _ready() -> void:
	top_level = true
	visibility_layer = WorldView.WORLD_LAYER
	z_index = Z_INDEX
	global_position = Vector2.ZERO


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if SeekPresentation.reveal_visible_for_local_peer():
		var fade := clampf(SeekPresentation.active_left / FADE_SECONDS, 0.0, 1.0)
		draw_circle(SeekPresentation.reveal_center, SeekPresentation.reveal_radius,
			Color(REVEAL_FILL, REVEAL_FILL.a * fade))
		draw_arc(SeekPresentation.reveal_center, SeekPresentation.reveal_radius, 0.0, TAU, 96,
			Color(REVEAL_COLOR, REVEAL_COLOR.a * fade), 3.0, true)
	if SeekPresentation.aiming and SeekPresentation.aim_radius > 0.0:
		_dashed_ring(WorldView.mouse(self), SeekPresentation.aim_radius, AIM_COLOR)


func _dashed_ring(center: Vector2, radius: float, color: Color) -> void:
	var dashes := 48
	for i in dashes:
		if i % 2 == 1:
			continue
		var from := TAU * float(i) / float(dashes)
		var to := TAU * float(i + 1) / float(dashes)
		draw_arc(center, radius, from, to, 6, color, 2.5, true)
	draw_circle(center, 4.0, color)

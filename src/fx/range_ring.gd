class_name RangeRing
extends Node2D
## Effect-radius circle (Heal Tower heal_radius) shown while the structure is selected, and
## drawn by BuildGhost while one is being placed. Pure presentation; centred on its parent.
## With a `source` Heal Tower it also marks the heal focus Wall (dashed line + ring).

const HEAL_FILL := Color(0.35, 0.95, 0.55, 0.08)
const HEAL_BORDER := Color(0.45, 1.0, 0.6, 0.75)
const FOCUS_COLOR := Color(0.55, 1.0, 0.65, 0.95)
const BORDER_WIDTH := 2.0
const POINTS := 96
const FOCUS_RING_RADIUS := 22.0

var radius := 0.0:
	set(value):
		radius = maxf(value, 0.0)
		queue_redraw()
## Heal Tower whose focus Wall is marked; null = radius only.
var source: Building = null

var _focus_local := Vector2.ZERO
var _has_focus := false


func _ready() -> void:
	z_index = 2 ## above the ground and the structure art, below units' HUD bits


func _process(_delta: float) -> void:
	if not visible:
		return
	## The focus is replicated state; redraw only when it moves / appears / disappears.
	var focus := source.heal_focus() if source != null and is_instance_valid(source) else null
	var has := focus != null
	var local := to_local(focus.global_position) if has else Vector2.ZERO
	if has != _has_focus or (has and not local.is_equal_approx(_focus_local)):
		_has_focus = has
		_focus_local = local
		queue_redraw()


func has_focus_marker() -> bool:
	return _has_focus


func _draw() -> void:
	draw_ring(self, Vector2.ZERO, radius)
	if _has_focus:
		draw_dashed_line(Vector2.ZERO, _focus_local, FOCUS_COLOR, 2.0, 10.0)
		draw_arc(_focus_local, FOCUS_RING_RADIUS, 0.0, TAU, 40, FOCUS_COLOR, 2.5, true)


## Shared with BuildGhost so the placement preview and the selected structure look the same.
static func draw_ring(canvas: CanvasItem, center: Vector2, ring_radius: float) -> void:
	if ring_radius <= 0.0:
		return
	canvas.draw_circle(center, ring_radius, HEAL_FILL)
	canvas.draw_arc(center, ring_radius, 0.0, TAU, POINTS, HEAL_BORDER, BORDER_WIDTH, true)

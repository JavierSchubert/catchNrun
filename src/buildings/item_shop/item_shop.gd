class_name ItemShop
extends StaticBody2D
## Neutral central shop. Clickable for both roles; not attackable / not Runner-built.
## Footprint is 3x3 build cells (ConstructionManager.CELL_SIZE).

const FOOTPRINT := Vector2i(3, 3)
## Largest gap (px) between a unit's body and the footprint at which the unit can trade.
## Measured edge to edge (in_reach), so every side AND every corner of the shop works, however
## big the unit is.
const CAST_RANGE := 90.0
## Clicks this close (px) around the footprint still mean the shop.
const CLICK_MARGIN := 12.0
## WP-39 sanctuary: inside this radius around the shop centre the Hunter regenerates
## RoleConfig.sanctuary_regen_multiplier × faster while out of combat, and nothing can be
## built. 300 px keeps it off the cliff band / plateau 4 rim north of ShopSpot (≈ 270 / 335 px).
const SANCTUARY_RADIUS := 300.0
const SANCTUARY_FILL := Color(0.45, 0.9, 1.0, 0.07)
const SANCTUARY_EDGE := Color(0.55, 0.95, 1.0, 0.45)

var grid: BuildGrid
var anchor_cell := Vector2i.ZERO

var _selection_circle: SelectionCircle
var _selection_hovered := false
var _selection_selected := false

@onready var collision_shape: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	collision_layer = PhysicsLayers.WORLD | PhysicsLayers.BUILDING
	collision_mask = 0
	add_to_group("item_shop")
	add_to_group("clickable")
	if grid != null:
		global_position = grid.footprint_center(anchor_cell, FOOTPRINT)
	_apply_visual()
	_ensure_selection_circle()
	refresh_selection_visual()


func is_alive() -> bool:
	return true


func is_attackable() -> bool:
	return false


func is_clickable() -> bool:
	return true


func is_player_character() -> bool:
	return false


func selection_hit_radius() -> float:
	var cell := ConstructionManager.CELL_SIZE
	return maxf(FOOTPRINT.x, FOOTPRINT.y) * cell * 0.5


func set_selection_hover(active: bool) -> void:
	_selection_hovered = active
	refresh_selection_visual()


func set_selection_selected(active: bool) -> void:
	_selection_selected = active
	refresh_selection_visual()


func refresh_selection_visual() -> void:
	_ensure_selection_circle()
	if _selection_circle == null:
		return
	_selection_circle.configure(selection_hit_radius(), SelectionCircle.COLOR_RUNNER_TEAM)
	_selection_circle.set_hover(_selection_hovered and not _selection_selected)
	_selection_circle.set_selected(_selection_selected)


func world_rect() -> Rect2:
	var cell := ConstructionManager.CELL_SIZE
	var size := Vector2(FOOTPRINT) * cell
	return Rect2(global_position - size * 0.5, size)


## True when `world_pos` lies inside the sanctuary of any Item Shop in `tree`.
static func sanctuary_contains(tree: SceneTree, world_pos: Vector2) -> bool:
	for zone in sanctuary_zones(tree):
		if world_pos.distance_to(zone.position) <= zone.size.x:
			return true
	return false


## Sanctuary circles of every Item Shop as Rect2(centre, Vector2(radius, radius)).
static func sanctuary_zones(tree: SceneTree) -> Array[Rect2]:
	var zones: Array[Rect2] = []
	if tree == null:
		return zones
	for node in tree.get_nodes_in_group("item_shop"):
		var shop := node as Node2D
		if shop != null and shop.is_inside_tree():
			zones.append(Rect2(shop.global_position, Vector2(SANCTUARY_RADIUS, SANCTUARY_RADIUS)))
	return zones


## Ground ring of the sanctuary (drawn under the shop and the units).
func _draw() -> void:
	draw_circle(Vector2.ZERO, SANCTUARY_RADIUS, SANCTUARY_FILL)
	draw_arc(Vector2.ZERO, SANCTUARY_RADIUS, 0.0, TAU, 96, SANCTUARY_EDGE, 3.0, true)


## True when a click at `world_pos` means the shop: its square footprint plus a small margin.
func is_hit(world_pos: Vector2) -> bool:
	return world_rect().grow(CLICK_MARGIN).has_point(world_pos)


## True when a unit with `body_radius` at `point` can trade: the gap between its body and the
## footprint is at most CAST_RANGE (docs/controls.README.md §1.5.1).
func in_reach(point: Vector2, body_radius: float, slack := 0.0) -> bool:
	return BuildOrder.gap_to_rect(point, body_radius, world_rect()) <= CAST_RANGE + slack


## Where a unit walks to trade: next to the footprint on its own side, well inside the reach.
func approach_point(point: Vector2, body_radius: float) -> Vector2:
	return BuildOrder.approach_point(point, body_radius, world_rect())


## Distance from the shop centre that is in reach on every side for a unit of any size.
static func interaction_reach() -> float:
	var cell := ConstructionManager.CELL_SIZE
	var half := maxf(FOOTPRINT.x, FOOTPRINT.y) * cell * 0.5
	return half + CAST_RANGE


func _apply_visual() -> void:
	var cell := ConstructionManager.CELL_SIZE
	var pixel_size := Vector2(FOOTPRINT) * cell
	if collision_shape != null:
		var rect := RectangleShape2D.new()
		rect.size = pixel_size
		collision_shape.shape = rect


func _ensure_selection_circle() -> void:
	if _selection_circle != null and is_instance_valid(_selection_circle):
		return
	_selection_circle = SelectionCircle.new()
	_selection_circle.name = "SelectionCircle"
	add_child(_selection_circle)

class_name EntityModel
extends Node3D
## The 3D model of one unit or structure of the match. Follows its 2D node and only reads it:
## place, state -> animation, visibility, and the 2D name and bars placed above the model.
## UnitModel and StructureModel add what is special to them.

## Space (game px) between the top of the model and the lowest bar.
const CHROME_GAP := 6.0
## Part of the model's box that reacts to the mouse (blades and corners do not).
const PICK_WIDTH := 0.72
const PICK_HEIGHT := 0.92
## How fast a model gets darker or brighter when the fog around it changes (per second).
const LIGHT_SPEED := 6.0

var entity: Node2D
var view: ModelView
## Height of the model (cells) as shown.
var top := 1.0
## Share of the model's width that reacts to the mouse.
var pick_width := PICK_WIDTH
## All StructureModels of the match (filled by EntityModels): what a beam may run to.
var structures: Array = []

var _light := 1.0
var _applied_tint := Color(0, 0, 0, 0)
## A one-shot animation runs until this time runs out; then the base animation comes back.
var _busy := 0.0
## Name label and bars of the 2D node -> their place there.
var _chrome := {}
var _chrome_bottom := -INF


func setup(p_entity: Node2D, model_name: StringName, size := 1.0) -> void:
	adopt(p_entity, ModelView.create(model_name), size)


func adopt(p_entity: Node2D, p_view: ModelView, size: float) -> void:
	entity = p_entity
	view = p_view
	view.scale = Vector3.ONE * size
	view.drive_by_hand()
	add_child(view)
	top = view.box().end.y * size
	for child in entity.get_children():
		if child is Control:
			_chrome[child] = (child as Control).position
			_chrome_bottom = maxf(_chrome_bottom, (child as Control).position.y + (child as Control).size.y * (child as Control).scale.y)
			child.top_level = true
			child.visibility_layer = WorldView.CHROME_LAYER


## Every frame. `on_screen`: the model may be visible to the camera.
func follow(delta: float, on_screen: bool) -> void:
	_busy = maxf(_busy - delta, 0.0)
	view.set_animated(visible and on_screen)
	view.advance(delta)


## Models at rest are refreshed less often (EntityModels.CALM_SECONDS).
func is_calm() -> bool:
	return false


## Before another model takes over the same 2D node: its name and bars go back to their place.
func release_chrome() -> void:
	for control: Control in _chrome:
		control.position = _chrome[control]
	_chrome.clear()


func play_once(animation: StringName, speed := 1.0) -> void:
	if not visible:
		return
	view.play(animation, speed, true)
	_busy = view.length_of(animation) / maxf(speed, 0.01)


func place_at(place: Vector2) -> void:
	position = ModelView.to_world(place, WorldView.height_at(place))


## `wanted` 1 = fully lit, less in the fog. `tint` alpha below 1 = see-through (units only).
func shade(wanted: float, tint: Color, delta: float) -> void:
	_light = move_toward(_light, wanted, LIGHT_SPEED * delta)
	var result := Color(tint.r * _light, tint.g * _light, tint.b * _light, tint.a)
	if not result.is_equal_approx(_applied_tint):
		_applied_tint = result
		view.set_shader_value(&"tint", result)


## Puts name and bars above the model. They stay ordinary 2D nodes of the match, drawn on the
## screen instead of on the ground.
func place_chrome(viewport: Viewport, camera: Camera2D) -> void:
	if not visible or not _has_chrome():
		return
	var head := _head_on_canvas(viewport, camera)
	for control: Control in _chrome:
		var home: Vector2 = _chrome[control]
		control.position = head + Vector2(home.x, home.y - _chrome_bottom - CHROME_GAP)


func _has_chrome() -> bool:
	for control: Control in _chrome:
		if control.visible:
			return true
	return false


func _head_on_canvas(viewport: Viewport, camera: Camera2D) -> Vector2:
	return on_canvas(viewport, camera, Vector2(position.x, position.z) * ModelView.CELL, position.y + top)


## Canvas position (of the 2D camera) that shows up on the screen where a place in the 3D world is.
static func on_canvas(viewport: Viewport, camera: Camera2D, place: Vector2, height: float) -> Vector2:
	var screen := WorldView.project(place, height, viewport.get_visible_rect().size, camera.global_position, camera.zoom.x)
	return viewport.canvas_transform.affine_inverse() * screen


## Distance along the mouse ray to the clickable part of the model, INF when it misses.
func hit_distance(from: Vector3, direction: Vector3) -> float:
	var half := _pick_half_width()
	var box := AABB(position - Vector3(half, 0.0, half), Vector3(half * 2.0, top * PICK_HEIGHT, half * 2.0))
	var hit: Variant = box.intersects_ray(from, direction)
	return from.distance_to(hit) if hit != null else INF


func _pick_half_width() -> float:
	var size := view.box().size * view.scale.x
	return minf(size.x, size.z) * 0.5 * pick_width

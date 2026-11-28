class_name UnitMovement
extends Node
## Applies either a direct direction or a path order. The match host is the only peer that calls apply().
## A new move order replaces the current path. The final destination is kept, so NavGrid can
## re-path an active order from the current position when structures change (WP-19).

var speed := 220.0
var intent := Vector2.ZERO

var _follow := PathFollow.new()
var _has_order := false
var _destination := Vector2.ZERO


func has_order() -> bool:
	return _has_order


## Destination of the current (or last) move order.
func destination() -> Vector2:
	return _destination


## Waypoints of the current order (read-only copy, for tests and debug drawing).
func path_points() -> PackedVector2Array:
	return _follow.points.duplicate()


func order_move(from: Vector2, to: Vector2) -> void:
	_destination = to
	_follow.set_path(NavigationPaths.to_point(from, to))
	_has_order = true
	intent = Vector2.ZERO


## Recomputes the path of an active order from `from` to the stored destination.
func repath(from: Vector2) -> void:
	if not _has_order:
		return
	order_move(from, _destination)


func clear_order() -> void:
	_follow.set_path(PackedVector2Array())
	_has_order = false
	intent = Vector2.ZERO


func apply(body: CharacterBody2D) -> void:
	if _has_order:
		intent = _follow.direction(body.global_position)
		if _follow.finished():
			_has_order = false
			intent = Vector2.ZERO
	body.velocity = intent.limit_length(1.0) * speed
	body.move_and_slide()

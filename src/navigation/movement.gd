class_name UnitMovement
extends Node
## Applies either a direct direction or a path order. The match host is the only peer that calls apply().
## A new move order replaces the current path. A body that gets stuck (a Wall went up in its way)
## looks for a new way by itself and gives up after a few tries.

## Asking again for the same goal keeps the way for this long: callers may ask every frame.
const KEEP_SECONDS := 0.25
const SAME_GOAL := 4.0
## Slower than this share of the wanted speed counts as stuck.
const STUCK_SPEED := 0.3
const STUCK_SECONDS := 0.25
const STUCK_TRIES := 4
const NO_GOAL := Vector2.INF

var speed := 220.0
var intent := Vector2.ZERO
## Where the last order leads; NO_GOAL after clear_order().
var goal := NO_GOAL

var _follow := PathFollow.new()
var _has_order := false
var _age := 0.0
var _stuck := 0.0
var _tries := 0


func has_order() -> bool:
	return _has_order


## The order to `to` has ended: arrived, or as close as the body can get.
func is_done_with(to: Vector2) -> bool:
	return not _has_order and goal != NO_GOAL and goal.distance_to(to) <= SAME_GOAL


## Destination of the current (or last) move order.
func order_move(from: Vector2, to: Vector2) -> void:
	var same := goal != NO_GOAL and goal.distance_to(to) <= SAME_GOAL
	if same and _age < KEEP_SECONDS and (_has_order or _tries >= STUCK_TRIES or _ends_near(from)):
		return
	if not same:
		_tries = 0
		_stuck = 0.0
	goal = to
	_find_way(from)


func clear_order() -> void:
	_follow.set_path(PackedVector2Array())
	_has_order = false
	goal = NO_GOAL
	_tries = 0
	_stuck = 0.0
	intent = Vector2.ZERO


func apply(body: CharacterBody2D) -> void:
	var delta := get_physics_process_delta_time()
	_age += delta
	if _has_order:
		intent = _follow.direction(body.global_position)
		if _follow.finished():
			_has_order = false
			intent = Vector2.ZERO
	var before := body.global_position
	body.velocity = intent.limit_length(1.0) * speed
	body.move_and_slide()
	if _has_order:
		_watch_progress(body, before.distance_to(body.global_position), delta)


func _find_way(from: Vector2) -> void:
	var body := get_parent() as Node2D
	var radius := float(body.call("_body_radius")) if body != null and body.has_method("_body_radius") else 0.0
	_follow.set_path(NavigationPaths.to_point(from, goal, body, radius))
	_has_order = true
	_age = 0.0
	intent = Vector2.ZERO


func _ends_near(from: Vector2) -> bool:
	return not _follow.points.is_empty() and from.distance_to(_follow.points[-1]) <= PathFollow.ARRIVE_DISTANCE * 2.0


func _watch_progress(body: Node2D, moved: float, delta: float) -> void:
	if moved >= speed * delta * STUCK_SPEED:
		_stuck = 0.0
		_tries = 0
		return
	_stuck += delta
	if _stuck < STUCK_SECONDS:
		return
	_stuck = 0.0
	_tries += 1
	if _tries >= STUCK_TRIES:
		_has_order = false
		_age = 0.0
		intent = Vector2.ZERO
	else:
		_find_way(body.global_position)

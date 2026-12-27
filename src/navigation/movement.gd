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
## Even a short hop takes this long.
const MIN_JUMP_SECONDS := 0.3

## Host: a jump over a cliff has started.
signal jumped(from: Vector2, to: Vector2, seconds: float)

var speed := 220.0
var intent := Vector2.ZERO
## Where the last order leads; NO_GOAL after clear_order().
var goal := NO_GOAL

var _follow := PathFollow.new()
var _has_order := false
var _age := 0.0
var _stuck := 0.0
var _tries := 0
## Per point of the way: 1 = reached by a jump.
var _jumps := PackedByteArray()
## Pixels per second over a cliff; 0 = needs the ramps (RoleConfig.cliff_jump_speed).
var jump_speed := 0.0
## Seconds from one take-off to the next (RoleConfig.cliff_jump_cooldown).
var jump_cooldown := 0.0
## Host: seconds until the next jump is ready.
var jump_cooldown_left := 0.0
var _jump_from := Vector2.ZERO
var _jump_to := Vector2.ZERO
var _jump_seconds := 0.0
var _jump_time := 0.0
var _jumping := false


## In the air over a cliff. The jump always ends at its landing point; orders given meanwhile
## start from there.
func is_jumping() -> bool:
	return _jumping


func _physics_process(delta: float) -> void:
	jump_cooldown_left = maxf(jump_cooldown_left - delta, 0.0)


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
	if _jumping:
		_fly(body, delta)
		return
	if _has_order:
		intent = _follow.direction(body.global_position)
		if _follow.finished():
			_has_order = false
			intent = Vector2.ZERO
		elif _follow.index < _jumps.size() and _jumps[_follow.index] == 1:
			_take_off(body)
			return
	var before := body.global_position
	body.velocity = intent.limit_length(1.0) * speed
	body.move_and_slide()
	if _has_order:
		_watch_progress(body, before.distance_to(body.global_position), delta)


func _find_way(from: Vector2) -> void:
	var body := get_parent() as Node2D
	var radius := float(body.call("_body_radius")) if body != null and body.has_method("_body_radius") else 0.0
	if jump_speed > 0.0:
		var route := _fastest_way(_jump_to if _jumping else from, body, radius)
		_follow.set_path(route.points)
		_jumps = route.jumps
	else:
		_follow.set_path(NavigationPaths.to_point(from, goal, body, radius))
		_jumps = PackedByteArray()
	_has_order = true
	_age = 0.0
	intent = Vector2.ZERO


## Over the cliffs or on foot, whatever gets there first with the jump cooldown counted in.
func _fastest_way(from: Vector2, body: Node2D, radius: float) -> Dictionary:
	var over := NavigationPaths.climbing(from, goal, body, radius)
	var points: PackedVector2Array = over.points
	var jumps: PackedByteArray = over.jumps
	var first := jumps.find(1)
	if first < 0 or (jump_cooldown_left <= 0.0 and jumps.count(1) == 1):
		return over
	var on_foot := NavigationPaths.to_point(from, goal, body, radius)
	if on_foot.is_empty() or on_foot[-1].distance_to(goal) > points[-1].distance_to(goal) + NavigationMap.STEP:
		return over ## Only a jump leads there: wait for it at the cliff.
	var seconds := 0.0
	var ready_at := jump_cooldown_left - (_jump_seconds - _jump_time if _jumping else 0.0)
	var best := INF
	var at := from
	for i in points.size():
		if jumps[i] == 1:
			if i != first and best == INF:
				## After the first jump he may also go on without another one.
				var rest := NavigationPaths.to_point(points[first], goal, body, radius)
				best = ready_at - jump_cooldown + _flight_seconds(points[first - 1], points[first]) + _walk_seconds(points[first], rest)
			seconds = maxf(seconds, ready_at)
			ready_at = seconds + jump_cooldown
			seconds += _flight_seconds(at, points[i])
		else:
			seconds += at.distance_to(points[i]) / maxf(speed, 1.0)
		at = points[i]
	if _walk_seconds(from, on_foot) < minf(seconds, best):
		return NavigationMap.walk_only(on_foot)
	return over


func _walk_seconds(from: Vector2, points: PackedVector2Array) -> float:
	var length := 0.0
	for point in points:
		length += from.distance_to(point)
		from = point
	return length / maxf(speed, 1.0)


func _flight_seconds(from: Vector2, to: Vector2) -> float:
	return maxf(from.distance_to(to) / jump_speed, MIN_JUMP_SECONDS)


func _take_off(body: CharacterBody2D) -> void:
	if jump_cooldown_left > 0.0:
		## Waits at the cliff.
		intent = Vector2.ZERO
		body.velocity = Vector2.ZERO
		return
	if _follow.index > 0 and body.global_position.distance_to(_follow.points[_follow.index - 1]) > PathFollow.ARRIVE_DISTANCE * 2.0:
		## Something moved him away while he waited (Dodge Roll).
		_find_way(body.global_position)
		return
	var landing := _follow.points[_follow.index]
	var map := NavigationMap.for_body(body)
	if map != null and not map.can_stand(landing, float(body.call("_body_radius"))):
		## Something was built there since the way was found.
		_tries += 1
		if _tries >= STUCK_TRIES:
			_has_order = false
			intent = Vector2.ZERO
		else:
			_find_way(body.global_position)
		return
	_follow.index += 1
	_jumping = true
	_jump_from = body.global_position
	_jump_to = landing
	_jump_time = 0.0
	_jump_seconds = _flight_seconds(_jump_from, _jump_to)
	jump_cooldown_left = jump_cooldown
	_stuck = 0.0
	_tries = 0
	jumped.emit(_jump_from, _jump_to, _jump_seconds)


func _fly(body: CharacterBody2D, delta: float) -> void:
	var expected := _jump_from.lerp(_jump_to, _jump_time / _jump_seconds)
	if body.global_position.distance_to(expected) > SAME_GOAL:
		## Somebody put the unit elsewhere (sandbox, a new round): the jump is over.
		_jumping = false
		return
	_jump_time = minf(_jump_time + delta, _jump_seconds)
	body.velocity = (_jump_to - _jump_from) / _jump_seconds
	body.global_position = _jump_from.lerp(_jump_to, _jump_time / _jump_seconds)
	if _jump_time >= _jump_seconds:
		_jumping = false
		body.velocity = Vector2.ZERO
		if _has_order and _jumps.find(1, _follow.index) >= 0:
			## The next jump has to wait: maybe the ramp is faster now.
			_find_way(body.global_position)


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

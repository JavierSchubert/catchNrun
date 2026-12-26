class_name CollectorDrone
extends Node2D
## The drone of a Collector Hub (docs/economy.README.md §2.4): flies straight to the nearest deposit
## (it hovers, so nothing blocks it), digs, brings the load home. A Hunter who gets close knocks it
## out: the load is lost and the Hub builds a new one. Host-authoritative; clients follow the
## replicated place. The 3D view shows it (DroneModel); the numbers are the Hub's BuildingDef.

enum State { DOCKED, OUTBOUND, DIGGING, HOMEBOUND, LOST }

const GROUP := &"collector_drones"
const ARRIVE := 6.0
## How fast a client closes in on the replicated place (per second).
const FOLLOW := 12.0

var state: int = State.DOCKED
## Minerals on board.
var cargo := 0.0
var sync_position := Vector2.ZERO

var _target: MineralDeposit
var _left := 0.0


func _ready() -> void:
	add_to_group(GROUP)
	top_level = true
	global_position = hub().global_position
	sync_position = global_position


func hub() -> Building:
	return get_parent() as Building


func deposit() -> MineralDeposit:
	return _target


## In the air, so to be seen, and to be caught.
func is_flying() -> bool:
	return state != State.DOCKED and state != State.LOST


func status_text() -> String:
	return ["Waiting", "Flying out", "Digging", "Returning", "Rebuilding"][state]


## Whether the local player may see it: his own team's always, others only where he has sight.
func is_visible_here() -> bool:
	if state == State.LOST or not hub().is_alive() or hub().state == Building.State.UNDER_CONSTRUCTION:
		return false
	var vision := VisionSystem.find_in(get_tree())
	return vision == null or vision.viewer_role() == hub().team_role() \
		or vision.terrain_state(global_position) == VisionKnowledge.State.VISIBLE


func _process(delta: float) -> void:
	if multiplayer.is_server():
		return
	## A long way at once is a new drone, not a flight.
	if global_position.distance_to(sync_position) > 400.0:
		global_position = sync_position
	global_position = global_position.lerp(sync_position, 1.0 - exp(-FOLLOW * delta))


## Host-only, from Building.server_tick once the Hub stands.
func server_tick(delta: float) -> void:
	if is_flying():
		var hunter := _hunter_in_reach()
		if hunter != null:
			_knock_out(hunter)
	match state:
		State.LOST:
			_left -= delta
			if _left <= 0.0:
				state = State.DOCKED
		State.DOCKED:
			global_position = hub().global_position
			_target = _next_deposit()
			if _target != null:
				state = State.OUTBOUND
		State.OUTBOUND:
			if not _has_minerals(_target):
				_target = _next_deposit()
			if _target == null:
				state = State.HOMEBOUND
			elif _fly_to(_target.global_position, delta):
				state = State.DIGGING
				_left = hub().def.collector_dig_seconds
		State.DIGGING:
			_left -= delta
			if not _has_minerals(_target):
				state = State.OUTBOUND
			elif _left <= 0.0:
				cargo = _target.take(hub().def.collector_load)
				state = State.HOMEBOUND
		State.HOMEBOUND:
			if _fly_to(hub().global_position, delta):
				_unload()
	sync_position = global_position


func _fly_to(place: Vector2, delta: float) -> bool:
	global_position = global_position.move_toward(place, hub().def.collector_speed * delta)
	return global_position.distance_to(place) <= ARRIVE


func _unload() -> void:
	state = State.DOCKED
	if cargo <= 0.0:
		return
	GameManager.grant_minerals(hub().owner_peer_id, cargo)
	FloatingNumber.spawn_replicated(hub(), hub(), cargo, FloatingNumber.Kind.MINERAL)
	cargo = 0.0


## The nearest deposit with Minerals; one that no other Collector of the player is heading for if
## there is any.
func _next_deposit() -> MineralDeposit:
	var taken: Array[MineralDeposit] = []
	for other: CollectorDrone in get_tree().get_nodes_in_group(GROUP):
		if other != self and other.hub().owner_peer_id == hub().owner_peer_id and other.is_flying():
			taken.append(other.deposit())
	var best: MineralDeposit = null
	var best_cost := INF
	for node: MineralDeposit in get_tree().get_nodes_in_group(MineralDeposit.GROUP):
		if not _has_minerals(node):
			continue
		var cost := global_position.distance_to(node.global_position) + (100000.0 if taken.has(node) else 0.0)
		if cost < best_cost:
			best_cost = cost
			best = node
	return best


static func _has_minerals(place: MineralDeposit) -> bool:
	return place != null and is_instance_valid(place) and place.remaining > 0.0


func _hunter_in_reach() -> Unit:
	for node in get_tree().get_nodes_in_group("units"):
		var unit := node as Unit
		if unit != null and unit.is_alive() and unit.role() == RoleConfig.Role.HUNTER \
				and unit.global_position.distance_to(global_position) <= hub().def.collector_catch_radius:
			return unit
	return null


func _knock_out(hunter: Unit) -> void:
	var def := hub().def
	GameManager.grant_crystals(hunter.peer_id, def.collector_bounty)
	FloatingNumber.spawn_replicated(hub(), hunter, def.collector_bounty, FloatingNumber.Kind.CRYSTAL)
	GameLog.info("ECONOMY", "peer %d knocked out a Collector of peer %d (%d Minerals lost)" % [
		hunter.peer_id, hub().owner_peer_id, int(cargo)
	])
	cargo = 0.0
	_target = null
	_left = def.collector_rebuild_seconds
	state = State.LOST
	global_position = hub().global_position

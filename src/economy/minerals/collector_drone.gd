class_name CollectorDrone
extends Node2D
## A drone built by a Collector Hub (docs/economy.README.md §2.4). It is a unit of its own: its owner
## selects it and sends it somewhere with the right mouse button, and a Hunter can shoot it down.
## It hovers, so nothing blocks its way. Without an order it fetches Minerals: it flies to a deposit,
## digs, brings the load to the nearest Hub of its owner, and goes on until it is told otherwise.
##
## Host-authoritative; clients send orders and follow the replicated place. ConstructionManager
## spawns it, the 3D view shows it (DroneModel), the numbers are the Hub's BuildingDef.

enum State { IDLE, MOVING, OUTBOUND, DIGGING, HOMEBOUND }

const GROUP := &"collector_drones"
const ARRIVE := 6.0
## Distance from the middle of a deposit at which it digs, and of a Hub at which it unloads: beside
## them, so that a click can tell them apart.
const DIG_DISTANCE := MineralDeposit.RADIUS + 18.0
const UNLOAD_DISTANCE := 96.0
## Gap between drones that share a place.
const SPACING := 52.0
## How fast a client closes in on the replicated place (per second).
const FOLLOW := 12.0
const HIT_RADIUS := 34.0
const MAP_INSET := 20.0

## The Collector Hub's data. Set by the spawner, like the owner.
var def: BuildingDef
var owner_peer_id := 0
var state: int = State.OUTBOUND
## Minerals on board.
var cargo := 0.0
var sync_position := Vector2.ZERO
var sync_health := 0.0

@onready var health: HealthComponent = $Health
@onready var health_bar: HealthBar = $HealthBar

var _target: MineralDeposit
var _goal := Vector2.ZERO
var _left := 0.0
var _last_hunter := -1
var _circle: SelectionCircle
var _hovered := false
var _selected := false
var _flash_left := 0.0


func _enter_tree() -> void:
	set_multiplayer_authority(1)


func _ready() -> void:
	add_to_group(GROUP)
	add_to_group(&"clickable")
	_circle = SelectionCircle.new()
	add_child(_circle)
	move_child(_circle, 0)
	health.health_changed.connect(health_bar.update_for_health)
	health.died.connect(_on_died)
	health.setup(max_health())
	sync_health = health.current
	sync_position = global_position
	refresh_selection_visual()


func _exit_tree() -> void:
	var manager := SelectionQueries.manager(get_tree())
	if manager != null:
		manager.notify_entity_removed(self)


func _process(delta: float) -> void:
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0:
			refresh_selection_visual()
	if multiplayer.is_server():
		return
	global_position = global_position.lerp(sync_position, 1.0 - exp(-FOLLOW * delta))
	if not is_equal_approx(health.current, sync_health):
		health.set_from_sync(sync_health, max_health())


func _physics_process(delta: float) -> void:
	if multiplayer.is_server():
		server_tick(delta)


# --- What others ask -------------------------------------------------------------------------


func max_health() -> float:
	return def.collector_drone_health


func deposit() -> MineralDeposit:
	return _target


func status_text() -> String:
	return ["Waiting", "Moving", "Flying to the crystals", "Digging", "Bringing Minerals home"][state]


func is_alive() -> bool:
	return health != null and health.is_alive() and not is_queued_for_deletion()


func is_attackable() -> bool:
	return is_alive()


func is_clickable() -> bool:
	return is_alive()


func is_own(local_peer_id: int) -> bool:
	return owner_peer_id == local_peer_id


func is_local_controllable(local_peer_id: int) -> bool:
	return is_own(local_peer_id) and is_alive() and HudMode.is_active_runner(local_peer_id)


func team_role() -> int:
	return int(GameManager.players.get(owner_peer_id, {}).get("role", RoleConfig.Role.RUNNER))


func get_vision_range() -> float:
	return def.collector_drone_vision


## Whether the local player may see it: his own team's always, others only where he has sight.
func is_visible_here() -> bool:
	return is_alive() and VisionPresentation.can_local_see(self)


func selection_hit_radius() -> float:
	return HIT_RADIUS


func set_selection_hover(active: bool) -> void:
	_hovered = active
	refresh_selection_visual()


func set_selection_selected(active: bool) -> void:
	_selected = active
	refresh_selection_visual()


func flash_attack_target_circle(duration := 0.35) -> void:
	_flash_left = duration
	refresh_selection_visual()


func refresh_selection_visual() -> void:
	if _circle == null:
		return
	var color := marker_color(GameManager.local_peer_id())
	_circle.configure(HIT_RADIUS * 0.8, SelectionCircle.COLOR_HUNTER if _flash_left > 0.0 else color)
	_circle.set_hover(_hovered and not _selected)
	_circle.set_selected(_selected or _flash_left > 0.0)


## Own green, another Runner's blue, for the Hunter red (selection ring and minimap).
func marker_color(local_peer_id: int) -> Color:
	if is_own(local_peer_id):
		return SelectionCircle.COLOR_OWN
	var viewer: Dictionary = GameManager.players.get(local_peer_id, {})
	return SelectionCircle.COLOR_RUNNER_TEAM if int(viewer.get("role", RoleConfig.Role.RUNNER)) == team_role() \
		else SelectionCircle.COLOR_HUNTER


# --- Orders ----------------------------------------------------------------------------------


func _unhandled_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_RIGHT:
		return
	var manager := SelectionQueries.manager(get_tree())
	## With several drones selected, the first one gives the order to all of them.
	if manager == null or manager.selected != self or not manager.is_controllable_selected():
		return
	var place := WorldView.mouse(self)
	var intent := RmbIntent.under_mouse(get_viewport(), place, rmb_intent_at)
	var target := intent["target"] as Node2D
	if target != null:
		order_group(target.global_position, target)
		MoveClickMarker.spawn_on(target, MineralDeposit.COLOR)
	else:
		issue_move(place)
	get_viewport().set_input_as_handled()


## What a right-click at `world_pos` does (also read by CursorManager): dig at a deposit, bring the
## load to an own Hub, else fly there.
func rmb_intent_at(world_pos: Vector2) -> Dictionary:
	var place := MineralMining.known_at(get_tree(), world_pos)
	if place != null:
		return RmbIntent.make(RmbIntent.Kind.MINE, place)
	for hub in DroneFactory.hubs_of(get_tree(), owner_peer_id):
		if hub.world_rect().has_point(world_pos):
			return RmbIntent.make(RmbIntent.Kind.MINE, hub)
	return RmbIntent.move()


## Minimap and world click (SelectionQueries).
func issue_move(place: Vector2) -> void:
	order_group(place)
	MoveClickMarker.spawn(get_parent(), place, MoveClickMarker.MOVE_COLOR)


## The order goes to every selected drone of the player; they keep a gap at a free place.
func order_group(place: Vector2, target: Node2D = null) -> void:
	var drones: Array[CollectorDrone] = []
	var manager := SelectionQueries.manager(get_tree())
	if manager != null:
		for node in manager.selected_group:
			var drone := node as CollectorDrone
			if drone != null and drone.is_local_controllable(GameManager.local_peer_id()):
				drones.append(drone)
	if drones.is_empty():
		drones.append(self)
	for i in drones.size():
		drones[i].request_order(place + formation_offset(i, drones.size()), target)


## A row of three, the next row behind it, centred on the click.
static func formation_offset(index: int, count: int) -> Vector2:
	var in_row := mini(count, 3)
	return Vector2(index % 3 - (in_row - 1) * 0.5, floorf(index / 3.0)) * SPACING if count > 1 else Vector2.ZERO


func request_order(place: Vector2, target: Node2D = null) -> void:
	if multiplayer.is_server():
		server_order(place, target)
	else:
		_submit_order.rpc_id(1, place, target.get_path() if target != null else NodePath())


@rpc("any_peer", "reliable")
func _submit_order(place: Vector2, target_path: NodePath) -> void:
	if not multiplayer.is_server() or GameManager.sender_id(multiplayer) != owner_peer_id \
			or not HudMode.is_active_runner(owner_peer_id) or not place.is_finite():
		return
	server_order(place, get_node_or_null(target_path) as Node2D if not target_path.is_empty() else null)


## Host. A deposit: dig there. An own Hub: bring the load home. Anything else: fly to `place` and wait.
func server_order(place: Vector2, target: Node2D = null) -> void:
	if not is_alive():
		return
	var hub := target as Building
	if target is MineralDeposit:
		_target = target
		state = State.HOMEBOUND if cargo >= def.collector_load else State.OUTBOUND
	elif hub != null and hub.is_collector_hub() and hub.owner_peer_id == owner_peer_id:
		state = State.HOMEBOUND
	else:
		var bounds := PlateauMap.world_bounds().grow(-MAP_INSET)
		_goal = place.clamp(bounds.position, bounds.end)
		_target = null
		state = State.MOVING


# --- Host tick -------------------------------------------------------------------------------


func server_tick(delta: float) -> void:
	if not is_alive():
		return
	match state:
		State.MOVING:
			if _fly_to(_goal, delta):
				state = State.IDLE
		State.OUTBOUND:
			if not _has_minerals(_target):
				_target = _next_deposit()
			if _target == null:
				## Nothing to dig: wait at home until a deposit turns up.
				if cargo > 0.0:
					state = State.HOMEBOUND
				elif _nearest_hub() != null:
					_fly_to(_beside(_nearest_hub(), UNLOAD_DISTANCE), delta)
			elif _fly_to(_beside(_target, DIG_DISTANCE), delta):
				state = State.DIGGING
				_left = def.collector_dig_seconds
		State.DIGGING:
			_left -= delta
			if not _has_minerals(_target):
				state = State.OUTBOUND
			elif _left <= 0.0:
				cargo += _target.take(def.collector_load - cargo)
				state = State.HOMEBOUND
		State.HOMEBOUND:
			var hub := _nearest_hub()
			## Without a Hub it keeps the load and waits for one.
			if hub != null and _fly_to(_beside(hub, UNLOAD_DISTANCE), delta):
				_unload(hub)
	sync_position = global_position
	sync_health = health.current


func _fly_to(place: Vector2, delta: float) -> bool:
	global_position = global_position.move_toward(place, def.collector_speed * delta)
	return global_position.distance_to(place) <= ARRIVE


## A place next to `node` on the side this drone comes from. Every drone comes in at its own angle.
func _beside(node: Node2D, distance: float) -> Vector2:
	var away := global_position - node.global_position
	if away.length() < 1.0:
		away = Vector2.DOWN
	if away.length() <= distance + ARRIVE:
		return node.global_position + away.normalized() * distance
	return node.global_position + away.normalized().rotated((get_index() % 5 - 2) * 0.4) * distance


func _unload(hub: Building) -> void:
	state = State.OUTBOUND
	if cargo <= 0.0:
		return
	GameManager.grant_minerals(owner_peer_id, cargo)
	FloatingNumber.spawn_replicated(hub, hub, cargo, FloatingNumber.Kind.MINERAL)
	cargo = 0.0
	hub.drone_factory().deliveries += 1


func _nearest_hub() -> Building:
	var best: Building = null
	for hub in DroneFactory.hubs_of(get_tree(), owner_peer_id):
		if best == null or global_position.distance_to(hub.global_position) < global_position.distance_to(best.global_position):
			best = hub
	return best


## The nearest deposit with Minerals; one that no other drone of the player works at, if there is any.
func _next_deposit() -> MineralDeposit:
	var taken: Array[MineralDeposit] = []
	for other: CollectorDrone in get_tree().get_nodes_in_group(GROUP):
		if other != self and other.owner_peer_id == owner_peer_id and _has_minerals(other.deposit()):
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


# --- Damage ----------------------------------------------------------------------------------


## Host-only. Returns what was really taken off; the Hunter who brings it down gets collector_bounty.
func apply_damage(amount: float, hunter_peer := -1) -> float:
	if hunter_peer >= 0:
		_last_hunter = hunter_peer
	var applied := health.take_damage(amount, max_health())
	sync_health = health.current
	return applied


func _on_died() -> void:
	if not multiplayer.is_server():
		return
	if _last_hunter >= 0:
		GameManager.grant_crystals(_last_hunter, def.collector_bounty)
		var hunter := SelectionQueries.unit_for_peer(get_tree(), _last_hunter)
		if hunter != null:
			FloatingNumber.spawn_replicated(hunter, hunter, def.collector_bounty, FloatingNumber.Kind.CRYSTAL)
	GameLog.info("ECONOMY", "peer %d destroyed a drone of peer %d (%d Minerals lost)" % [
		_last_hunter, owner_peer_id, int(cargo)
	])
	queue_free()

extends Node2D
## Match scene. The host spawns one unit per peer through the MultiplayerSpawner.
## Runners spawn as soon as every peer has loaded. The Hunter spawns only once the
## match phase is HUNTER_ACTIVE.

@export var hunter_scene: PackedScene
@export var runner_scene: PackedScene
@export var catcher_scene: PackedScene
## Fallback without a map: players spawn on a ring around map center so they do not stack.
## Runners use the map's Spawns/Player* markers, the Hunter Spawns/Hunter.
@export var spawn_ring_radius := 220.0
## A caught Runner's base falls apart within this share of the time until he is back.
const COLLAPSE_SHARE := 0.75
## Catchers appear around the Hunter's spawn at this distance (px).
const CATCHER_RING := 120.0
const CATCHER_CONFIG: RoleConfig = preload("res://balance/units/catcher.tres")
const ITEM_SHOP_SCENE := preload("res://src/buildings/item_shop/item_shop.tscn")

## Loaded only when it is shown: servers, bots and headless tests never load the 3D models.
const VIEW_3D_SCRIPT := "res://src/world3d/match_view_3d.gd"

var _spawned: Dictionary = {}

@onready var spawner: MultiplayerSpawner = $PlayerSpawner
@onready var players_root: Node2D = $Players
var map: ArenaMap


## The map comes before everything else in the scene: the build grid, vision and minerals read it
## in their _ready.
func _enter_tree() -> void:
	if map == null:
		map = MapCatalog.create()
		add_child(map)
		move_child(map, 0)


func _ready() -> void:
	if DisplayServer.get_name() != "headless" and LaunchOptions.bot_role.is_empty():
		show_3d()
	if multiplayer.is_server():
		NavigationMap.for_body(self)
	_spawn_item_shop()
	## After the shop: its sanctuary is a no-build zone the dummy placement has to respect.
	_spawn_training_dummies()
	spawner.spawn_function = _spawn_unit
	GameManager.all_players_loaded.connect(_spawn_pending)
	GameManager.phase_changed.connect(_on_phase_changed)
	GameManager.player_removed.connect(_on_player_removed)
	GameManager.player_eliminated.connect(_on_player_eliminated)
	GameManager.player_returned.connect(_on_player_returned)
	if GameManager.players.is_empty():
		return
	if multiplayer.is_server():
		GameManager.report_scene_ready()
	else:
		GameManager.report_scene_ready.rpc_id(1)


func show_3d() -> void:
	add_child((load(VIEW_3D_SCRIPT) as GDScript).new())


func _spawn_item_shop() -> void:
	if get_tree().get_first_node_in_group("item_shop") != null:
		return
	var construction := get_node_or_null("ConstructionManager") as ConstructionManager
	var shop := ITEM_SHOP_SCENE.instantiate() as ItemShop
	## WP-38: something stands in the map centre; the shop stands on the map's ShopSpot.
	var spot := map.shop_position() if map != null else PlateauMap.spawn_center()
	if construction != null:
		shop.grid = construction.grid
		shop.anchor_cell = construction.grid.snap_anchor_cell(spot, ItemShop.FOOTPRINT)
	else:
		shop.global_position = spot
	shop.name = "ItemShop"
	add_child(shop)


## Sandbox only: the "Hunter training ground" scenario puts a ring of training dummies around
## the Hunter spawn (SandboxDummyField). Every other scenario, and every real match, places none.
func _spawn_training_dummies() -> void:
	if not GameManager.sandbox_mode:
		return
	var count := SandboxScenarios.dummy_count(GameManager.sandbox_scenario)
	if count <= 0:
		return
	var construction := get_node_or_null("ConstructionManager") as ConstructionManager
	var root := get_node_or_null("BuildingsRoot") as Node2D
	var centre := map.hunter_spawn_position() if map != null else PlateauMap.hunter_spawn_position()
	SandboxDummyField.populate(root, construction, centre, count)


func _on_phase_changed(_phase: GameManager.Phase) -> void:
	_spawn_pending()


func _spawn_pending() -> void:
	if not multiplayer.is_server() or not GameManager.everyone_loaded():
		return
	if GameManager.phase == GameManager.Phase.LOBBY \
			or GameManager.phase == GameManager.Phase.ROLE_SELECTION \
			or GameManager.phase == GameManager.Phase.ENDED:
		return
	for key in GameManager.players.keys():
		var id := int(key)
		if _spawned.has(id):
			continue
		var role := int(GameManager.players[id].role)
		var spawn_now := role == RoleConfig.Role.RUNNER or GameManager.phase == GameManager.Phase.HUNTER_ACTIVE
		if spawn_now:
			_spawn_one(id, role)


func _spawn_one(peer_id: int, role: int, progress := {}) -> void:
	var at := _position_for(peer_id, role)
	_spawned[peer_id] = true
	GameManager.note_unit_spawned(role)
	spawner.spawn({
		"peer_id": peer_id, "role": role, "position": at, "catcher": GameManager.is_catcher(peer_id), "progress": progress,
	})
	GameLog.info("MATCH", "spawned peer %d as %s at %s" % [peer_id, GameManager.role_label(role), at])


func _spawn_unit(data: Dictionary) -> Node:
	var role := int(data.role)
	var scene := hunter_scene if role == RoleConfig.Role.HUNTER else runner_scene
	if bool(data.get("catcher", false)):
		scene = catcher_scene
	var unit := scene.instantiate() as Unit
	unit.name = str(int(data.peer_id))
	unit.position = data.position
	unit.sync_position = data.position
	unit.take_over_progress(data.get("progress", {}))
	return unit


func _position_for(peer_id: int, role: int) -> Vector2:
	if map != null and role == RoleConfig.Role.HUNTER:
		return _catcher_spawn(peer_id) if GameManager.is_catcher(peer_id) else map.hunter_spawn_position()
	var ids: Array[int] = []
	for key in GameManager.players.keys():
		if int(GameManager.players[key].get("role", RoleConfig.Role.RUNNER)) != RoleConfig.Role.HUNTER:
			ids.append(int(key))
	ids.sort()
	var count := maxi(ids.size(), 1)
	var slot := maxi(ids.find(peer_id), 0)
	if GameManager.sandbox_mode and map != null:
		## Sandbox Runner: the spawn furthest from the Hunter's, outside his acquisition (500).
		return _sandbox_runner_spawn()
	var positions: Array[Vector2]
	if map != null:
		positions = map.runner_spawn_positions(count)
	else:
		positions = PlateauMap.spawn_ring_positions(count, spawn_ring_radius)
	return positions[slot % positions.size()]


func _catcher_spawn(peer_id: int) -> Vector2:
	var centre := map.hunter_spawn_position()
	var body := CATCHER_CONFIG.body_radius
	var first := GameManager.players.keys().find(peer_id)
	for i in NetworkManager.MAX_PLAYERS:
		var spot := centre + Vector2.from_angle(TAU * (first + i) / NetworkManager.MAX_PLAYERS) * CATCHER_RING
		if NavigationMap.for_body(self).can_stand(spot, body):
			return spot
	return centre


func _sandbox_runner_spawn() -> Vector2:
	var hunter_at := map.hunter_spawn_position()
	var best := Vector2.ZERO
	var best_distance := -1.0
	for spot in map.runner_spawn_positions(4):
		var distance := spot.distance_to(hunter_at)
		if distance > best_distance:
			best_distance = distance
			best = spot
	return best


func _on_player_removed(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	_spawned.erase(peer_id)
	var unit := players_root.get_node_or_null(str(peer_id))
	if unit:
		unit.queue_free()


## Host. The base of a Runner who changes sides must not stand any more when he is back: it would
## belong to the Hunter's side. It falls apart piece by piece, starting where he was caught.
func _on_player_eliminated(peer_id: int) -> void:
	var seconds := GameManager.seconds_until_return(peer_id)
	if not multiplayer.is_server() or seconds < 0.0 or GameManager.is_catcher(peer_id):
		return
	var pieces := _belongings(peer_id)
	if pieces.is_empty():
		return
	var unit := players_root.get_node_or_null(str(peer_id)) as Node2D
	var from := unit.global_position if unit != null else Vector2.ZERO
	pieces.sort_custom(func(a: Node2D, b: Node2D) -> bool:
		return a.global_position.distance_squared_to(from) < b.global_position.distance_squared_to(from))
	var tween := create_tween()
	for piece in pieces:
		tween.tween_interval(seconds * COLLAPSE_SHARE / pieces.size())
		tween.tween_callback(_collapse.bind(piece.get_instance_id()))


func _collapse(id: int) -> void:
	var piece := instance_from_id(id) as Node
	if piece == null or piece.is_queued_for_deletion() or GameManager.phase == GameManager.Phase.ENDED:
		return
	if piece is Building:
		(piece as Building).server_demolish()
	else:
		piece.queue_free()


## Structures and drones of a player.
func _belongings(peer_id: int) -> Array[Node2D]:
	var result: Array[Node2D] = []
	for node in get_tree().get_nodes_in_group(&"buildings") + get_tree().get_nodes_in_group(CollectorDrone.GROUP):
		if node is Node2D and node.get("owner_peer_id") == peer_id and not node.is_queued_for_deletion():
			result.append(node)
	return result


## Host. Puts the new Catcher, or one that was shot down, on the map in place of his fallen unit.
func _on_player_returned(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	for piece in _belongings(peer_id):
		_collapse(piece.get_instance_id())
	var fallen := players_root.get_node_or_null(str(peer_id)) as Unit
	var progress := {}
	if fallen != null:
		if fallen.role() == RoleConfig.Role.HUNTER:
			progress = fallen.progress()
		## At once, not queued: the new unit gets the same name.
		players_root.remove_child(fallen)
		fallen.queue_free()
	_spawn_one(peer_id, RoleConfig.Role.HUNTER, progress)

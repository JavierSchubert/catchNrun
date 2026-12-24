extends Node2D
## Match scene. The host spawns one unit per peer through the MultiplayerSpawner.
## Runners spawn as soon as every peer has loaded. The Hunter spawns only once the
## match phase is HUNTER_ACTIVE.

@export var hunter_scene: PackedScene
@export var runner_scene: PackedScene
## Fallback without a map: players spawn on a ring around map center so they do not stack.
## With the Volcano map (WP-38) Runners use its Spawns/Player* markers, the Hunter Spawns/Hunter.
@export var spawn_ring_radius := 220.0
const ITEM_SHOP_SCENE := preload("res://src/buildings/item_shop/item_shop.tscn")

## Loaded only when it is shown: servers, bots and headless tests never load the 3D models.
const VIEW_3D_SCRIPT := "res://src/world3d/match_view_3d.gd"

var _spawned: Dictionary = {}
var _view_3d: Node

@onready var spawner: MultiplayerSpawner = $PlayerSpawner
@onready var players_root: Node2D = $Players
@onready var map: VolcanoMap = get_node_or_null("VolcanoMap") as VolcanoMap


func _ready() -> void:
	_show_3d(LaunchOptions.view_3d and DisplayServer.get_name() != "headless" and LaunchOptions.bot_role.is_empty())
	_spawn_item_shop()
	## After the shop: its sanctuary is a no-build zone the dummy placement has to respect.
	_spawn_training_dummies()
	spawner.spawn_function = _spawn_unit
	GameManager.all_players_loaded.connect(_spawn_pending)
	GameManager.phase_changed.connect(_on_phase_changed)
	GameManager.player_removed.connect(_on_player_removed)
	if GameManager.players.is_empty():
		return
	if multiplayer.is_server():
		GameManager.report_scene_ready()
	else:
		GameManager.report_scene_ready.rpc_id(1)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key.pressed and not key.echo and key.physical_keycode == KEY_F4 and LaunchOptions.sandbox_enabled:
		LaunchOptions.view_3d = _view_3d == null
		_show_3d(LaunchOptions.view_3d)
		get_viewport().set_input_as_handled()


func _show_3d(shown: bool) -> void:
	if shown == (_view_3d != null):
		return
	if shown:
		_view_3d = (load(VIEW_3D_SCRIPT) as GDScript).new()
		add_child(_view_3d)
	else:
		remove_child(_view_3d)
		_view_3d.queue_free()
		_view_3d = null


func _spawn_item_shop() -> void:
	if get_tree().get_first_node_in_group("item_shop") != null:
		return
	var construction := get_node_or_null("ConstructionManager") as ConstructionManager
	var shop := ITEM_SHOP_SCENE.instantiate() as ItemShop
	## WP-38: the map centre is the lava spire; the shop stands on the map's ShopSpot.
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


func _spawn_one(peer_id: int, role: int) -> void:
	var at := _position_for(peer_id, role)
	_spawned[peer_id] = true
	GameManager.note_unit_spawned(role)
	spawner.spawn({"peer_id": peer_id, "role": role, "position": at})
	GameLog.info("MATCH", "spawned peer %d as %s at %s" % [peer_id, GameManager.role_label(role), at])


func _spawn_unit(data: Dictionary) -> Node:
	var role := int(data.role)
	var scene := hunter_scene if role == RoleConfig.Role.HUNTER else runner_scene
	var unit := scene.instantiate() as Unit
	unit.name = str(int(data.peer_id))
	unit.position = data.position
	unit.sync_position = data.position
	return unit


func _position_for(peer_id: int, role: int) -> Vector2:
	if map != null and role == RoleConfig.Role.HUNTER:
		return map.hunter_spawn_position()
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

class_name ConstructionManager
extends Node
## Host-authoritative build / upgrade / destroy requests for Runner structures.
## Ghost preview + cost/footprint validation run client-side too (see building.README.md
## §4); only the host actually spends Crystals and spawns / frees Building nodes.

const WALL_SCENE := preload("res://src/buildings/wall.tscn")
const TOWER_SCENE := preload("res://src/buildings/tower.tscn")
const MINE_SCENE := preload("res://src/buildings/crystal_mine.tscn")
const HEAL_TOWER_SCENE := preload("res://src/buildings/heal_tower.tscn")

const WALL_DEF: BuildingDef = preload("res://balance/buildings/wall.tres")
const TOWER_DEF: BuildingDef = preload("res://balance/buildings/tower.tres")
const MINE_DEF: BuildingDef = preload("res://balance/buildings/crystal_mine.tres")
const HEAL_TOWER_DEF: BuildingDef = preload("res://balance/buildings/heal_tower.tres")

const CELL_SIZE := 48.0

var grid := BuildGrid.new(
	CELL_SIZE,
	Unit.MAP_BOUNDS.position,
	Rect2i(0, 0, int(Unit.MAP_BOUNDS.size.x / CELL_SIZE), int(Unit.MAP_BOUNDS.size.y / CELL_SIZE))
)
var validator := PlacementValidator.new(grid)

var _next_building_id := 1

@onready var buildings_root: Node2D = %BuildingsRoot
@onready var building_spawner: MultiplayerSpawner = %BuildingSpawner


func _ready() -> void:
	add_to_group("construction_manager")
	building_spawner.spawn_function = _spawn_building


static func scene_for(building_key: String) -> PackedScene:
	match building_key:
		"wall":
			return WALL_SCENE
		"tower":
			return TOWER_SCENE
		"crystal_mine":
			return MINE_SCENE
		"heal_tower":
			return HEAL_TOWER_SCENE
	return null


static func def_for(building_key: String) -> BuildingDef:
	match building_key:
		"wall":
			return WALL_DEF
		"tower":
			return TOWER_DEF
		"crystal_mine":
			return MINE_DEF
		"heal_tower":
			return HEAL_TOWER_DEF
	return null


## Result of trying to place a structure right now (place_now).
enum PlaceResult {
	PLACED,
	BLOCKED, ## Something stands on the footprint; a waiting builder may retry.
	REJECTED, ## Can never succeed as asked (not a Runner, no Crystals, mine cap, off-grid).
}


## Client-side ghost check. The builder walks to the site (BuildOrder), so distance does
## not matter, and the builder's own body is ignored: it will step off the spot.
func can_place_preview(building_key: String, anchor_cell: Vector2i) -> bool:
	var def := def_for(building_key)
	if def == null:
		return false
	var peer_id := _local_peer_id()
	if building_key == "crystal_mine" and (owns_crystal_mine(peer_id) or _has_queued(peer_id, "crystal_mine")):
		return false
	var space := get_viewport().world_2d.direct_space_state
	return validator.can_place(anchor_cell, def.footprint, space, _builder_exclude(peer_id))


## The builder's unit, or null when the peer has none (headless sandboxes without a match).
func builder_unit(peer_id: int) -> Unit:
	return SelectionQueries.unit_for_peer(get_tree(), peer_id, false)


## World rect of a footprint (what BuildOrder walks next to).
func footprint_rect(building_key: String, anchor_cell: Vector2i) -> Rect2:
	var def := def_for(building_key)
	var footprint := def.footprint if def != null else Vector2i.ONE
	return grid.footprint_world_rect(anchor_cell, footprint)


## One Crystal Mine per Runner. Counts any owned mine that is still in the tree
## (including under construction / upgrading).
func owns_crystal_mine(peer_id: int) -> bool:
	var tree := get_tree()
	if tree == null:
		return false
	for node in tree.get_nodes_in_group("buildings"):
		if not node is Building:
			continue
		var building := node as Building
		if building.owner_peer_id != peer_id or building.def == null:
			continue
		if building.def.kind == BuildingDef.Kind.CRYSTAL_MINE:
			return true
	return false


## Placement click. With a builder unit this queues a BuildOrder (walk there, then build);
## `queue` (Shift/Ctrl) appends instead of replacing the current orders. Without a unit
## (headless build sandboxes) the structure is placed immediately.
func request_build(building_key: String, anchor_cell: Vector2i, queue := false) -> void:
	if _is_net_server():
		_server_request_build(_local_peer_id(), building_key, anchor_cell, queue)
	else:
		_rpc_request_build.rpc_id(1, building_key, anchor_cell, queue)


@rpc("any_peer", "reliable")
func _rpc_request_build(building_key: String, anchor_cell: Vector2i, queue: bool) -> void:
	if not multiplayer.is_server():
		return
	_server_request_build(GameManager.sender_id(multiplayer), building_key, anchor_cell, queue)


## Host. Validates what can be known at click time (Runner, site free apart from the builder,
## affordable now, mine cap incl. queued mines), then hands the order to the builder's unit.
## Crystals are spent only when the structure is actually placed (place_now).
func _server_request_build(peer_id: int, building_key: String, anchor_cell: Vector2i, queue: bool) -> void:
	if not multiplayer.is_server() or not _can_build(peer_id):
		return
	var def := def_for(building_key)
	if def == null:
		return
	var unit := builder_unit(peer_id)
	if unit == null:
		place_now(peer_id, building_key, anchor_cell)
		return
	if building_key == "crystal_mine" and (owns_crystal_mine(peer_id) or _has_queued(peer_id, "crystal_mine")):
		GameLog.info("CONSTRUCTION", "peer %d blocked — already owns a Crystal Mine" % peer_id)
		return
	if GameManager.crystals_for(peer_id) < def.cost_for_level(1):
		return
	var space := get_viewport().world_2d.direct_space_state
	if not validator.can_place(anchor_cell, def.footprint, space, _builder_exclude(peer_id)):
		return
	unit.server_queue_build(building_key, anchor_cell, queue)


## Host. Places the structure now if everything checks out, paying its level 1 cost.
## Called by Unit.server_build_tick once the builder stands next to the site.
func place_now(peer_id: int, building_key: String, anchor_cell: Vector2i) -> PlaceResult:
	if not multiplayer.is_server() or not _can_build(peer_id):
		return PlaceResult.REJECTED
	var def := def_for(building_key)
	if def == null or not grid.contains_footprint(anchor_cell, def.footprint):
		return PlaceResult.REJECTED
	if building_key == "crystal_mine" and owns_crystal_mine(peer_id):
		GameLog.info("CONSTRUCTION", "peer %d blocked — already owns a Crystal Mine" % peer_id)
		return PlaceResult.REJECTED
	var space := get_viewport().world_2d.direct_space_state
	if not validator.can_place(anchor_cell, def.footprint, space):
		return PlaceResult.BLOCKED
	if not GameManager.try_spend_crystals(peer_id, def.cost_for_level(1)):
		GameLog.info("CONSTRUCTION", "peer %d cannot afford %s any more" % [peer_id, building_key])
		return PlaceResult.REJECTED
	var building_id := _next_building_id
	_next_building_id += 1
	building_spawner.spawn({
		"id": building_id,
		"key": building_key,
		"anchor_cell": anchor_cell,
		"owner_peer_id": peer_id,
	})
	GameLog.info("CONSTRUCTION", "peer %d built %s at %s" % [peer_id, building_key, anchor_cell])
	return PlaceResult.PLACED


## Placement ignores the builder's own body: it walks off the footprint before building.
func _builder_exclude(peer_id: int) -> Array[RID]:
	var exclude: Array[RID] = []
	var unit := builder_unit(peer_id)
	if unit != null:
		exclude.append(unit.get_rid())
	return exclude


func _has_queued(peer_id: int, building_key: String) -> bool:
	var unit := builder_unit(peer_id)
	return unit != null and unit.has_queued_build(building_key)


func _spawn_building(data: Dictionary) -> Node:
	var scene := scene_for(str(data.key))
	if scene == null:
		return null
	var building := scene.instantiate() as Building
	building.name = "B%d" % int(data.id)
	building.anchor_cell = data.anchor_cell
	building.owner_peer_id = int(data.owner_peer_id)
	building.grid = grid
	return building


func _can_build(peer_id: int) -> bool:
	## Same gate as HudMode / BuildingPanel — keep destroy/upgrade/build in sync.
	return HudMode.is_active_runner(peer_id)


## `pick` is a BuildingDef.TowerPath index for a Tower and a BuildingDef.HealPath index for a
## Heal Tower; both kinds require one. Wall and Crystal Mine ignore it, so their callers keep
## using the single-argument form.
func request_upgrade(building_name: String, pick := -1) -> void:
	if _is_net_server():
		_server_upgrade(_local_peer_id(), building_name, pick)
	else:
		_rpc_request_upgrade.rpc_id(1, building_name, pick)


@rpc("any_peer", "reliable")
func _rpc_request_upgrade(building_name: String, pick: int) -> void:
	if not multiplayer.is_server():
		return
	_server_upgrade(GameManager.sender_id(multiplayer), building_name, pick)


func _server_upgrade(peer_id: int, building_name: String, pick := -1) -> void:
	if not multiplayer.is_server() or not _can_build(peer_id):
		return
	var building := buildings_root.get_node_or_null(building_name) as Building
	if building == null or building.owner_peer_id != peer_id or not building.can_upgrade():
		return
	var needs_pick := building.upgrade_requires_pick()
	if needs_pick and not building.is_valid_upgrade_pick(pick):
		## Every Tower / Heal Tower level grants a stat path. Reject before spending anything.
		GameLog.info(
			"CONSTRUCTION",
			"peer %d sent upgrade for %s without a valid pick (%d)" % [peer_id, building_name, pick]
		)
		return
	var cost := building.next_upgrade_cost()
	if not GameManager.try_spend_crystals(peer_id, cost):
		return
	## Queue the pick only once the Crystals are actually gone — never half-apply. It takes
	## effect when the upgrade completes, together with the new level.
	if needs_pick:
		building.queue_upgrade_pick(pick)
	var next_level := building.level + 1
	building.begin_upgrade()
	GameLog.info("CONSTRUCTION", "peer %d upgraded %s to level %d" % [peer_id, building_name, next_level])


## Heal Tower focus (RMB on an own Wall while the Heal Tower is selected). `wall_name` ""
## clears it: the tower goes back to healing the nearest damaged Wall.
func request_heal_focus(tower_name: String, wall_name: String) -> void:
	if _is_net_server():
		_server_heal_focus(_local_peer_id(), tower_name, wall_name)
	else:
		_rpc_request_heal_focus.rpc_id(1, tower_name, wall_name)


@rpc("any_peer", "reliable")
func _rpc_request_heal_focus(tower_name: String, wall_name: String) -> void:
	if not multiplayer.is_server():
		return
	_server_heal_focus(GameManager.sender_id(multiplayer), tower_name, wall_name)


## Host. Own Heal Tower only; the wall must be an own Wall in its heal radius.
func _server_heal_focus(peer_id: int, tower_name: String, wall_name: String) -> void:
	if not multiplayer.is_server() or not _can_build(peer_id):
		return
	var tower := buildings_root.get_node_or_null(tower_name) as Building
	if tower == null or tower.owner_peer_id != peer_id or not tower.is_heal_tower():
		return
	var wall: Building = null
	if not wall_name.is_empty():
		wall = buildings_root.get_node_or_null(wall_name) as Building
		if wall == null:
			return
	if tower.set_heal_focus(wall):
		GameLog.info("CONSTRUCTION", "peer %d set heal focus of %s to %s" % [
			peer_id, tower_name, wall_name if not wall_name.is_empty() else "(nearest)"
		])


func request_destroy(building_name: String) -> void:
	if _is_net_server():
		_server_destroy(_local_peer_id(), building_name)
	else:
		_rpc_request_destroy.rpc_id(1, building_name)


@rpc("any_peer", "reliable")
func _rpc_request_destroy(building_name: String) -> void:
	if not multiplayer.is_server():
		return
	_server_destroy(GameManager.sender_id(multiplayer), building_name)


func _server_destroy(peer_id: int, building_name: String) -> void:
	if not multiplayer.is_server():
		return
	if not _can_build(peer_id):
		return
	var building := buildings_root.get_node_or_null(building_name) as Building
	if building == null or building.owner_peer_id != peer_id:
		return
	GameLog.info("CONSTRUCTION", "peer %d destroyed %s" % [peer_id, building_name])
	## Selection clears via Building._exit_tree → SelectionManager.notify_entity_removed.
	building.queue_free()


func _is_net_server() -> bool:
	return is_inside_tree() and multiplayer != null and multiplayer.is_server()


func _local_peer_id() -> int:
	return GameManager.local_peer_id()

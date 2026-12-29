class_name ConstructionManager
extends Node
## Host-authoritative build / upgrade / destroy requests for Runner structures.
## Ghost preview + cost/footprint validation run client-side too (see building.README.md
## §4); only the host actually spends Crystals and spawns / frees Building nodes.

const WALL_SCENE := preload("res://src/buildings/wall.tscn")
const TOWER_SCENE := preload("res://src/buildings/tower.tscn")
const MINE_SCENE := preload("res://src/buildings/crystal_mine.tscn")
const HEAL_TOWER_SCENE := preload("res://src/buildings/heal_tower.tscn")
const RESEARCH_CENTER_SCENE := preload("res://src/buildings/research_center.tscn")
const EXTRACTOR_SCENE := preload("res://src/buildings/crystal_extractor.tscn")
const COLLECTOR_HUB_SCENE := preload("res://src/buildings/collector_hub.tscn")

const DRONE_SCENE := preload("res://src/economy/minerals/collector_drone.tscn")

const WALL_DEF: BuildingDef = preload("res://balance/buildings/wall.tres")
const TOWER_DEF: BuildingDef = preload("res://balance/buildings/tower.tres")
const MINE_DEF: BuildingDef = preload("res://balance/buildings/crystal_mine.tres")
const HEAL_TOWER_DEF: BuildingDef = preload("res://balance/buildings/heal_tower.tres")
const RESEARCH_CENTER_DEF: BuildingDef = preload("res://balance/buildings/research_center.tres")
const EXTRACTOR_DEF: BuildingDef = preload("res://balance/buildings/crystal_extractor.tres")
const COLLECTOR_HUB_DEF: BuildingDef = preload("res://balance/buildings/collector_hub.tres")

const EXTRACTOR := "crystal_extractor"
const COLLECTOR_HUB := "collector_hub"
## Spawn key of the drones a Collector Hub builds; they live beside the structures.
const COLLECTOR_DRONE := "collector_drone"

## 64 px since the 2026-12-02 rescale (was 48): a ramp gate takes 2–3 Walls.
const CELL_SIZE := 64.0
## A Wall snaps to a ramp slot whose centre is this close to the cursor (share of a cell).
const SLOT_SNAP := 0.75

var grid := BuildGrid.new(
	CELL_SIZE,
	PlateauMap.world_bounds().position,
	Rect2i(0, 0, int(PlateauMap.world_bounds().size.x / CELL_SIZE), int(PlateauMap.world_bounds().size.y / CELL_SIZE))
)
var validator := PlacementValidator.new(grid)

var _next_building_id := 1

@onready var buildings_root: Node2D = %BuildingsRoot
@onready var building_spawner: MultiplayerSpawner = %BuildingSpawner


func _ready() -> void:
	add_to_group("construction_manager")
	## WP-39: nothing is built in the Item Shop sanctuary (host check, ghost and raster alike).
	validator.no_build_zones = func() -> Array[Rect2]: return ItemShop.sanctuary_zones(get_tree())
	building_spawner.spawn_function = _spawn_building
	add_ramp_slots(ArenaMap.find_in(get_tree()))


## Walls also fit across the top of every ramp, off the raster (docs/construction.README.md §2.1).
## Runs on every peer; the slots come from the map, so all of them agree on the keys.
func add_ramp_slots(map: ArenaMap) -> void:
	if map == null:
		return
	for ramp in range(1, map.ramp_count() + 1):
		var places := map.ramp_top_slots(ramp, grid.cell_size)
		for i in places.size():
			grid.add_slot(ramp, i, places[i].origin, places[i].get_rotation())


## The anchor a click at `world` means for this structure: a ramp slot near the cursor for a
## Wall, else the raster cell.
func snap_anchor(building_key: String, world: Vector2) -> Vector2i:
	var def := def_for(building_key)
	var cell := grid.snap_anchor_cell(world, def.footprint if def != null else Vector2i.ONE)
	if def == null or def.kind != BuildingDef.Kind.WALL:
		return cell
	return grid.nearest_slot(world, grid.cell_size * SLOT_SNAP, cell)


## Ramp slots are for Walls only.
func _fits_slot(def: BuildingDef, anchor_cell: Vector2i) -> bool:
	return def.kind == BuildingDef.Kind.WALL or not grid.is_slot(anchor_cell)


## Building key of an Extractor tier: "crystal_extractor_3". The tier travels inside the key, so
## build orders and requests need nothing extra.
static func extractor_key(tier: int) -> String:
	return "%s_%d" % [EXTRACTOR, tier]


## The key without its tier: "crystal_extractor_3" -> "crystal_extractor"; "" for a tier that does
## not exist (keys come from clients).
static func base_key(building_key: String) -> String:
	if not building_key.begins_with(EXTRACTOR + "_"):
		return building_key
	var tier := building_key.trim_prefix(EXTRACTOR + "_")
	return EXTRACTOR if tier.is_valid_int() and int(tier) >= 1 and int(tier) <= EXTRACTOR_DEF.max_level else ""


## Level a structure is placed at: the tier in the key, else 1.
static func level_for(building_key: String) -> int:
	return int(building_key.trim_prefix(EXTRACTOR + "_")) if building_key.begins_with(EXTRACTOR + "_") else 1


## Crystals placing it costs.
static func placement_cost(building_key: String) -> float:
	var def := def_for(building_key)
	return def.cost_for_level(level_for(building_key)) if def != null else 0.0


static func scene_for(building_key: String) -> PackedScene:
	match base_key(building_key):
		"wall":
			return WALL_SCENE
		"tower":
			return TOWER_SCENE
		"crystal_mine":
			return MINE_SCENE
		"heal_tower":
			return HEAL_TOWER_SCENE
		"research_center":
			return RESEARCH_CENTER_SCENE
		EXTRACTOR:
			return EXTRACTOR_SCENE
		COLLECTOR_HUB:
			return COLLECTOR_HUB_SCENE
	return null


static func def_for(building_key: String) -> BuildingDef:
	match base_key(building_key):
		"wall":
			return WALL_DEF
		"tower":
			return TOWER_DEF
		"crystal_mine":
			return MINE_DEF
		"heal_tower":
			return HEAL_TOWER_DEF
		"research_center":
			return RESEARCH_CENTER_DEF
		EXTRACTOR:
			return EXTRACTOR_DEF
		COLLECTOR_HUB:
			return COLLECTOR_HUB_DEF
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
	if def == null or not _fits_slot(def, anchor_cell):
		return false
	var peer_id := _local_peer_id()
	if is_capped(peer_id, building_key, true) or not is_researched(peer_id, building_key):
		return false
	var space := get_viewport().world_2d.direct_space_state
	return validator.can_place(anchor_cell, def.footprint, space, _builder_exclude(peer_id))


## Build raster (local presentation): can a 1×1 footprint go on `cell` right now? Same rules as
## placement (map bounds, terrain, structures, units) except the builder's own body and caps.
func cell_buildable(cell: Vector2i) -> bool:
	var space := get_viewport().world_2d.direct_space_state
	return validator.can_place(cell, Vector2i.ONE, space, _builder_exclude(_local_peer_id()))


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
	return owned_of_kind(peer_id, BuildingDef.Kind.CRYSTAL_MINE) != null


## One Research Center per player (WP-27 F-1), same counting rule as the Crystal Mine.
func owns_research_center(peer_id: int) -> bool:
	return owned_of_kind(peer_id, BuildingDef.Kind.RESEARCH_CENTER) != null


## The player's Research Center (or null).
func research_center_for(peer_id: int) -> Building:
	return owned_of_kind(peer_id, BuildingDef.Kind.RESEARCH_CENTER)


## First owned structure of `kind` still in the tree (not queued for deletion), or null.
func owned_of_kind(peer_id: int, kind: BuildingDef.Kind) -> Building:
	var tree := get_tree()
	if tree == null:
		return null
	for node in tree.get_nodes_in_group("buildings"):
		if not node is Building:
			continue
		var building := node as Building
		if building.owner_peer_id != peer_id or building.def == null or building.is_queued_for_deletion():
			continue
		if building.def.kind == kind:
			return building
	return null


## Highest level among the finished structures of `kind` this player owns; 0 = none.
func best_level(peer_id: int, kind: BuildingDef.Kind) -> int:
	var best := 0
	for node in get_tree().get_nodes_in_group("buildings"):
		var building := node as Building
		if building == null or building.def == null or building.owner_peer_id != peer_id \
				or building.def.kind != kind or building.is_queued_for_deletion() or not building.is_alive() \
				or building.state == Building.State.UNDER_CONSTRUCTION:
			continue
		best = maxi(best, building.level)
	return best


## The buildings this player still lacks before `def` can be raised to `level` (host rule and
## building panel alike).
func unmet_requirements(peer_id: int, def: BuildingDef, level: int) -> Array[BuildingRequirement]:
	var missing: Array[BuildingRequirement] = []
	for line in def.requirements_for_level(level):
		if best_level(peer_id, line.needs) < line.needs_level:
			missing.append(line)
	return missing


## Extractor tiers and Collector Hubs have to be researched first; everything else is free to build.
static func is_researched(peer_id: int, building_key: String) -> bool:
	match base_key(building_key):
		EXTRACTOR:
			return GameManager.research_level(peer_id, ResearchCatalog.CRYSTAL_EXTRACTORS) >= level_for(building_key)
		COLLECTOR_HUB:
			return GameManager.research_level(peer_id, ResearchCatalog.MINERAL_COLLECTORS) > 0
	return true


## How many structures of this kind a player may own at once; -1 = any number.
static func limit_for(peer_id: int, building_key: String) -> int:
	match base_key(building_key):
		"crystal_mine", "research_center":
			return 1
		EXTRACTOR:
			## Not EXTRACTOR_DEF.extractor_limit: GDScript would freeze that at compile time and the
			## sandbox could not tune it.
			return def_for(EXTRACTOR).extractor_limit
		COLLECTOR_HUB:
			var research := ResearchCatalog.get_def(ResearchCatalog.MINERAL_COLLECTORS)
			return int(research.value(GameManager.research_level(peer_id, research.id)))
	return -1


func count_owned(peer_id: int, kind: BuildingDef.Kind) -> int:
	var count := 0
	for node in get_tree().get_nodes_in_group("buildings"):
		var building := node as Building
		if building != null and building.def != null and building.owner_peer_id == peer_id \
				and building.def.kind == kind and not building.is_queued_for_deletion():
			count += 1
	return count


## Structures with a limit per player: the Crystal Mine and the Research Center (one), Extractors
## and Collector Hubs (limit_for). `include_queued` also counts sites the builder has queued but not
## placed yet.
func is_capped(peer_id: int, building_key: String, include_queued: bool) -> bool:
	if building_key == "crystal_mine":
		return owns_crystal_mine(peer_id) or (include_queued and _has_queued(peer_id, "crystal_mine"))
	if building_key == "research_center":
		return owns_research_center(peer_id) or (include_queued and _has_queued(peer_id, "research_center"))
	var limit := limit_for(peer_id, building_key)
	if limit >= 0:
		var count := count_owned(peer_id, def_for(building_key).kind)
		var unit := builder_unit(peer_id) if include_queued else null
		if unit != null:
			count += unit.queued_builds(base_key(building_key))
		return count >= limit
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
	if def == null or not _fits_slot(def, anchor_cell):
		return
	var unit := builder_unit(peer_id)
	if unit == null:
		place_now(peer_id, building_key, anchor_cell)
		return
	if is_capped(peer_id, building_key, true):
		GameLog.info("CONSTRUCTION", "peer %d blocked — already owns a %s" % [peer_id, def.display_name])
		return
	if not is_researched(peer_id, building_key):
		return
	if GameManager.crystals_for(peer_id) < placement_cost(building_key):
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
	if def == null or not _fits_slot(def, anchor_cell) or not grid.contains_footprint(anchor_cell, def.footprint):
		return PlaceResult.REJECTED
	if not is_researched(peer_id, building_key):
		return PlaceResult.REJECTED
	if is_capped(peer_id, building_key, false):
		GameLog.info("CONSTRUCTION", "peer %d blocked — already owns a %s" % [peer_id, def.display_name])
		return PlaceResult.REJECTED
	var space := get_viewport().world_2d.direct_space_state
	if not validator.can_place(anchor_cell, def.footprint, space):
		return PlaceResult.BLOCKED
	if not GameManager.try_spend_crystals(peer_id, placement_cost(building_key)):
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
	GameManager.match_stats.add(peer_id, MatchStats.Stat.BUILT)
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
	if str(data.key) == COLLECTOR_DRONE:
		var drone := DRONE_SCENE.instantiate() as CollectorDrone
		drone.name = "D%d" % int(data.id)
		drone.def = COLLECTOR_HUB_DEF
		drone.owner_peer_id = int(data.owner_peer_id)
		drone.position = data.position
		return drone
	var scene := scene_for(str(data.key))
	if scene == null:
		return null
	var building := scene.instantiate() as Building
	building.name = "B%d" % int(data.id)
	building.anchor_cell = data.anchor_cell
	building.owner_peer_id = int(data.owner_peer_id)
	building.start_level = level_for(str(data.key))
	building.grid = grid
	return building


func _can_build(peer_id: int) -> bool:
	## Same gate as HudMode / BuildingPanel — keep destroy/upgrade/build in sync.
	return HudMode.is_active_runner(peer_id)


## Plain upgrade for every kind (WP-33 R-6: the Tower / Heal Tower stat picks are gone — a
## level raises HP and, for those two, damage / heal by 15 %).
func request_upgrade(building_name: String) -> void:
	if _is_net_server():
		_server_upgrade(_local_peer_id(), building_name)
	else:
		_rpc_request_upgrade.rpc_id(1, building_name)


@rpc("any_peer", "reliable")
func _rpc_request_upgrade(building_name: String) -> void:
	if not multiplayer.is_server():
		return
	_server_upgrade(GameManager.sender_id(multiplayer), building_name)


func _server_upgrade(peer_id: int, building_name: String) -> void:
	if not multiplayer.is_server() or not _can_build(peer_id):
		return
	var building := buildings_root.get_node_or_null(building_name) as Building
	if building == null or building.owner_peer_id != peer_id or not building.can_upgrade():
		return
	if not unmet_requirements(peer_id, building.def, building.level + 1).is_empty():
		return
	if not GameManager.try_spend(peer_id, building.next_upgrade_cost(), building.next_upgrade_minerals()):
		return
	var next_level := building.level + 1
	building.begin_upgrade()
	GameLog.info("CONSTRUCTION", "peer %d upgraded %s to level %d" % [peer_id, building_name, next_level])


## Orders one drone from an own Collector Hub (DroneFactory).
func request_drone(hub_name: String) -> void:
	if _is_net_server():
		_server_drone(_local_peer_id(), hub_name)
	else:
		_rpc_request_drone.rpc_id(1, hub_name)


@rpc("any_peer", "reliable")
func _rpc_request_drone(hub_name: String) -> void:
	if not multiplayer.is_server():
		return
	_server_drone(GameManager.sender_id(multiplayer), hub_name)


## Host. Returns true when the drone was paid for and queued.
func _server_drone(peer_id: int, hub_name: String) -> bool:
	if not multiplayer.is_server() or not _can_build(peer_id):
		return false
	var hub := buildings_root.get_node_or_null(hub_name) as Building
	if hub == null or hub.owner_peer_id != peer_id or not hub.is_collector_hub():
		return false
	return hub.drone_factory().server_order()


## Host. A finished drone leaves its Hub.
func spawn_drone(hub: Building) -> CollectorDrone:
	var id := _next_building_id
	_next_building_id += 1
	GameLog.info("CONSTRUCTION", "%s finished a drone for peer %d" % [hub.name, hub.owner_peer_id])
	return building_spawner.spawn({
		"id": id,
		"key": COLLECTOR_DRONE,
		"owner_peer_id": hub.owner_peer_id,
		"position": hub.global_position + Vector2.DOWN * CollectorDrone.UNLOAD_DISTANCE,
	}) as CollectorDrone


## Tower specialization (WP-27 U-5): once per Tower, free, never switched; needs the matching
## research (Building.can_specialize). `spec` is a BuildingDef.TowerSpec value.
func request_specialize(building_name: String, spec: int) -> void:
	if _is_net_server():
		_server_specialize(_local_peer_id(), building_name, spec)
	else:
		_rpc_request_specialize.rpc_id(1, building_name, spec)


@rpc("any_peer", "reliable")
func _rpc_request_specialize(building_name: String, spec: int) -> void:
	if not multiplayer.is_server():
		return
	_server_specialize(GameManager.sender_id(multiplayer), building_name, spec)


## Host. Returns true when the Tower took the specialization.
func _server_specialize(peer_id: int, building_name: String, spec: int) -> bool:
	if not multiplayer.is_server() or not _can_build(peer_id):
		return false
	var tower := buildings_root.get_node_or_null(building_name) as Building
	if tower == null or tower.owner_peer_id != peer_id:
		return false
	if not Building.can_specialize(tower, spec, GameManager.research_levels(peer_id)):
		return false
	tower.tower_spec = spec
	GameLog.info("CONSTRUCTION", "peer %d specialized %s as %s" % [
		peer_id, building_name, BuildingDef.TowerSpec.keys()[spec]
	])
	return true


## Research (WP-27 F-4 / F-5): start the next level of `research_id` in the own Research Center
## `center_name`. The host checks owner, tier, requirement, max level, busy and Crystals
## (ResearchLab.start_status / server_start).
func request_start_research(center_name: String, research_id: String) -> void:
	if _is_net_server():
		_server_start_research(_local_peer_id(), center_name, research_id)
	else:
		_rpc_request_start_research.rpc_id(1, center_name, research_id)


@rpc("any_peer", "reliable")
func _rpc_request_start_research(center_name: String, research_id: String) -> void:
	if not multiplayer.is_server():
		return
	_server_start_research(GameManager.sender_id(multiplayer), center_name, research_id)


## Host. Returns true when the research started.
func _server_start_research(peer_id: int, center_name: String, research_id: String) -> bool:
	var lab := _own_lab(peer_id, center_name)
	return lab != null and lab.server_start(research_id)


## The owner cancels the running research of `center_name` (refunds research_cancel_refund).
func request_cancel_research(center_name: String) -> void:
	if _is_net_server():
		_server_cancel_research(_local_peer_id(), center_name)
	else:
		_rpc_request_cancel_research.rpc_id(1, center_name)


@rpc("any_peer", "reliable")
func _rpc_request_cancel_research(center_name: String) -> void:
	if not multiplayer.is_server():
		return
	_server_cancel_research(GameManager.sender_id(multiplayer), center_name)


## Host. Returns the refund (0 when nothing ran or the request was invalid).
func _server_cancel_research(peer_id: int, center_name: String) -> float:
	var lab := _own_lab(peer_id, center_name)
	return lab.server_cancel() if lab != null else 0.0


## Host. The ResearchLab of `peer_id`'s own Research Center named `center_name`, else null.
func _own_lab(peer_id: int, center_name: String) -> ResearchLab:
	if not multiplayer.is_server() or not _can_build(peer_id):
		return null
	var center := buildings_root.get_node_or_null(center_name) as Building
	if center == null or center.owner_peer_id != peer_id or not center.is_research_center():
		return null
	return center.research_lab()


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


## Tower attack focus (RMB on a Hunter while own Tower(s) are selected). `hunter_name` ""
## clears it: the tower goes back to shooting the nearest Hunter.
func request_attack_focus(tower_name: String, hunter_name: String) -> void:
	if _is_net_server():
		_server_attack_focus(_local_peer_id(), tower_name, hunter_name)
	else:
		_rpc_request_attack_focus.rpc_id(1, tower_name, hunter_name)


@rpc("any_peer", "reliable")
func _rpc_request_attack_focus(tower_name: String, hunter_name: String) -> void:
	if not multiplayer.is_server():
		return
	_server_attack_focus(GameManager.sender_id(multiplayer), tower_name, hunter_name)


## Host. Own Tower only; the target must be an attackable Hunter in its attack range.
func _server_attack_focus(peer_id: int, tower_name: String, hunter_name: String) -> void:
	if not multiplayer.is_server() or not _can_build(peer_id):
		return
	var tower := buildings_root.get_node_or_null(tower_name) as Building
	if tower == null or tower.owner_peer_id != peer_id or not tower.is_tower():
		return
	var hunter: Unit = null
	if not hunter_name.is_empty():
		for node in get_tree().get_nodes_in_group("units"):
			if str(node.name) == hunter_name and node is Unit:
				hunter = node as Unit
				break
		if hunter == null:
			return
	if tower.set_attack_focus(hunter):
		GameLog.info("CONSTRUCTION", "peer %d set attack focus of %s to %s" % [
			peer_id, tower_name, hunter_name if not hunter_name.is_empty() else "(nearest)"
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
	## A Hunter who hit it within the deny window still gets his bounty (WP-32 H-22).
	building.server_demolish()


func _is_net_server() -> bool:
	return is_inside_tree() and multiplayer != null and multiplayer.is_server()


func _local_peer_id() -> int:
	return GameManager.local_peer_id()

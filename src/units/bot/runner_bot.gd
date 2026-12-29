class_name RunnerBot
extends RefCounted
## Plays a Runner on the host (GameManager.is_ai): takes a plateau, closes its ramp, builds a Mine
## and Towers, upgrades, repairs, and runs when the Hunter gets through. It uses the same host
## functions a player's request ends in, so it pays and waits like everybody else.
## What to buy and where to run is decided by RunnerBotBrain.

const THINK_SECONDS := 0.5
## Runs when the Hunter is this close without a cliff or Walls in between, or this close at all.
const DANGER := 420.0
const TOO_CLOSE := 150.0
## Goes back to building when the Hunter was further away than this for CALM_SECONDS.
const SAFE := 800.0
const CALM_SECONDS := 2.0
const RUN_SECONDS := 1.2
## Towers stand this far from the middle of the ramp top (px), so they reach the Hunter there.
const TOWER_DISTANCE := 170.0
## Cells searched around a wanted place.
const SEARCH_CELLS := 7
## A site that did not work out is not tried again for this long.
const RETRY_SECONDS := 8.0
## A build order that takes longer is given up (the way is closed) and its site is left alone.
const ORDER_SECONDS := 12.0

var home := 0 ## 1-based plateau, 0 = none yet.

var _unit: Unit
var _wait := 0.0
var _clock := 0.0
var _calm := CALM_SECONDS
var _running := false
var _run_wait := 0.0
var _order_until := 0.0
var _order_site := Vector2i.MAX
var _bad_sites := {}
## Building key -> clock time before which no new site is searched.
var _no_room_until := {}


func _init(unit: Unit) -> void:
	_unit = unit
	## Bots do not all think in the same frame.
	_wait = randf() * THINK_SECONDS


func tick(delta: float) -> void:
	_clock += delta
	_run_wait -= delta
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = THINK_SECONDS
	var manager := _unit.get_tree().get_first_node_in_group("construction_manager") as ConstructionManager
	var map := ArenaMap.find_in(_unit.get_tree())
	if manager == null or map == null or map.ramp_count() == 0:
		return
	var running := _flee(map)
	if home == 0 or (_home_lost(map) and not running):
		home = _choose_home(map)
	## An upgrade needs nobody on the spot: also bought on the run and while mending.
	var purchase := _next_purchase(manager, map)
	if purchase.get("action", "") == "upgrade":
		manager._server_upgrade(_unit.peer_id, purchase.name)
	if running:
		return
	if _unit.queued_command_count() > 0:
		if _clock > _order_until:
			_unit._clear_command_queue()
			_unit.movement.clear_order()
			_bad_sites[_order_site] = true
		return
	if map.plateau_at(_unit.global_position) != home:
		if not _unit.movement.has_order():
			_unit._server_direct_move(map.plateau_point(home))
		return
	if _repair():
		return
	if purchase.get("action", "") == "build":
		_build(manager, map, purchase.key)


## --- Danger -----------------------------------------------------------------------------

func _hunter() -> Unit:
	var best: Unit = null
	for node in _unit.get_tree().get_nodes_in_group("units"):
		var other := node as Unit
		if other != null and other.role() == RoleConfig.Role.HUNTER and other.is_alive() and (best == null \
				or _distance(other) < _distance(best)):
			best = other
	return best


func _distance(other: Node2D) -> float:
	return other.global_position.distance_to(_unit.global_position)


## True while running away; nothing else happens then.
func _flee(map: ArenaMap) -> bool:
	var hunter := _hunter()
	if hunter == null:
		_running = false
		return false
	var distance := _distance(hunter)
	_calm = _calm + THINK_SECONDS if distance > SAFE else 0.0
	var same_level := map.plateau_at(hunter.global_position) == map.plateau_at(_unit.global_position)
	if distance < TOO_CLOSE or (same_level and distance < DANGER):
		_running = true
	elif _calm >= CALM_SECONDS:
		_running = false
	if not _running:
		return false
	if _run_wait <= 0.0:
		_run_wait = RUN_SECONDS
		var places: Array[Vector2] = []
		for plateau in range(1, map.ramp_count() + 1):
			places.append(map.plateau_point(plateau))
		places.append_array(map.runner_spawn_positions(4))
		_unit._server_direct_move(RunnerBotBrain.escape_place(_unit.global_position, hunter.global_position, places))
	return true


## --- Home -------------------------------------------------------------------------------

## The Hunter sits in it: time for another plateau.
func _home_lost(map: ArenaMap) -> bool:
	var hunter := _hunter()
	return hunter != null and map.plateau_at(hunter.global_position) == home


## The nearest plateau nobody else lives on, away from the Hunter.
func _choose_home(map: ArenaMap) -> int:
	var hunter := _hunter()
	var best := 1
	var best_score := INF
	for plateau in range(1, map.ramp_count() + 1):
		var place := map.plateau_point(plateau)
		var score := _unit.global_position.distance_to(place)
		if hunter != null:
			score += maxf(2500.0 - hunter.global_position.distance_to(place), 0.0)
		if _is_taken(map, plateau):
			score += 10000.0
		if score < best_score:
			best_score = score
			best = plateau
	return best


func _is_taken(map: ArenaMap, plateau: int) -> bool:
	for node in _unit.get_tree().get_nodes_in_group("units"):
		var other := node as Unit
		if other == null or other == _unit or other.role() != RoleConfig.Role.RUNNER or not other.is_alive():
			continue
		if map.plateau_at(other.global_position) == plateau \
				or (other.runner_bot() != null and other.runner_bot().home == plateau):
			return true
	for node in _unit.get_tree().get_nodes_in_group("buildings"):
		var building := node as Building
		if building != null and building.owner_peer_id != _unit.peer_id \
				and map.plateau_at(building.global_position) == plateau:
			return true
	return false


## --- Repair -----------------------------------------------------------------------------

## Mends the most damaged own structure; true while at it.
func _repair() -> bool:
	if _unit.is_repairing():
		return true
	var worst: Building = null
	var worst_share := 0.85
	for building in _own_buildings():
		if not RepairSkill.can_repair(_unit, building) or building.max_health <= 0.0 or _distance(building) > SAFE:
			continue
		var share := building.health.current / building.max_health
		if share < worst_share:
			worst_share = share
			worst = building
	if worst == null:
		return false
	_unit._server_begin_repair(worst)
	return true


func _own_buildings() -> Array[Building]:
	var own: Array[Building] = []
	for node in _unit.get_tree().get_nodes_in_group("buildings"):
		var building := node as Building
		if building != null and building.def != null and building.owner_peer_id == _unit.peer_id \
				and not building.is_queued_for_deletion():
			own.append(building)
	return own


## --- Building ---------------------------------------------------------------------------

func _next_purchase(manager: ConstructionManager, map: ArenaMap) -> Dictionary:
	var owned := {}
	var slots := _wall_slots(manager, map)
	for building in _own_buildings():
		var key := BuildingIcons.key_for_kind(building.def.kind)
		if key == "wall" and not slots.has(building.anchor_cell):
			continue ## It closes the ramp of another plateau.
		(owned.get_or_add(key, []) as Array).append({
			"name": str(building.name), "level": building.level, "busy": building.state != Building.State.IDLE,
		})
	return RunnerBotBrain.next_purchase(owned, slots.size(), _is_blocked.bind(manager))


## Walks to a free site and builds there, once the Crystals are there.
func _build(manager: ConstructionManager, map: ArenaMap, key: String) -> void:
	if GameManager.crystals_for(_unit.peer_id) < ConstructionManager.placement_cost(key):
		return
	var anchor := _open_gate_slot(manager, map) if key == "wall" else _site(manager, map, key)
	if anchor != Vector2i.MAX:
		manager._server_request_build(_unit.peer_id, key, anchor, false)
		_order_until = _clock + ORDER_SECONDS
		_order_site = anchor
	if _unit.queued_command_count() == 0:
		_no_room_until[key] = _clock + RETRY_SECONDS


func _open_gate_slot(manager: ConstructionManager, map: ArenaMap) -> Vector2i:
	var taken := {}
	for node in _unit.get_tree().get_nodes_in_group("buildings"):
		if node is Building:
			taken[(node as Building).anchor_cell] = true
	for slot in _wall_slots(manager, map):
		if not taken.has(slot):
			return slot
	return Vector2i.MAX


func _is_blocked(key: String, level: int, manager: ConstructionManager) -> bool:
	var def := ConstructionManager.def_for(key)
	if level > def.max_level or not manager.unmet_requirements(_unit.peer_id, def, level).is_empty():
		return true
	if def.minerals_for_level(level) > GameManager.minerals_for(_unit.peer_id):
		return true
	return level == 1 and _clock < float(_no_room_until.get(key, 0.0))


## Anchors of the Walls that close the home ramp.
func _wall_slots(manager: ConstructionManager, map: ArenaMap) -> Array[Vector2i]:
	var slots: Array[Vector2i] = []
	for place in map.ramp_top_slots(home, manager.grid.cell_size):
		slots.append(manager.snap_anchor("wall", place.origin))
	return slots


## A free site on the home plateau: Towers near the ramp, the rest in the back.
func _site(manager: ConstructionManager, map: ArenaMap, key: String) -> Vector2i:
	var gates := map.ramp_top_slots(home, manager.grid.cell_size)
	var middle := map.plateau_point(home)
	if gates.is_empty():
		return Vector2i.MAX
	var gate := gates[gates.size() / 2].origin
	var inward := (middle - gate).normalized()
	var wanted := gate + inward * TOWER_DISTANCE if key == "tower" else middle + inward * TOWER_DISTANCE * 0.5
	var def := ConstructionManager.def_for(key)
	var centre := manager.grid.snap_anchor_cell(wanted, def.footprint)
	var space := _unit.get_viewport().world_2d.direct_space_state
	var exclude := manager._builder_exclude(_unit.peer_id)
	var best := Vector2i.MAX
	var best_distance := INF
	for x in range(-SEARCH_CELLS, SEARCH_CELLS + 1):
		for y in range(-SEARCH_CELLS, SEARCH_CELLS + 1):
			var anchor := centre + Vector2i(x, y)
			var rect := manager.grid.footprint_world_rect(anchor, def.footprint)
			var distance := rect.get_center().distance_to(wanted)
			## The way from the ramp stays open.
			if distance >= best_distance or _bad_sites.has(anchor) or rect.get_center().distance_to(gate) < TOWER_DISTANCE * 0.7:
				continue
			if not _is_on_plateau(map, rect) or not manager.validator.can_place(anchor, def.footprint, space, exclude):
				continue
			best = anchor
			best_distance = distance
	return best


func _is_on_plateau(map: ArenaMap, rect: Rect2) -> bool:
	for corner: Vector2 in [rect.position, rect.end, Vector2(rect.position.x, rect.end.y), Vector2(rect.end.x, rect.position.y)]:
		if map.plateau_at(corner) != home:
			return false
	return true

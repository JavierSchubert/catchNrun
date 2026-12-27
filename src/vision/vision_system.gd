class_name VisionSystem
extends Node
## Team vision and fog-of-war knowledge for the LOCAL player's team (docs/vision.README.md).
##
## Lives in game/match/match.tscn (group "vision_system"). Every peer runs its own copy and
## derives it only from synced world state (unit / structure positions, ownership, level,
## state), so a client never learns more than the replicated nodes already tell it.
##
## Rules:
##  - Vision is shared per team (all Runners together; the Hunter alone).
##  - Living team units and finished structures are vision sources
##    (RoleConfig.vision_range / BuildingDef.vision_range).
##  - Own team is always visible.
##  - Enemy units are visible only while inside current vision. They are never remembered.
##  - Enemy structures are remembered at their last-known state until the spot is seen empty.
##  - Vision does not climb cliffs: a lowland source does not see plateau tops, a plateau
##    source sees its own plateau and looks down onto the lowland; ramps belong to both the
##    lowland and their plateau (§3.1).
##  - The Hunter's Seek reveal (WP-43) is an extra, temporary source that ignores levels.
##
## Phase 1 is data + queries only. Fog overlay, ghost drawing and minimap use are consumers
## of this API in later phases.

## Emitted after every refresh of the visible / explored masks and last-known memory.
signal vision_updated
signal fog_enabled_changed(enabled: bool)
## Emitted when a remembered structure was added, changed or forgotten.
signal last_known_changed
## Emitted when the gathered knowledge was discarded (the viewing team changed).
signal knowledge_reset

const GROUP := "vision_system"

## Seconds between vision refreshes (physics time). 0 refreshes every physics frame.
@export var update_interval := 0.1
## Edge length in pixels of one fog cell. Applied when the system enters the tree.
@export var cell_size := VisionKnowledge.DEFAULT_CELL_SIZE
## False = fog off: everything is visible, queries return "visible" and no knowledge is
## gathered. Toggle at runtime with set_fog_enabled() (sandbox / debug tooling).
@export var fog_enabled := true:
	set = set_fog_enabled

var knowledge: VisionKnowledge

var _since_update := 0.0
var _knowledge_role := -1
var _source_centers := PackedVector2Array()
var _source_radii := PackedFloat32Array()
## Sight mask per source (sight_mask() of its level; 0 = sees every level).
var _source_levels := PackedInt32Array()
## Bumped whenever set_terrain_levels() runs, so presentation can rebuild its level texture.
var terrain_levels_version := 0
## Terrain levels: [{mask: int, polygon: PackedVector2Array (world)}], ramps first. Empty =
## flat map (no ArenaMap, isolated tests). Built once from the map, or set by tests.
var _level_areas: Array[Dictionary] = []
var _levels_ready := false

## Level bit of the lowland; plateau k (1-based) is bit k, its ramp has both bits.
const LOWLAND_LEVEL := 1


## The VisionSystem of the running match, or null (isolated tests / menus).
static func find_in(tree: SceneTree) -> VisionSystem:
	if tree == null:
		return null
	return tree.get_first_node_in_group(GROUP) as VisionSystem


func _enter_tree() -> void:
	add_to_group(GROUP)
	knowledge = VisionKnowledge.new(PlateauMap.world_bounds(), cell_size)
	_since_update = update_interval


func _ready() -> void:
	## Run after units and structures moved this physics frame.
	process_physics_priority = 100


func _exit_tree() -> void:
	remove_from_group(GROUP)


func _physics_process(delta: float) -> void:
	if not fog_enabled:
		return
	_since_update += delta
	if _since_update < update_interval:
		return
	_since_update = 0.0
	update_vision()


func set_fog_enabled(enabled: bool) -> void:
	if fog_enabled == enabled:
		return
	fog_enabled = enabled
	## Refresh on the next physics tick after re-enabling instead of showing stale masks.
	_since_update = update_interval
	fog_enabled_changed.emit(enabled)


# --- Viewer ---------------------------------------------------------------------------------


## Role (= team) of the local player. Follows GameManager.local_peer_id(), so the sandbox's
## character switch changes the viewing team. Defaults to Runner outside a roster.
func viewer_role() -> int:
	var entry: Variant = GameManager.players.get(GameManager.local_peer_id())
	if entry is Dictionary:
		var role := int((entry as Dictionary).get("role", RoleConfig.Role.RUNNER))
		if role == RoleConfig.Role.HUNTER or role == RoleConfig.Role.RUNNER:
			return role
	return RoleConfig.Role.RUNNER


# --- Refresh --------------------------------------------------------------------------------


## Recomputes the visible mask, folds it into explored, and updates last-known structures.
## Called on a timer; tests and tools may call it directly for an immediate refresh.
func update_vision() -> void:
	## Fog off gathers no knowledge (docs/vision.README.md §7), also for direct calls.
	if not fog_enabled:
		return
	var tree := get_tree()
	if tree == null or knowledge == null:
		return
	var role := viewer_role()
	if role != _knowledge_role:
		## The viewing team changed (sandbox switch): the old team's knowledge is not ours.
		knowledge.reset()
		_knowledge_role = role
		knowledge_reset.emit()
	_ensure_terrain_levels(tree)
	_collect_sources(tree, role)
	knowledge.begin_update()
	for i in _source_centers.size():
		knowledge.reveal_circle(_source_centers[i], _source_radii[i], _source_levels[i])
	if _update_last_known(tree, role):
		last_known_changed.emit()
	vision_updated.emit()


func _collect_sources(tree: SceneTree, role: int) -> void:
	_source_centers.clear()
	_source_radii.clear()
	_source_levels.clear()
	for source in _gather_sources(tree, role):
		_source_centers.append(Vector2(source.x, source.y))
		_source_radii.append(source.z)
		_source_levels.append(int(source.w))


## Every vision source of `role` right now: Vector4(center.x, center.y, radius, sight_mask).
func _gather_sources(tree: SceneTree, role: int) -> Array[Vector4]:
	var result := _moving_sources(tree, role)
	result.append_array(_standing_sources(tree, role))
	return result


## Structures: they never move, so the fog draws their light only when one of them changes.
func _standing_sources(tree: SceneTree, role: int) -> Array[Vector4]:
	var result: Array[Vector4] = []
	for node in tree.get_nodes_in_group("buildings"):
		var building := node as Building
		if building == null or building.team_role() != role or not building.provides_vision():
			continue
		var radius := building.get_vision_range()
		if radius > 0.0:
			var pos := building.global_position
			result.append(Vector4(pos.x, pos.y, radius, sight_mask(level_mask_at(pos))))
	return result


## Units (and the Hunter's Seek reveal).
func _moving_sources(tree: SceneTree, role: int) -> Array[Vector4]:
	var result: Array[Vector4] = []
	for node in tree.get_nodes_in_group("units"):
		var unit := node as Unit
		if unit == null or unit.team_role() != role or not unit.is_alive():
			continue
		var radius := unit.get_vision_range()
		if radius > 0.0:
			var pos := unit.global_position
			result.append(Vector4(pos.x, pos.y, radius, sight_mask(level_mask_at(pos))))
	for drone: CollectorDrone in tree.get_nodes_in_group(CollectorDrone.GROUP):
		var reach := drone.get_vision_range()
		if reach > 0.0 and drone.team_role() == role and drone.is_alive():
			var at := drone.global_position
			result.append(Vector4(at.x, at.y, reach, sight_mask(level_mask_at(at))))
	## WP-43 Seek: the casting Hunter's temporary reveal. Level 0 = it ignores cliffs (it is
	## meant to scout plateau tops from below). Only the caster's machine has one.
	if role == RoleConfig.Role.HUNTER and SeekPresentation.reveal_visible_for_local_peer():
		var center := SeekPresentation.reveal_center
		result.append(Vector4(center.x, center.y, SeekPresentation.reveal_radius, 0.0))
	return result


# --- Terrain levels (§3.1) -------------------------------------------------------------------


## Level mask at `world_pos`: LOWLAND_LEVEL, 1 << k on plateau k, both on ramp k; 0 while the
## map has no levels (then every point shares one level).
func level_mask_at(world_pos: Vector2) -> int:
	if _level_areas.is_empty():
		return 0
	for area in _level_areas:
		if Geometry2D.is_point_in_polygon(world_pos, area["polygon"]):
			return int(area["mask"])
	return LOWLAND_LEVEL


## Two points can see each other only when they share a level (or levels are off).
static func levels_meet(a: int, b: int) -> bool:
	return a == 0 or b == 0 or (a & b) != 0


## Levels a source standing on `level` sees (§3.1): its own level(s), and from a plateau (or
## ramp) also the lowland below. A lowland source does not see up onto any plateau.
static func sight_mask(level: int) -> int:
	if level == 0:
		return 0
	if (level & ~LOWLAND_LEVEL) != 0:
		return level | LOWLAND_LEVEL
	return level


## Replaces the terrain levels. `plateaus` / `ramps` are world polygons; ramp i leads onto
## plateau i (1-based, ArenaMap's authoring rule). Empty arrays switch levels off.
func set_terrain_levels(plateaus: Array[PackedVector2Array], ramps: Array[PackedVector2Array]) -> void:
	_level_areas.clear()
	for i in ramps.size():
		_level_areas.append({"mask": LOWLAND_LEVEL | (1 << (i + 1)), "polygon": ramps[i]})
	for i in plateaus.size():
		_level_areas.append({"mask": 1 << (i + 1), "polygon": plateaus[i]})
	_levels_ready = true
	terrain_levels_version += 1
	if knowledge == null:
		return
	if _level_areas.is_empty():
		knowledge.set_cell_levels(PackedByteArray())
		return
	var size := knowledge.grid_size()
	var levels := PackedByteArray()
	levels.resize(size.x * size.y)
	for y in size.y:
		for x in size.x:
			levels[y * size.x + x] = level_mask_at(knowledge.cell_center(Vector2i(x, y)))
	knowledge.set_cell_levels(levels)


func _ensure_terrain_levels(tree: SceneTree) -> void:
	if _levels_ready:
		return
	var map := ArenaMap.find_in(tree)
	if map == null:
		return
	set_terrain_levels(map.plateau_polygons(), map.ramp_polygons())


## Returns true when the remembered set changed.
func _update_last_known(tree: SceneTree, role: int) -> bool:
	var changed := false
	var live: Dictionary = {}
	for node in tree.get_nodes_in_group("buildings"):
		var building := node as Building
		if building == null or building.def == null or not building.is_inside_tree():
			continue
		if building.team_role() == role:
			continue
		if not building.is_attackable() or building.is_queued_for_deletion():
			continue
		var id := _building_id(building)
		live[id] = true
		if knowledge.rect_has_visible(building.world_rect()):
			if knowledge.remember_building(_snapshot(building, id)):
				changed = true
	if knowledge.purge_unseen(live) > 0:
		changed = true
	return changed


static func _building_id(building: Building) -> String:
	return str(building.get_path())


static func _snapshot(building: Building, id: String) -> VisionKnowledge.LastKnownBuilding:
	var entry := VisionKnowledge.LastKnownBuilding.new()
	var rect := building.world_rect()
	entry.id = id
	entry.kind = int(building.def.kind)
	entry.display_name = building.display_name
	entry.owner_peer_id = building.owner_peer_id
	entry.position = rect.get_center()
	entry.footprint = BuildGrid.positive_footprint(building.footprint)
	entry.pixel_size = rect.size
	entry.angle = building.facing_angle()
	entry.level = building.level
	entry.under_construction = building.state == Building.State.UNDER_CONSTRUCTION
	entry.last_seen_msec = Time.get_ticks_msec()
	return entry


# --- Public queries -------------------------------------------------------------------------


## Point test against the current vision circles (exact, not cell-quantized) on a terrain
## level the source can see (sight_mask).
## Always true while fog is disabled.
func is_world_visible(world_pos: Vector2) -> bool:
	if not fog_enabled:
		return true
	var level := level_mask_at(world_pos)
	for i in _source_centers.size():
		var radius := _source_radii[i]
		if world_pos.distance_squared_to(_source_centers[i]) <= radius * radius 				and levels_meet(_source_levels[i], level):
			return true
	return false


## Whether the local team has ever seen any part of `rect` (static neutral structures such as
## the Item Shop stay on the minimap once spotted). Always true while fog is disabled.
func has_explored_rect(rect: Rect2) -> bool:
	if not fog_enabled:
		return true
	return knowledge.rect_has_explored(rect)


## Cell-quantized state for fog overlay / minimap: UNEXPLORED, PREVIOUSLY_SEEN or VISIBLE.
## Always VISIBLE while fog is disabled.
func terrain_state(world_pos: Vector2) -> VisionKnowledge.State:
	if not fog_enabled:
		return VisionKnowledge.State.VISIBLE
	return knowledge.state_at(world_pos)


## Own-team units are always visible; enemy units only while in current vision.
## Enemy units have no last-known state: once they leave vision this returns false.
func can_see_unit(unit: Unit) -> bool:
	if unit == null or not is_instance_valid(unit):
		return false
	if not fog_enabled:
		return true
	if unit.team_role() == viewer_role():
		return true
	return is_world_visible(unit.global_position)


## Own-team structures are always visible; enemy structures only while any part of their
## footprint is currently lit. A false result may still have a last-known entry.
func can_see_building(building: Building) -> bool:
	if building == null or not is_instance_valid(building):
		return false
	if not fog_enabled:
		return true
	if building.team_role() == viewer_role():
		return true
	return knowledge.rect_has_visible(building.world_rect())


## Every remembered enemy structure (including ones currently in view, refreshed each update).
## Empty while fog is disabled.
func last_known_buildings() -> Array[VisionKnowledge.LastKnownBuilding]:
	if not fog_enabled:
		return []
	return knowledge.last_known_buildings()


## Remembered enemy structures outside current vision: the entries a ghost layer should draw.
## Empty while fog is disabled.
func hidden_last_known_buildings() -> Array[VisionKnowledge.LastKnownBuilding]:
	if not fog_enabled:
		return []
	return knowledge.hidden_last_known_buildings()


## Same as Unit.get_vision_range() / Building.get_vision_range(); null-safe convenience.
func get_vision_range(entity: Node) -> float:
	if entity is Unit:
		return (entity as Unit).get_vision_range()
	if entity is Building:
		return (entity as Building).get_vision_range()
	return 0.0


# --- Grid access for presentation (fog overlay, minimap) -------------------------------------


func world_bounds() -> Rect2:
	return knowledge.bounds


func grid_size() -> Vector2i:
	return knowledge.grid_size()


func cell_edge() -> float:
	return knowledge.cell_size


## Row-major bytes, 1 = currently visible. Read only; do not mutate.
func visible_mask() -> PackedByteArray:
	return knowledge.visible_cells


## Row-major bytes, 1 = explored at least once. Read only; do not mutate.
func explored_mask() -> PackedByteArray:
	return knowledge.explored_cells


## Live vision sources of the viewing team for the fog shader (read every frame, so the lit
## circles follow units smoothly between refreshes): Vector4(center.x, center.y, radius,
## sight_mask). Empty with fog off or before the viewing team's first refresh.
func live_vision_sources() -> Array[Vector4]:
	var tree := get_tree() if is_inside_tree() else null
	if not fog_enabled or tree == null or viewer_role() != _knowledge_role:
		return []
	return _gather_sources(tree, _knowledge_role)


## The part of live_vision_sources() that moves / that stands still.
func live_moving_sources() -> Array[Vector4]:
	if not fog_enabled or not is_inside_tree() or viewer_role() != _knowledge_role:
		return []
	return _moving_sources(get_tree(), _knowledge_role)


func live_standing_sources() -> Array[Vector4]:
	if not fog_enabled or not is_inside_tree() or viewer_role() != _knowledge_role:
		return []
	return _standing_sources(get_tree(), _knowledge_role)


## Terrain level areas [{mask, polygon}] in lookup order (ramps first); empty = flat map.
func terrain_level_areas() -> Array[Dictionary]:
	return _level_areas

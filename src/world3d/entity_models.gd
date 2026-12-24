class_name EntityModels
extends Node3D
## Keeps one 3D model per unit, structure, shop and remembered structure of the match. Finds them
## through their groups, so spawning code does not know about the 3D view.

## Game px around the visible ground in which models are still animated (they are taller than flat).
const SCREEN_MARGIN := 220.0

var _models := {}
var _ghosts := {}
var _ghost_layer: LastKnownBuildingLayer
var _vision: VisionSystem
var _fog: WorldFogOverlay
## Shop items per Hunter, to notice a purchase.
var _bought := {}
var _frames := 0


func _init() -> void:
	name = "EntityModels"
	## After units, structures, the vision presenter, the camera and all animations.
	process_priority = 110


func _ready() -> void:
	WorldView.pick_model = pick
	_vision = VisionSystem.find_in(get_tree())
	var game := get_parent().get_parent()
	_fog = game.get_node_or_null(^"WorldFogOverlay") as WorldFogOverlay
	_ghost_layer = game.get_node_or_null(^"LastKnownBuildingLayer") as LastKnownBuildingLayer
	if _ghost_layer != null:
		_ghost_layer.visibility_layer = WorldView.ART_LAYER
	refresh(0.0)


func _exit_tree() -> void:
	WorldView.pick_model = Callable()
	for model: EntityModel in _models.values():
		model.release()


func _process(delta: float) -> void:
	refresh(delta)


func model_of(entity: Node2D) -> EntityModel:
	return _models.get(entity.get_instance_id()) as EntityModel


func ghost_count() -> int:
	return _ghosts.size()


func refresh(delta: float) -> void:
	_frames += 1
	_add_new()
	_remove_gone()
	_refresh_ghosts()
	var viewport := get_viewport()
	var camera := viewport.get_camera_2d()
	var area := Rect2()
	if camera != null:
		area = MatchView3D.visible_ground(viewport.get_visible_rect().size, camera.zoom.x).grow(SCREEN_MARGIN)
		area.position += camera.global_position
	var structures: Array = _models.values().filter(func(m: EntityModel) -> bool: return m is StructureModel)
	for model: EntityModel in _models.values():
		if model is UnitModel:
			(model as UnitModel).structures = structures
		else:
			model.shade(_light_at(model as StructureModel), (model as StructureModel)._tint, delta if _frames > 1 else 1.0)
		model.follow(delta, camera == null or area.has_point(model.entity.global_position))
		if camera != null:
			model.place_chrome(viewport, camera)
	_watch_shop()


func pick(from: Vector3, direction: Vector3) -> Node2D:
	var nearest := INF
	var found: Node2D = null
	for model: EntityModel in _models.values():
		if not model.visible or not model.entity.is_in_group(&"clickable"):
			continue
		if model is UnitModel and not (model as UnitModel).unit.is_alive():
			continue
		var distance := model.hit_distance(from, direction)
		if distance < nearest:
			nearest = distance
			found = model.entity
	return found


func _add_new() -> void:
	for node in get_tree().get_nodes_in_group("units"):
		var unit := node as Unit
		if unit != null and unit.config != null and not unit.is_queued_for_deletion() \
				and not _models.has(unit.get_instance_id()):
			var model := UnitModel.create(unit)
			_add(unit, model)
			if _frames > 5 and unit.visible:
				model.play_once(&"spawn", 1.3)
	for node in get_tree().get_nodes_in_group("buildings"):
		var building := node as Building
		if building != null and building.def != null and not building.is_queued_for_deletion() \
				and not _models.has(building.get_instance_id()):
			_add(building, StructureModel.create(building))
	for node in get_tree().get_nodes_in_group("item_shop"):
		if node is ItemShop and not _models.has(node.get_instance_id()):
			_add(node, StructureModel.create_shop(node))


func _add(entity: Node2D, model: EntityModel) -> void:
	_models[entity.get_instance_id()] = model
	add_child(model)


func _remove_gone() -> void:
	for id: int in _models.keys():
		var entity := instance_from_id(id) as Node2D
		if entity != null and not entity.is_queued_for_deletion() and entity.is_inside_tree():
			continue
		var model := _models[id] as EntityModel
		_models.erase(id)
		model.release()
		## A structure that fell or was torn down in view sinks into the ground first.
		if model is StructureModel and model.visible:
			model.play_once(&"destroy")
			get_tree().create_timer(model.view.length_of(&"destroy"), false).timeout.connect(model.queue_free)
		else:
			model.queue_free()


func _refresh_ghosts() -> void:
	var known: Array = _ghost_layer.ghosts() if _ghost_layer != null else []
	for entry: VisionKnowledge.LastKnownBuilding in _ghosts.keys():
		if not known.has(entry):
			(_ghosts[entry] as Node).queue_free()
			_ghosts.erase(entry)
	for entry: VisionKnowledge.LastKnownBuilding in known:
		if not _ghosts.has(entry) and StructureModel.MODELS.has(entry.kind):
			var ghost := StructureModel.create_ghost(entry)
			_ghosts[entry] = ghost
			add_child(ghost)


## Structures stand in the fog like the ground under them; what gives sight is always lit.
func _light_at(model: StructureModel) -> float:
	if _vision == null or _fog == null or (model.building != null and (model.building.provides_vision() \
			or model.building.team_role() != _vision.viewer_role())):
		return 1.0
	match _vision.terrain_state(model.entity.global_position):
		VisionKnowledge.State.VISIBLE:
			return 1.0
		VisionKnowledge.State.PREVIOUSLY_SEEN:
			return 1.0 - _fog.previously_seen_alpha
	return 1.0 - _fog.unexplored_alpha


func _watch_shop() -> void:
	for model: EntityModel in _models.values():
		var unit := (model as UnitModel).unit if model is UnitModel else null
		if unit == null or unit.role() != RoleConfig.Role.HUNTER:
			continue
		var items := unit.shop_inventory.size()
		if items != int(_bought.get(unit.peer_id, items)):
			for shop: EntityModel in _models.values():
				if shop.entity is ItemShop:
					(shop as StructureModel).shop_traded()
		_bought[unit.peer_id] = items

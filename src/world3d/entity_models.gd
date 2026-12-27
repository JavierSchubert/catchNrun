class_name EntityModels
extends Node3D
## Keeps one 3D model per unit, structure, shop, remembered structure and Tower shot of the match,
## the placement preview, and puts damage numbers beside the health bars. Finds everything through
## groups, so spawning code does not know about the 3D view.

## Game px around the visible ground in which models are still animated (they are taller than flat).
const SCREEN_MARGIN := 220.0
## Damage numbers rise beside the health bar of a unit, not over it (canvas px from its middle).
const NUMBER_SIDE := 84.0

## Seconds between two looks at a model at rest: a standing wall needs no 60 pictures per second.
const CALM_SECONDS := 1.0 / 15.0
## Seconds between two looks for new units and structures while their number stays the same.
const SCAN_SECONDS := 0.5
const GROUPS: Array[StringName] = [&"units", &"buildings", MineralDeposit.GROUP, CollectorDrone.GROUP, &"item_shop"]

var _models := {}
## All StructureModels in _models, shared with every model.
var _structures: Array = []
## Seconds since the last refresh of each calm model (its instance id).
var _waited := {}
var _known_nodes := -1
var _scan_wait := 0.0
var _ghosts := {}
## Projectile id -> ShotModel; landed shots flash in _flashes.
var _shots := {}
var _flashes: Array[ShotModel] = []
var _preview: StructureModel
var _preview_kind := -1
var _preview_level := 0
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
	refresh(0.0)


func _exit_tree() -> void:
	WorldView.pick_model = Callable()


func _process(delta: float) -> void:
	refresh(delta)


func model_of(entity: Node2D) -> EntityModel:
	return _models.get(entity.get_instance_id()) as EntityModel


func ghost_count() -> int:
	return _ghosts.size()


func shots() -> Array:
	return _shots.values()


func preview() -> StructureModel:
	return _preview if _preview != null and _preview.visible else null


func refresh(delta: float) -> void:
	_frames += 1
	_drop_changed_skins()
	_scan_wait -= delta
	var nodes := 0
	for group in GROUPS:
		nodes += get_tree().get_node_count_in_group(group)
	if nodes != _known_nodes or _scan_wait <= 0.0:
		_known_nodes = nodes
		_scan_wait = SCAN_SECONDS
		_add_new()
	_remove_gone()
	_refresh_ghosts()
	var viewport := get_viewport()
	var camera := viewport.get_camera_2d()
	var area := Rect2()
	if camera != null:
		area = MatchView3D.visible_ground(viewport.get_visible_rect().size, camera.zoom.x).grow(SCREEN_MARGIN)
		area.position += camera.global_position
	for id: int in _models:
		var model: EntityModel = _models[id]
		var waited: float = _waited[id] + delta
		if delta > 0.0 and waited < CALM_SECONDS and model.is_calm():
			_waited[id] = waited
			if camera != null:
				model.place_chrome(viewport, camera)
			continue
		_waited[id] = 0.0
		_refresh_model(model, waited, camera == null or area.has_point(model.entity.global_position))
		if camera != null:
			model.place_chrome(viewport, camera)
	_watch_shop()
	_follow_shots(delta)
	_follow_preview()
	if camera != null:
		_place_numbers(viewport, camera)


func _refresh_model(model: EntityModel, delta: float, on_screen: bool) -> void:
	var fade := delta if _frames > 1 else 1.0
	if model is StructureModel:
		model.shade(_light_at(model as StructureModel), (model as StructureModel)._tint, fade)
	elif model is DroneModel:
		## Its own team always sees it, an enemy only where he has sight.
		model.shade(1.0, Color.WHITE, fade)
	elif model is MineralModel:
		model.shade(_ground_light(model.entity.global_position), Color.WHITE, fade)
	model.follow(delta, on_screen)


func pick(from: Vector3, direction: Vector3) -> Node2D:
	var nearest := INF
	var found: Node2D = null
	for model: EntityModel in _models.values():
		## A structure destroyed since the last frame still has its model (_remove_gone runs later).
		if not is_instance_valid(model.entity) or model.entity.is_queued_for_deletion():
			continue
		if not model.visible or not model.entity.is_in_group(&"clickable"):
			continue
		if model is UnitModel and not (model as UnitModel).unit.is_alive():
			continue
		var distance := model.hit_distance(from, direction)
		if distance < nearest:
			nearest = distance
			found = model.entity
	return found


## The sandbox may change a skin in the middle of a match: _add_new builds the new model.
func _drop_changed_skins() -> void:
	for id: int in _models.keys():
		var model := _models[id] as UnitModel
		if model != null and is_instance_valid(model.entity) and model.unit.look() != model.look:
			model.release_chrome()
			model.queue_free()
			_models.erase(id)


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
	for node: Node2D in get_tree().get_nodes_in_group(MineralDeposit.GROUP):
		if not _models.has(node.get_instance_id()):
			_add(node, MineralModel.create(node))
	for node: Node2D in get_tree().get_nodes_in_group(CollectorDrone.GROUP):
		if not _models.has(node.get_instance_id()):
			_add(node, DroneModel.create(node))
	for node in get_tree().get_nodes_in_group("item_shop"):
		if node is ItemShop and not _models.has(node.get_instance_id()):
			_add(node, StructureModel.create_shop(node))


func _add(entity: Node2D, model: EntityModel) -> void:
	_models[entity.get_instance_id()] = model
	## Spread out, so that a large base is not refreshed all in the same frame.
	_waited[entity.get_instance_id()] = CALM_SECONDS * fmod(_models.size() * 0.618, 1.0)
	model.structures = _structures
	if model is StructureModel:
		_structures.append(model)
	add_child(model)


func _remove_gone() -> void:
	for id: int in _models.keys():
		var entity := instance_from_id(id) as Node2D
		if entity != null and not entity.is_queued_for_deletion() and entity.is_inside_tree():
			continue
		var model := _models[id] as EntityModel
		_models.erase(id)
		_waited.erase(id)
		_structures.erase(model)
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


func _follow_shots(delta: float) -> void:
	for node in get_tree().get_nodes_in_group(Projectile.GROUP):
		var projectile := node as Projectile
		if projectile == null or projectile.is_queued_for_deletion():
			continue
		var id := projectile.get_instance_id()
		if not _shots.has(id):
			var model := ShotModel.new()
			_shots[id] = model
			add_child(model)
			model.setup(projectile, _tower_power(projectile.global_position))
		var target := model_of(projectile.target) if is_instance_valid(projectile.target) else null
		_shots[id].follow(delta, target.position.y + target.top * 0.5 if target != null else INF,
			_ground_light(projectile.global_position))
	for id: int in _shots.keys():
		var projectile := instance_from_id(id) as Projectile
		if projectile != null and not projectile.is_queued_for_deletion():
			continue
		var landed := _shots[id] as ShotModel
		_shots.erase(id)
		landed.land()
		_flashes.append(landed)
	for i in range(_flashes.size() - 1, -1, -1):
		if not _flashes[i].fade(delta):
			_flashes[i].queue_free()
			_flashes.remove_at(i)


## 0-1 by the level of the Tower that stands at `place`, 0 when it is not known here.
func _tower_power(place: Vector2) -> float:
	for node in get_tree().get_nodes_in_group("buildings"):
		var tower := node as Building
		if tower != null and tower.is_tower() and tower.global_position.distance_squared_to(place) < 1.0:
			return StructureModel.level_share(tower.level, tower.def.max_level)
	return 0.0


func _follow_preview() -> void:
	var ghost := get_tree().get_first_node_in_group(BuildGhost.GROUP) as BuildGhost
	var shown := ghost != null and ghost.visible and ghost.def != null and ghost.grid != null
	if _preview != null:
		_preview.visible = shown
	if not shown:
		return
	if _preview == null or _preview_kind != ghost.def.kind or _preview_level != ghost.level:
		if _preview != null:
			_preview.queue_free()
		_preview = StructureModel.create_preview(ghost.def.kind, ghost.level)
		_preview_kind = ghost.def.kind
		_preview_level = ghost.level
		add_child(_preview)
	_preview.place_at(ghost.global_position)
	_preview.turn(ghost.grid.footprint_angle(ghost.anchor_cell))
	_preview.view.set_shader_value(&"color", ghost.border_color())


## Damage numbers rise from the upper body of whoever was hit, on the screen like the bars.
func _place_numbers(viewport: Viewport, camera: Camera2D) -> void:
	for node in get_tree().get_nodes_in_group(FloatingNumber.GROUP):
		var number := node as FloatingNumber
		if number == null:
			continue
		var model := model_of(number.over) if is_instance_valid(number.over) else null
		if model != null:
			number.place = Vector2(model.position.x, model.position.z) * ModelView.CELL
			number.height = model.position.y + model.top * 0.75
		elif number.height == INF:
			number.height = WorldView.height_at(number.place)
		var side := Vector2(NUMBER_SIDE, 0.0) if model is UnitModel else Vector2.ZERO
		number.show_at(EntityModel.on_canvas(viewport, camera, number.place, number.height) + side)


## Structures stand in the fog like the ground under them; what gives sight is always lit.
func _light_at(model: StructureModel) -> float:
	if _vision == null or _fog == null or (model.building != null and (model.building.provides_vision() \
			or model.building.team_role() != _vision.viewer_role())):
		return 1.0
	return _ground_light(model.entity.global_position)


func _ground_light(place: Vector2) -> float:
	if _vision == null or _fog == null:
		return 1.0
	match _vision.terrain_state(place):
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

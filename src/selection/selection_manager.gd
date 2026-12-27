class_name SelectionManager
extends Node2D
## Local-only left-click / drag selection. Owns hover + selected state and circles.
## Does not draw the selection panel HUD.

signal selection_changed(selected: Node)

const DRAG_THRESHOLD_PX := 8.0
const CLICKABLE_GROUP := "clickable"
## Seconds between two looks at what is under the mouse and still in sight (clicks look at once).
const LOOK_SECONDS := 1.0 / 30.0

var selected: Node = null
## Multi-select group for own buildings of one kind (double-click) or own drones (double-click or
## drag). Includes `selected` when set; empty when nothing is selected. Players stay single-select.
var selected_group: Array[Node] = []
var hovered: Node = null
## Armed by pressing A when a local attacker is selected; next LMB issues attack-move.
var attack_move_armed := false

var _press_screen := Vector2.ZERO
var _press_world := Vector2.ZERO
## What the press touched: in 3D the unit or structure whose model is under the cursor.
var _press_target := Vector2.ZERO
var _pressing := false
var _look_wait := 0.0
var _dragging := false
## True when the LMB press that is about to release was a double-click.
var _pending_double_click := false
var _drag_box: DragSelectBox
var _rng := RandomNumberGenerator.new()


static func is_chain_modifier_held(event: InputEventWithModifiers = null) -> bool:
	if event != null and (event.shift_pressed or event.ctrl_pressed):
		return true
	return Input.is_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_CTRL)


func _ready() -> void:
	add_to_group("selection_manager")
	_rng.randomize()
	_drag_box = DragSelectBox.new()
	add_child(_drag_box)
	set_process_unhandled_input(true)
	set_process(true)
	_auto_select_local_unit()
	GameManager.players_changed.connect(_on_roster_changed)
	GameManager.phase_changed.connect(func(_phase: GameManager.Phase) -> void:
		if selected == null or not is_instance_valid(selected):
			_auto_select_local_unit()
	)


func notify_clickable_ready(entity: Node) -> void:
	if entity == null or not is_instance_valid(entity):
		return
	if not entity.has_method("is_local_controllable"):
		return
	if not bool(entity.call("is_local_controllable", _local_peer_id())):
		return
	if not _is_selectable(entity):
		return
	# Prefer the local controllable unit as soon as it appears.
	_set_selected(entity)


func _process(delta: float) -> void:
	_look_wait -= delta
	if _look_wait > 0.0 and not _dragging:
		return
	_look_wait = LOOK_SECONDS
	_drop_unseen_selection()
	if LaunchOptions.bot_role.is_empty() == false:
		return
	if DisplayServer.get_name() == "headless":
		return
	if _dragging:
		_drag_box.update_corner(WorldView.mouse(self))
		_clear_hover()
		return
	_update_hover()


## A selected enemy that walks out of vision (or a structure whose footprint goes dark) is
## deselected, so the selection panel never keeps tracking something the team cannot see.
func _drop_unseen_selection() -> void:
	if hovered != null and is_instance_valid(hovered) and not SelectionResolver.is_visible_to_local(hovered):
		_set_hovered(null)
	var kept: Array[Node] = []
	for node in selected_group:
		if node != null and is_instance_valid(node) and SelectionResolver.is_visible_to_local(node):
			kept.append(node)
	if kept.size() == selected_group.size() and selected != null and is_instance_valid(selected) \
			and SelectionResolver.is_visible_to_local(selected):
		return
	if kept.is_empty():
		if selected != null and is_instance_valid(selected) \
				and not SelectionResolver.is_visible_to_local(selected):
			clear_selection()
		return
	_set_selected(kept[0], kept)


func _unhandled_input(event: InputEvent) -> void:
	if not LaunchOptions.bot_role.is_empty():
		return
	if DisplayServer.get_name() == "headless":
		return
	if event is InputEventKey:
		_handle_attack_move_key(event as InputEventKey)
		return
	if event is InputEventMouseButton:
		_handle_mouse_button(event as InputEventMouseButton)
	elif event is InputEventMouseMotion and _pressing and not _dragging:
		_maybe_start_drag(event as InputEventMouseMotion)


func is_controllable_selected() -> bool:
	if selected == null or not is_instance_valid(selected):
		return false
	if selected.has_method("is_local_controllable"):
		return bool(selected.call("is_local_controllable", _local_peer_id()))
	return false


func select_entity(entity: Node) -> void:
	if entity == selected:
		_refresh_circle_states()
		return
	_set_selected(entity)


func clear_selection() -> void:
	_set_selected(null)


## Called when a clickable entity leaves the tree (destroyed building / dead unit).
func notify_entity_removed(entity: Node) -> void:
	if entity == null:
		return
	if hovered == entity:
		_set_hovered(null)
	var was_in_group := selected_group.has(entity)
	if was_in_group:
		selected_group.erase(entity)
	if selected == entity:
		if selected_group.is_empty():
			_set_selected(null)
			_auto_select_local_unit()
		else:
			_set_selected(selected_group[0], selected_group)
	elif was_in_group:
		_refresh_circle_states()
		selection_changed.emit(selected)


func _handle_attack_move_key(key: InputEventKey) -> void:
	if key.echo:
		return
	if key.keycode == KEY_ESCAPE and key.pressed and SeekPresentation.aiming:
		SeekPresentation.cancel_aiming()
		get_viewport().set_input_as_handled()
		return
	if key.keycode == KEY_ESCAPE and key.pressed and attack_move_armed:
		_disarm_attack_move()
		get_viewport().set_input_as_handled()
		return
	if key.keycode != KEY_A or not key.pressed:
		return
	if not _can_arm_a_click():
		return
	attack_move_armed = true
	get_viewport().set_input_as_handled()


func _handle_mouse_button(click: InputEventMouseButton) -> void:
	## WP-43 Seek aiming: LMB casts at the cursor, RMB cancels (and still moves the unit).
	if SeekPresentation.aiming and click.pressed:
		if click.button_index == MOUSE_BUTTON_LEFT:
			SeekPresentation.cast_at(get_tree(), WorldView.mouse(self))
			get_viewport().set_input_as_handled()
			return
		if click.button_index == MOUSE_BUTTON_RIGHT:
			SeekPresentation.cancel_aiming()
	if click.button_index == MOUSE_BUTTON_RIGHT and click.pressed and attack_move_armed:
		## Disarm only — do not consume. Unit RMB (move / attack) keeps priority.
		_disarm_attack_move()
		return
	if click.button_index != MOUSE_BUTTON_LEFT:
		return
	if _is_build_mode_armed():
		## The building UI owns LMB (placement) while a structure is armed.
		return
	if click.pressed:
		if attack_move_armed:
			_issue_armed_attack_move()
			get_viewport().set_input_as_handled()
			return
		_pressing = true
		_dragging = false
		_pending_double_click = click.double_click
		_press_screen = click.position
		_press_world = WorldView.mouse(self)
		_press_target = WorldView.touched(get_viewport(), WorldView.mouse(self))
		get_viewport().set_input_as_handled()
		return
	if not _pressing:
		return
	_pressing = false
	var was_double := _pending_double_click
	_pending_double_click = false
	if _dragging:
		_dragging = false
		var box := _drag_box.end()
		_apply_box_selection(box)
		get_viewport().set_input_as_handled()
		return
	_apply_point_selection(_press_target, was_double)
	get_viewport().set_input_as_handled()


func _is_build_mode_armed() -> bool:
	var ui := get_tree().get_first_node_in_group("building_ui")
	return ui != null and ui.has_method("is_armed") and bool(ui.call("is_armed"))


## A arms for Hunter attack-move, or for Runner voluntary destroy of an own structure.
func _can_arm_a_click() -> bool:
	if not is_controllable_selected() or selected is CollectorDrone:
		return false
	if selected.has_method("can_attack") and bool(selected.call("can_attack")):
		return true
	return _local_is_active_runner()


func _can_arm_attack_move() -> bool:
	## Kept for callers / tests that mean combat attack-move only.
	if not is_controllable_selected():
		return false
	if selected.has_method("can_attack"):
		return bool(selected.call("can_attack"))
	return false


func _issue_armed_attack_move() -> void:
	var destination := WorldView.mouse(self)
	var chain_modifier_held := is_chain_modifier_held()
	if selected == null or not is_instance_valid(selected):
		_disarm_attack_move()
		return
	## Runner A+LMB on own building = Destroy (same as BuildingPanel Destroy button).
	var own_building := _own_building_at(WorldView.touched(get_viewport(), WorldView.mouse(self)))
	if HudMode.can_runner_a_destroy(selected, own_building, _local_peer_id(), _local_is_active_runner()):
		_disarm_attack_move()
		_request_destroy_building(own_building as Building)
		return
	if not _can_arm_attack_move():
		## Runner A+LMB on empty ground / foreign target: disarm only.
		_disarm_attack_move()
		return
	if chain_modifier_held:
		## Shift/Ctrl+A+LMB appends a red attack-move waypoint; stay armed for more.
		SelectionQueries.issue_attack_chain_append(get_tree(), destination)
		return
	SelectionQueries.issue_attack_move(get_tree(), destination)


func _own_building_at(world_pos: Vector2) -> Building:
	var hits := _entities_at_point(world_pos)
	var best: Building = null
	var best_distance := INF
	for node in hits:
		if not node is Building:
			continue
		var building := node as Building
		if building.def == null or building.owner_peer_id != _local_peer_id():
			continue
		var distance := world_pos.distance_to(building.global_position)
		if distance < best_distance:
			best_distance = distance
			best = building
	return best


func _request_destroy_building(building: Building) -> void:
	if building == null or not is_instance_valid(building):
		return
	var manager := get_tree().get_first_node_in_group("construction_manager") as ConstructionManager
	if manager == null:
		return
	manager.request_destroy(building.name)


func _local_is_active_runner() -> bool:
	return HudMode.is_active_runner(_local_peer_id())


func _disarm_attack_move() -> void:
	attack_move_armed = false
	_pressing = false
	if _dragging:
		_dragging = false
		_drag_box.end()


func _maybe_start_drag(motion: InputEventMouseMotion) -> void:
	if _press_screen.distance_to(motion.position) < DRAG_THRESHOLD_PX:
		return
	_dragging = true
	_drag_box.begin(_press_world)
	_drag_box.update_corner(WorldView.mouse(self))
	get_viewport().set_input_as_handled()


func _apply_point_selection(world_pos: Vector2, double_click := false) -> void:
	var hits := _entities_at_point(world_pos)
	if hits.is_empty():
		clear_selection()
		return
	var picked := _pick_at(hits, world_pos)
	if double_click and picked is CollectorDrone and (picked as CollectorDrone).is_own(_local_peer_id()):
		_set_selected(picked, _own_drones(get_tree().get_nodes_in_group(CollectorDrone.GROUP), picked))
		return
	if double_click and picked is Building:
		var group := _own_buildings_of_kind(picked as Building)
		if group.size() > 1:
			_set_selected(picked, group)
			return
	if picked is ItemShop:
		## A left click on the shop trades too when the own unit stands at it.
		var own := SelectionQueries.unit_for_peer(get_tree(), _local_peer_id(), true)
		if own != null and own.open_shop_if_near(picked as ItemShop):
			return
	_set_selected(picked)


func _apply_box_selection(box: Rect2) -> void:
	if box.size.x < 2.0 and box.size.y < 2.0:
		_apply_point_selection(_press_target)
		return
	var hits := _entities_in_rect(box)
	if hits.is_empty():
		clear_selection()
		return
	## A box around drones takes all of them, unless the own character stands in it.
	var drones := _own_drones(hits)
	if not drones.is_empty() and not hits.any(func(node: Node) -> bool:
			return node is Unit and (node as Unit).is_local_controllable(_local_peer_id())):
		_set_selected(drones[0], drones)
		return
	var others := hits.filter(func(node: Node) -> bool: return not node is CollectorDrone)
	var picked := SelectionResolver.pick(others if not others.is_empty() else hits, _local_peer_id(), _rng)
	_set_selected(picked)


## Drones hover close to Hubs, deposits and other units: the one nearest to the click is meant.
func _pick_at(hits: Array, world_pos: Vector2) -> Node:
	if not hits.any(func(node: Node) -> bool: return node is CollectorDrone):
		return SelectionResolver.pick(hits, _local_peer_id(), _rng)
	var own := hits.filter(func(node: Node) -> bool:
		return SelectionResolver._tier(node, _local_peer_id()) == SelectionResolver.Tier.OWN)
	return _nearest_entity(own if not own.is_empty() else hits, world_pos)


## The own, selectable drones among `nodes`, with `first` in front.
func _own_drones(nodes: Array, first: Node = null) -> Array[Node]:
	var result: Array[Node] = []
	for node in nodes:
		if node is CollectorDrone and (node as CollectorDrone).is_local_controllable(_local_peer_id()):
			if node == first:
				result.push_front(node)
			else:
				result.append(node)
	return result


## Own buildings matching the clicked building's kind (StarCraft-style type select).
func _own_buildings_of_kind(primary: Building) -> Array[Node]:
	var group: Array[Node] = []
	if primary == null or primary.def == null:
		return group
	var local_id := _local_peer_id()
	var kind := primary.def.kind
	for node in get_tree().get_nodes_in_group("buildings"):
		if not node is Building:
			continue
		var building := node as Building
		if building.def == null or building.owner_peer_id != local_id:
			continue
		if building.def.kind != kind:
			continue
		if not _is_selectable(building):
			continue
		group.append(building)
	## Keep the double-clicked building first so it stays the primary selection.
	if group.has(primary):
		group.erase(primary)
		group.insert(0, primary)
	return group


func _update_hover() -> void:
	var world_pos := WorldView.touched(get_viewport(), WorldView.mouse(self))
	var hits := _entities_at_point(world_pos)
	var next: Node = null
	if not hits.is_empty():
		# Nearest hit avoids flicker when several hitboxes overlap under the cursor.
		next = _nearest_entity(hits, world_pos)
	if next == hovered:
		return
	_set_hovered(next)


func _clear_hover() -> void:
	_set_hovered(null)


func _set_hovered(entity: Node) -> void:
	if hovered != null and is_instance_valid(hovered) and hovered.has_method("set_selection_hover"):
		hovered.call("set_selection_hover", false)
	hovered = entity
	if hovered != null and hovered.has_method("set_selection_hover"):
		hovered.call("set_selection_hover", true)


func _set_selected(entity: Node, group: Array = []) -> void:
	var previous := selected_group.duplicate()
	if selected != null and is_instance_valid(selected) and not previous.has(selected):
		previous.append(selected)
	_follow_sandbox_character(entity)
	selected = entity
	selected_group.clear()
	if entity != null:
		if group.is_empty():
			selected_group.append(entity)
		else:
			for node in group:
				if node != null and is_instance_valid(node) and not selected_group.has(node):
					selected_group.append(node)
	for node in previous:
		if node == null or not is_instance_valid(node):
			continue
		if selected_group.has(node):
			continue
		if node.has_method("set_selection_selected"):
			node.call("set_selection_selected", false)
	for node in selected_group:
		if node.has_method("set_selection_selected"):
			node.call("set_selection_selected", true)
	_disarm_attack_move()
	_refresh_circle_states()
	selection_changed.emit(selected)


## Sandbox: selecting one of the two test characters also hands the controls to it, so the
## HUD, build panel and RMB commands all follow the selection. Foreign entities keep the
## current character.
func _follow_sandbox_character(entity: Node) -> void:
	if not GameManager.sandbox_mode or not entity is Unit:
		return
	var unit := entity as Unit
	if not GameManager.is_sandbox_character(unit.peer_id) or not unit.is_alive():
		return
	if unit.peer_id == GameManager.local_peer_id():
		return
	GameManager.set_sandbox_active(unit.peer_id)
	## Own / enemy ring colours are relative to the character in play.
	for node in get_tree().get_nodes_in_group(CLICKABLE_GROUP):
		if node != entity and node.has_method("refresh_selection_visual"):
			node.call("refresh_selection_visual")


func _refresh_circle_states() -> void:
	for node in selected_group:
		if node != null and is_instance_valid(node) and node.has_method("refresh_selection_visual"):
			node.call("refresh_selection_visual")
	if selected != null and is_instance_valid(selected) and not selected_group.has(selected) \
			and selected.has_method("refresh_selection_visual"):
		selected.call("refresh_selection_visual")
	if hovered != null and is_instance_valid(hovered) and not selected_group.has(hovered) \
			and hovered != selected and hovered.has_method("refresh_selection_visual"):
		hovered.call("refresh_selection_visual")

## Buildings currently in the multi-select group (own structures only).
func selected_buildings() -> Array[Building]:
	var buildings: Array[Building] = []
	for node in selected_group:
		if node is Building and is_instance_valid(node):
			buildings.append(node as Building)
	return buildings


func _entities_at_point(world_pos: Vector2) -> Array:
	var hits: Array = []
	for node in get_tree().get_nodes_in_group(CLICKABLE_GROUP):
		## The place first: it is much cheaper than asking whether it can be seen.
		if node is Node2D and _is_hit(node as Node2D, world_pos) and _is_selectable(node):
			hits.append(node)
	return hits


## Entities with their own click shape (the square Item Shop) answer is_hit; the others are round.
func _is_hit(node: Node2D, world_pos: Vector2) -> bool:
	if node.has_method("is_hit"):
		return bool(node.call("is_hit", world_pos))
	return world_pos.distance_to(node.global_position) <= _hit_radius(node)


func _entities_in_rect(box: Rect2) -> Array:
	var hits: Array = []
	for node in get_tree().get_nodes_in_group(CLICKABLE_GROUP):
		if not _is_selectable(node):
			continue
		var pos := (node as Node2D).global_position
		var radius := _hit_radius(node)
		var entity_rect := Rect2(pos - Vector2(radius, radius), Vector2(radius, radius) * 2.0)
		if box.intersects(entity_rect):
			hits.append(node)
	return hits


func _is_selectable(node: Node) -> bool:
	if node == null or not is_instance_valid(node) or not node is Node2D:
		return false
	if node.has_method("is_alive") and not bool(node.call("is_alive")):
		return false
	## Fog of war: entities the local team cannot see right now cannot be hovered or picked.
	if not SelectionResolver.is_visible_to_local(node):
		return false
	if node.has_method("is_clickable"):
		return bool(node.call("is_clickable"))
	return true


func _hit_radius(node: Node) -> float:
	if node.has_method("selection_hit_radius"):
		return float(node.call("selection_hit_radius"))
	return 24.0


func _nearest_entity(candidates: Array, world_pos: Vector2) -> Node:
	var best: Node = null
	var best_distance := INF
	for candidate in candidates:
		if candidate == null or not candidate is Node2D:
			continue
		var distance := world_pos.distance_to((candidate as Node2D).global_position)
		if distance < best_distance:
			best_distance = distance
			best = candidate as Node
	return best


func _local_peer_id() -> int:
	return GameManager.local_peer_id()


func _auto_select_local_unit() -> void:
	var local_id := _local_peer_id()
	for node in get_tree().get_nodes_in_group(CLICKABLE_GROUP):
		if node is CollectorDrone or not _is_selectable(node):
			continue
		if node.has_method("is_local_controllable") and bool(node.call("is_local_controllable", local_id)):
			_set_selected(node)
			return


func _on_roster_changed() -> void:
	if selected != null and is_instance_valid(selected):
		if selected.has_method("is_alive") and not bool(selected.call("is_alive")):
			clear_selection()
			_auto_select_local_unit()
		else:
			if selected.has_method("refresh_selection_visual"):
				selected.call("refresh_selection_visual")
		return
	_auto_select_local_unit()

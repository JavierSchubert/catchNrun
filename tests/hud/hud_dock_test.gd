extends Node
## WP-40 / WP-41 (controls.README.md, ui_audio.README.md): the Item Shop and the Research panel
## are slim left docks without a full-screen dim, and they close without a Done / Leave press.
##   Shop: RMB in the world closes it AND moves the unit; LMB in the world closes it; RMB on
##         the dock closes it; Esc closes it; walking out of reach closes it; LMB on the dock
##         keeps it open.
##   Research: selecting the own center opens it, selecting anything else closes it; RMB on
##         the dock closes it; opening one dock closes the other.
## Clicks go through Viewport.push_input, so the real order _input → GUI → _unhandled_input
## is exercised (the shop closes in _input before the unit handles the same RMB).
##   godot --headless --path . res://tests/hud/hud_dock_test.tscn

const HUNTER_SCENE := preload("res://src/units/hunter/hunter.tscn")
const SHOP_SCENE := preload("res://src/buildings/item_shop/item_shop.tscn")
const CENTER_SCENE := preload("res://src/buildings/research_center.tscn")
const WALL_SCENE := preload("res://src/buildings/wall.tscn")
const SHOP_PANEL_SCENE := preload("res://ui/hud/item_shop_panel/item_shop_panel.tscn")
const RESEARCH_PANEL_SCENE := preload("res://ui/hud/research_panel/research_panel.tscn")
const SELECTION_SCRIPT := preload("res://src/selection/selection_manager.gd")
const HudDock := preload("res://ui/hud/widgets/hud_dock.gd")
const INVENTORY_SCRIPT := preload("res://ui/hud/hunter_inventory_panel.gd")
const LOCAL_PEER := 1

var _failures: PackedStringArray = PackedStringArray()
var _world: Node2D
var _selection: SelectionManager
var _shop_panel: ItemShopPanel
var _research_panel: ResearchPanel
var _inventory: Panel
var _hunter: Unit
var _shop: ItemShop


func _ready() -> void:
	GameManager.prepare_game_test()
	var entry: Dictionary = GameManager.players[LOCAL_PEER]
	entry["role"] = RoleConfig.Role.HUNTER
	entry["crystals"] = 5000.0
	GameManager.players[LOCAL_PEER] = entry
	GameManager._set_phase(GameManager.Phase.HUNTER_ACTIVE)
	await _build_scene()

	_test_layout()
	await _test_shop_world_rmb_closes_and_moves()
	await _test_shop_world_lmb_closes()
	await _test_shop_dock_clicks()
	await _test_inventory_sells()
	await _test_shop_escape()
	await _test_shop_walk_away()
	await _test_research_follows_selection()
	await _test_research_dock_rmb()
	await _test_one_dock_at_a_time()
	await _test_sandbox_shift()

	if _failures.is_empty():
		print("PASS: hud dock")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _build_scene() -> void:
	_world = Node2D.new()
	add_child(_world)
	_selection = SELECTION_SCRIPT.new() as SelectionManager
	_selection.name = "SelectionManager"
	_world.add_child(_selection)
	_shop = SHOP_SCENE.instantiate() as ItemShop
	_shop.name = "DockShop"
	_world.add_child(_shop)
	_shop.global_position = Vector2(1200, 900) ## Inside the map: units are clamped to it.
	_hunter = HUNTER_SCENE.instantiate() as Unit
	_hunter.name = str(LOCAL_PEER) ## Unit reads its peer id from the node name.
	_world.add_child(_hunter)
	var ui := CanvasLayer.new()
	add_child(ui)
	_inventory = INVENTORY_SCRIPT.new()
	_inventory.position = Vector2(700, 800)
	_inventory.size = Vector2(134, 200)
	ui.add_child(_inventory)
	_shop_panel = SHOP_PANEL_SCENE.instantiate() as ItemShopPanel
	ui.add_child(_shop_panel)
	_research_panel = RESEARCH_PANEL_SCENE.instantiate() as ResearchPanel
	ui.add_child(_research_panel)
	await get_tree().physics_frame
	await get_tree().process_frame


func _test_layout() -> void:
	for panel in [_shop_panel, _research_panel]:
		var label := str((panel as Node).name)
		_check((panel as Node).get_node_or_null("Dim") == null, "%s has no full-screen dim" % label)
		_eq((panel as Control).mouse_filter, Control.MOUSE_FILTER_IGNORE, "%s root lets world clicks through" % label)
		var frame := (panel as Node).get_node("%Frame") as Control
		_near(frame.offset_left, HudDock.LEFT, "%s dock sits on the left edge" % label)
		_near(frame.offset_right - frame.offset_left, HudDock.WIDTH, "%s dock is %d px wide" % [label, int(HudDock.WIDTH)])
		_near(frame.offset_top, HudDock.TOP, "%s dock starts below the status line" % label)
		_near(frame.offset_bottom, -HudDock.BOTTOM_INSET, "%s dock ends above the match timer" % label)
		_near(frame.anchor_bottom, 1.0, "%s dock follows the screen height" % label)
	_check((_shop_panel.get_node("%LeaveButton") as Button).text == "×", "the shop keeps a small × close button")
	_check(_research_panel.get_node_or_null("%CloseButton") != null, "the research dock keeps a small × close button")


func _test_shop_world_rmb_closes_and_moves() -> void:
	await _stand_at_shop()
	_shop_panel.open_shop()
	_check(_shop_panel.is_open(), "the shop opens")
	var had_order := _hunter.movement.has_order()
	_click(MOUSE_BUTTON_RIGHT, _outside_dock())
	await get_tree().process_frame
	_check(not _shop_panel.is_open(), "RMB in the world closes the shop")
	_check(_hunter.movement.has_order() and not had_order, "the same RMB still moves the unit")


func _test_shop_world_lmb_closes() -> void:
	await _stand_at_shop()
	_shop_panel.open_shop()
	_click(MOUSE_BUTTON_LEFT, _outside_dock())
	await get_tree().process_frame
	_check(not _shop_panel.is_open(), "LMB in the world closes the shop")


func _test_shop_dock_clicks() -> void:
	await _stand_at_shop()
	_shop_panel.open_shop()
	_click(MOUSE_BUTTON_LEFT, _inside_dock(_shop_panel))
	await get_tree().process_frame
	_check(_shop_panel.is_open(), "LMB on the dock keeps the shop open")
	var had_order := _hunter.movement.has_order()
	_click(MOUSE_BUTTON_RIGHT, _inside_dock(_shop_panel))
	await get_tree().process_frame
	_check(not _shop_panel.is_open(), "RMB on the dock closes the shop")
	_eq(_hunter.movement.has_order(), had_order, "RMB on the dock is not a move command")


## The HUD inventory: one slot per item; with the shop open a click sells a level and the shop
## stays open, without it a click does nothing.
func _test_inventory_sells() -> void:
	await _stand_at_shop()
	_hunter.shop_inventory = PackedStringArray()
	for id in ["shop_blade", "shop_blade", "shop_armor"]:
		_hunter._server_shop_buy(id)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(_inventory.visible, "the Hunter sees his inventory")
	_eq(_inventory.slot_count(), ShopCatalog.slots_for_role(RoleConfig.Role.HUNTER), "it has every slot")
	var slot := _inventory.find_child("Slot1", true, false) as Button
	_eq((slot.get_node("Level") as Label).text, "2", "the first slot shows the Blade's level")
	_click(MOUSE_BUTTON_LEFT, slot.get_global_rect().get_center())
	await get_tree().process_frame
	_eq(_hunter.shop_inventory.size(), 3, "away from the shop dock a click sells nothing")
	_shop_panel.open_shop()
	_click(MOUSE_BUTTON_LEFT, slot.get_global_rect().get_center())
	await get_tree().process_frame
	_eq(ShopCatalog.level_of(_hunter.shop_inventory, "shop_blade"), 1, "with the shop open the click sells a level")
	_check(_shop_panel.is_open(), "and the shop stays open")
	_shop_panel.close_shop()
	_hunter._server_shop_sell_item("shop_blade")
	_hunter._server_shop_sell_item("shop_armor")


func _test_shop_escape() -> void:
	await _stand_at_shop()
	_shop_panel.open_shop()
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	get_viewport().push_input(esc)
	await get_tree().process_frame
	_check(not _shop_panel.is_open(), "Esc closes the shop")


func _test_shop_walk_away() -> void:
	await _stand_at_shop()
	_shop_panel.open_shop()
	_shop_panel._process(0.0)
	_check(_shop_panel.is_open(), "the shop stays open inside its reach")
	_hunter.global_position = _shop.global_position + Vector2(ItemShop.interaction_reach() + 200.0, 0.0)
	_shop_panel._process(0.0)
	_check(not _shop_panel.is_open(), "walking out of the shop's reach closes it")


func _test_research_follows_selection() -> void:
	var center := _own_building(CENTER_SCENE, "DockCenter", Vector2(-1500, -900))
	await get_tree().process_frame
	_selection.select_entity(center)
	_check(_research_panel.is_open(), "selecting the own Research Center opens its dock")
	var wall := _own_building(WALL_SCENE, "DockWall", Vector2(-1300, -900))
	await get_tree().process_frame
	_selection.select_entity(wall)
	_check(not _research_panel.is_open(), "selecting something else closes the research dock")
	_selection.select_entity(center)
	_check(_research_panel.is_open(), "re-selecting the center opens it again")
	_selection.clear_selection()
	_check(not _research_panel.is_open(), "clicking into empty space (clear selection) closes it")
	center.owner_peer_id = 99
	_selection.select_entity(center)
	_check(not _research_panel.is_open(), "a foreign Research Center opens nothing")
	center.owner_peer_id = LOCAL_PEER
	_selection.clear_selection()
	wall.free()
	center.free()


func _test_research_dock_rmb() -> void:
	var center := _own_building(CENTER_SCENE, "DockCenterRmb", Vector2(-1500, -500))
	await get_tree().process_frame
	_research_panel.open_for(center)
	_check(_research_panel.is_open(), "the research dock opens for the own center")
	_click(MOUSE_BUTTON_LEFT, _inside_dock(_research_panel))
	await get_tree().process_frame
	_check(_research_panel.is_open(), "LMB on the research dock keeps it open")
	_click(MOUSE_BUTTON_RIGHT, _inside_dock(_research_panel))
	await get_tree().process_frame
	_check(not _research_panel.is_open(), "RMB on the research dock closes it")
	center.free()


func _test_one_dock_at_a_time() -> void:
	var center := _own_building(CENTER_SCENE, "DockCenterSwap", Vector2(-1500, -100))
	await get_tree().process_frame
	await _stand_at_shop()
	_research_panel.open_for(center)
	_shop_panel.open_shop()
	_check(_shop_panel.is_open() and not _research_panel.is_open(), "opening the shop closes the research dock")
	_research_panel.open_for(center)
	_check(_research_panel.is_open() and not _shop_panel.is_open(), "opening the research dock closes the shop")
	_research_panel.close_panel()
	center.free()


## While the sandbox god-mode column is visible the dock moves right of it (x 288).
func _test_sandbox_shift() -> void:
	var chrome := Control.new()
	chrome.add_to_group(HudDock.SANDBOX_LAYOUT_GROUP)
	add_child(chrome)
	await _stand_at_shop()
	_shop_panel.open_shop()
	var frame := _shop_panel.get_node("%Frame") as Control
	_near(frame.offset_left, HudDock.SANDBOX_LEFT, "with visible sandbox chrome the dock starts right of it")
	_shop_panel.close_shop()
	chrome.visible = false
	_shop_panel.open_shop()
	_near(frame.offset_left, HudDock.LEFT, "with hidden sandbox chrome the dock is back on the left edge")
	_shop_panel.close_shop()
	chrome.free()


func _stand_at_shop() -> void:
	_hunter.global_position = _shop.global_position + Vector2(ItemShop.interaction_reach() * 0.5, 0.0)
	_hunter.movement.clear_order()
	await get_tree().physics_frame


func _own_building(scene: PackedScene, node_name: String, at: Vector2) -> Building:
	var building := scene.instantiate() as Building
	building.name = node_name
	building.owner_peer_id = LOCAL_PEER
	_world.add_child(building)
	building.global_position = at
	return building


## `at` is in logical HUD coordinates (1920×1080, canvas_items stretch). push_input expects
## window coordinates (the headless window is tiny), so apply the stretch transform first.
func _click(button: MouseButton, logical: Vector2) -> void:
	var at := get_viewport().get_final_transform() * logical
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	get_viewport().push_input(motion)
	var press := InputEventMouseButton.new()
	press.button_index = button
	press.pressed = true
	press.position = at
	press.global_position = at
	get_viewport().push_input(press)
	var release := press.duplicate() as InputEventMouseButton
	release.pressed = false
	get_viewport().push_input(release)


func _inside_dock(panel: Control) -> Vector2:
	var frame := panel.get_node("%Frame") as Control
	## Lower half of the dock: empty list area, below the tabs.
	var rect := frame.get_global_rect()
	return Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y + rect.size.y * 0.85)


func _outside_dock() -> Vector2:
	var view := get_viewport().get_visible_rect().size
	return Vector2(view.x * 0.7, view.y * 0.45)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _eq(actual: Variant, expected: Variant, message: String) -> void:
	if actual != expected:
		_failures.append("%s (got %s, expected %s)" % [message, actual, expected])


func _near(actual: float, expected: float, message: String) -> void:
	if absf(actual - expected) > 0.01:
		_failures.append("%s (got %s, expected %s)" % [message, actual, expected])

class_name ItemShopPanel
extends Control
## Item Shop dock (WP-41): Hunter items (buy) + inventory (sell), opened via RMB on ItemShop.
## A slim column on the left screen edge like the League of Legends shop (HudDock), with no
## full-screen dim: the world stays visible and clickable.
##
## Closing (WP-40 / WP-41, controls.README.md): the shop belongs to the place, so it closes on
## any world click — RMB also runs its move / command, LMB its selection — on RMB on the dock,
## on Esc, on the × button, and by itself once the own unit walks out of
## the shop's reach (ItemShop.in_reach).
##
## Since WP-32 (H-15) every item has a few levels: a buy row shows the item name, what the next
## level adds, its price (green / red) + the owned level ("Max" at the top). The inventory shows
## one row per item; a click sells its last level, Shift + click the whole item. The slots of the
## HUD inventory (hunter_inventory_panel.gd) sell the same way while the shop is open.

## Preloaded so the panel does not depend on the global class cache.
const UpgradeRowScript := preload("res://ui/hud/widgets/upgrade_row.gd")
const HudDock := preload("res://ui/hud/widgets/hud_dock.gd")
const InventoryPanel := preload("res://ui/hud/hunter_inventory_panel.gd")
## Extra gap past the shop's reach (ItemShop.in_reach) before walking away closes the shop.
const REACH_SLACK := 24.0

@onready var _frame: Control = %Frame
@onready var _title: Label = %Title
@onready var _hint: Label = %Hint
@onready var _buy_tab: Button = %BuyTab
@onready var _inv_tab: Button = %InvTab
@onready var _buy_list: VBoxContainer = %BuyList
@onready var _inv_list: VBoxContainer = %InvList
@onready var _leave_button: Button = %LeaveButton

var _showing_inventory := false
var _last_crystals := -1.0
var _last_inventory_sig := ""


func _ready() -> void:
	add_to_group("item_shop_ui")
	add_to_group(HudDock.GROUP)
	## Only the dock column takes the mouse; everything around it reaches the world.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	HudDock.apply_layout(_frame)
	visible = false
	_buy_tab.pressed.connect(func() -> void: _showing_inventory = false; _refresh(true))
	_inv_tab.pressed.connect(func() -> void: _showing_inventory = true; _refresh(true))
	_leave_button.pressed.connect(close_shop)
	set_process(false)
	set_process_input(true)
	set_process_unhandled_input(true)


func is_open() -> bool:
	return visible


func open_shop() -> void:
	HudDock.close_others(self)
	HudDock.apply_layout(_frame)
	visible = true
	set_process(true)
	_showing_inventory = false
	_refresh(true)


func close_shop() -> void:
	visible = false
	set_process(false)
	_last_crystals = -1.0
	_last_inventory_sig = ""


## HudDock: another dock opened.
func close_dock() -> void:
	if visible:
		close_shop()


func _process(_delta: float) -> void:
	if not visible:
		return
	if _walked_away():
		close_shop()
		return
	_refresh(false)


## Runs before the GUI and before the units' _unhandled_input, so a world click closes the
## shop first and then still performs its own move / selection (not consumed).
func _input(event: InputEvent) -> void:
	if not visible or not HudDock.is_command_press(event):
		return
	var click := event as InputEventMouseButton
	if HudDock.press_inside(_frame, click):
		if click.button_index == MOUSE_BUTTON_RIGHT:
			close_shop()
			get_viewport().set_input_as_handled()
		return
	## The HUD inventory sells while the shop is open, so a click on it must not close the shop.
	var inventory := get_tree().get_first_node_in_group(InventoryPanel.GROUP) as Control
	if click.button_index == MOUSE_BUTTON_LEFT and HudDock.press_inside(inventory, click):
		return
	close_shop()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
			close_shop()
			get_viewport().set_input_as_handled()


## True when the own unit is gone, dead, or has left the shop's reach.
func _walked_away() -> bool:
	var unit := _local_unit()
	var shop := get_tree().get_first_node_in_group("item_shop") as ItemShop
	if unit == null or shop == null:
		return false
	if not unit.is_alive():
		return true
	return not unit.in_shop_range(shop, REACH_SLACK)


func _refresh(force: bool) -> void:
	var unit := _local_unit()
	var role := unit.role() if unit != null else RoleConfig.Role.RUNNER
	var crystals := GameManager.crystals_for(GameManager.local_peer_id())
	var inventory_sig := ",".join(PackedStringArray(unit.shop_inventory)) if unit != null else ""
	_title.text = "Item Shop"
	_buy_tab.button_pressed = not _showing_inventory
	_inv_tab.button_pressed = _showing_inventory
	_buy_list.visible = not _showing_inventory
	_inv_list.visible = _showing_inventory
	if _showing_inventory:
		_hint.text = "Click: sell the last level · Shift + click: sell the item. You get back what you paid."
		if force or inventory_sig != _last_inventory_sig:
			_rebuild_inventory(unit)
			_last_inventory_sig = inventory_sig
	else:
		if role != RoleConfig.Role.HUNTER:
			_hint.text = "Hunter upgrades only — Runner catalog coming later"
		else:
			_hint.text = "Click to buy the next level · %d / %d inventory slots used" % [
				ShopCatalog.slot_items(unit.shop_inventory).size() if unit != null else 0,
				ShopCatalog.slots_for_role(role),
			]
		if force or not is_equal_approx(crystals, _last_crystals) or inventory_sig != _last_inventory_sig:
			_rebuild_buy(role, crystals, unit)
			_last_crystals = crystals
			_last_inventory_sig = inventory_sig


func _rebuild_buy(role: int, crystals: float, unit: Unit) -> void:
	_clear_children(_buy_list)
	var entries := ShopCatalog.items_for_role(role)
	if entries.is_empty():
		var empty := Label.new()
		empty.text = "No upgrades available for your role"
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_buy_list.add_child(empty)
		return
	var inventory := unit.shop_inventory if unit != null else PackedStringArray()
	var recommended := Guidance.item(inventory) if SettingsManager.hints else ""
	for entry in entries:
		var id := str(entry.get("id", ""))
		var card := _make_buy_card(entry, ShopCatalog.level_of(inventory, id), crystals, ShopCatalog.has_room(inventory, id))
		_buy_list.add_child(card)
		Guidance.mark(card, id == recommended)


func _rebuild_inventory(unit: Unit) -> void:
	_clear_children(_inv_list)
	if unit == null or unit.shop_inventory.is_empty():
		var empty := Label.new()
		empty.text = "Inventory empty"
		_inv_list.add_child(empty)
		return
	## One row per item (first-bought order); its level = copies in the inventory.
	var seen: PackedStringArray = []
	for owned in unit.shop_inventory:
		var item_id := str(owned)
		if seen.has(item_id):
			continue
		seen.append(item_id)
		var entry := ShopCatalog.item_by_id(item_id)
		var level := ShopCatalog.level_of(unit.shop_inventory, item_id)
		var refund := ShopCatalog.refund_for(entry, level)
		_inv_list.add_child(_make_inv_card(entry, item_id, level, refund))


func _make_buy_card(entry: Dictionary, level: int, crystals: float, has_room: bool) -> Button:
	## Display only — the host charges the same ShopCatalog.cost_for in _server_shop_buy.
	var maxed := ShopCatalog.is_max_level(entry, level)
	var cost := ShopCatalog.cost_for(entry, level)
	var affordable := crystals >= cost
	var card := UpgradeRowScript.new()
	card.disabled = maxed or not affordable or not has_room
	card.set_icon_tint(ShopCatalog.icon_tint(entry))
	var bonuses := ShopCatalog.bonuses(entry, level)
	var main: Dictionary = bonuses[0]
	var detail := StatIcons.display_name(int(main.stat) as StatBlock.Stat)
	if bonuses.size() > 1:
		var extra: Dictionary = bonuses[1]
		detail = StatIcons.format_bonus(int(extra.stat), float(extra.value), bool(extra.percent))
	if not has_room:
		detail = "No free slot"
	card.set_entry(
		ShopCatalog.icon_of(entry),
		ShopCatalog.display_name(entry),
		"Max" if maxed else StatIcons.format_amount(int(main.stat), float(main.value), bool(main.percent)),
		detail,
	)
	if maxed:
		card.clear_cost()
	else:
		card.set_cost(cost, affordable)
	card.set_level(level, ShopCatalog.max_level_of(entry))
	var owned := "Owned: %s" % ShopCatalog.format_total(entry, level) if level > 0 else "Not owned yet"
	var next := "Max level reached" if maxed else "Lv %d → %d: %s for %s" % [
		level, level + 1, ShopCatalog.format_bonus(entry, level), _cost_line(cost)
	]
	if not has_room:
		next = "Every inventory slot is taken: sell an item first"
	card.set_custom_tooltip("%s\n%s\n%s" % [ShopCatalog.display_name(entry), next, owned])
	var item_id := str(entry.get("id", ""))
	card.pressed.connect(func() -> void: _buy(item_id))
	return card


func _make_inv_card(entry: Dictionary, item_id: String, level: int, refund: float) -> Button:
	var card := UpgradeRowScript.new()
	if entry.is_empty():
		card.disabled = true
		card.set_entry(null, "?", "", "")
		return card
	card.set_icon_tint(ShopCatalog.icon_tint(entry))
	card.set_entry(
		ShopCatalog.icon_of(entry),
		ShopCatalog.display_name(entry),
		"Sell",
		ShopCatalog.format_total(entry, level),
	)
	card.set_level(level)
	card.set_cost(refund, true)
	card.set_custom_tooltip("%s Lv %d (%s)\nClick: sell one level for %s\nShift + click: sell the item for %s" % [
		ShopCatalog.display_name(entry), level, ShopCatalog.format_total(entry, level), _cost_line(refund),
		_cost_line(ShopCatalog.refund_all(entry, level))
	])
	card.pressed.connect(func() -> void: _sell(item_id, Input.is_key_pressed(KEY_SHIFT)))
	return card


func _cost_line(cost: float) -> String:
	return "%d Crystals" % int(cost)


func _buy(item_id: String) -> void:
	var unit := _local_unit()
	if unit == null:
		return
	unit.request_shop_buy(item_id)


## Sells the newest copy of `item_id`, i.e. its last level, or all of them.
func _sell(item_id: String, whole_item := false) -> void:
	var unit := _local_unit()
	if unit == null:
		return
	if whole_item:
		unit.request_shop_sell_item(item_id)
		return
	var index := unit.shop_inventory.rfind(item_id)
	if index >= 0:
		unit.request_shop_sell(index)


func _local_unit() -> Unit:
	return SelectionQueries.unit_for_peer(get_tree(), GameManager.local_peer_id(), true)


func _clear_children(host: Node) -> void:
	for child in host.get_children():
		host.remove_child(child)
		child.queue_free()

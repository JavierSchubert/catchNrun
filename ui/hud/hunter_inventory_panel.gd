extends Panel
## The Hunter's inventory in the bottom band, left of the selection panel (docs/controls.README.md
## §1.5.1): one slot per item with its level. While the Item Shop is open a click sells the last
## level of the item and Shift + click the whole item; away from the shop it only shows.
##
## No class_name on purpose: hud.tscn and the shop panel use the script directly.

const GROUP := "hunter_inventory"
const COLUMNS := 2
const SLOT_SIZE := Vector2(54, 54)
const SLOT_GAP := 7
const FILLED := Color("#5d7590")

var _buttons: Array[Button] = []
var _signature := ""


func _ready() -> void:
	add_to_group(GROUP)
	add_theme_stylebox_override("panel", preload("res://ui/hud/minimap/minimap_frame_style.tres"))
	mouse_filter = Control.MOUSE_FILTER_STOP
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var grid := GridContainer.new()
	grid.name = "Slots"
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", SLOT_GAP)
	grid.add_theme_constant_override("v_separation", SLOT_GAP)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(grid)
	for index in ShopCatalog.slots_for_role(RoleConfig.Role.HUNTER):
		var button := _make_slot(index)
		grid.add_child(button)
		_buttons.append(button)


func _process(_delta: float) -> void:
	var hunter := _local_hunter()
	visible = hunter != null
	if hunter == null:
		_signature = ""
		return
	var selling := _shop_open()
	var signature := "%s|%s" % [",".join(hunter.shop_inventory), selling]
	if signature != _signature:
		_signature = signature
		_show(hunter.shop_inventory, selling)


func slot_count() -> int:
	return _buttons.size()


func _show(inventory: PackedStringArray, selling: bool) -> void:
	var items := ShopCatalog.slot_items(inventory)
	for index in _buttons.size():
		var button := _buttons[index]
		var filled := index < items.size()
		var entry := ShopCatalog.item_by_id(items[index]) if filled else {}
		var level := ShopCatalog.level_of(inventory, items[index]) if filled else 0
		var icon := button.get_node("Icon") as TextureRect
		icon.texture = ShopCatalog.icon_of(entry) if filled else null
		icon.modulate = ShopCatalog.icon_tint(entry)
		(button.get_node("Level") as Label).text = str(level) if filled else ""
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if filled and selling else Control.CURSOR_ARROW
		button.tooltip_text = _tooltip(entry, level, selling) if filled else "Free slot: buy an item at the Item Shop"
		_style(button, filled, filled and level >= ShopCatalog.max_level_of(entry))


func _tooltip(entry: Dictionary, level: int, selling: bool) -> String:
	var lines: PackedStringArray = [
		"%s Lv %d / %d" % [ShopCatalog.display_name(entry), level, ShopCatalog.max_level_of(entry)],
		ShopCatalog.format_total(entry, level),
	]
	if selling:
		lines.append("Click: sell Lv %d for %d Crystals" % [level, int(ShopCatalog.refund_for(entry, level))])
		lines.append("Shift + click: sell the item for %d Crystals" % int(ShopCatalog.refund_all(entry, level)))
	else:
		lines.append("Sell it at the Item Shop")
	return "\n".join(lines)


func _on_slot_pressed(index: int) -> void:
	var hunter := _local_hunter()
	if hunter == null or not _shop_open():
		return
	var items := ShopCatalog.slot_items(hunter.shop_inventory)
	if index >= items.size():
		return
	if Input.is_key_pressed(KEY_SHIFT):
		hunter.request_shop_sell_item(items[index])
	else:
		hunter.request_shop_sell(hunter.shop_inventory.rfind(items[index]))


func _make_slot(index: int) -> Button:
	var button := Button.new()
	button.name = "Slot%d" % (index + 1)
	button.custom_minimum_size = SLOT_SIZE
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(_on_slot_pressed.bind(index))
	var icon := TextureRect.new()
	icon.name = "Icon"
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 7)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(icon)
	var level := Label.new()
	level.name = "Level"
	level.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 3)
	level.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	level.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	level.add_theme_font_size_override("font_size", 16)
	level.add_theme_constant_override("outline_size", 5)
	level.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	level.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(level)
	_style(button, false, false)
	return button


func _style(button: Button, filled: bool, maxed: bool) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = FILLED.darkened(0.7) if filled else Color(0.0, 0.0, 0.0, 0.35)
	box.border_color = Color(0.95, 0.78, 0.3) if maxed else (FILLED if filled else Color(1, 1, 1, 0.12))
	box.set_border_width_all(2)
	box.set_corner_radius_all(6)
	var hover := box.duplicate() as StyleBoxFlat
	hover.bg_color = FILLED.darkened(0.5) if filled else box.bg_color
	for state in ["normal", "disabled"]:
		button.add_theme_stylebox_override(state, box)
	for state in ["hover", "pressed", "hover_pressed"]:
		button.add_theme_stylebox_override(state, hover)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


func _shop_open() -> bool:
	var shop := get_tree().get_first_node_in_group("item_shop_ui")
	return shop != null and bool(shop.call("is_open"))


func _local_hunter() -> Unit:
	var unit := SelectionQueries.unit_for_peer(get_tree(), GameManager.local_peer_id(), false)
	return unit if unit != null and unit.role() == RoleConfig.Role.HUNTER else null

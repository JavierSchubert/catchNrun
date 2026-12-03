class_name SandboxBalanceEditor
extends Control
## Sandbox overlay that edits every balance number while the game runs
## (docs/sandbox.README.md). Built by the sandbox debug panel; never part of a real match.
##
## Left: the sheets SandboxBalanceCatalog found under res://balance/, grouped by directory.
## Right: one row per @export field of the selected sheet, a per-level table as one row per
## entry. Typing a value writes it straight into the live Resource through
## SandboxBalanceTuner, which also re-seeds standing structures and units — so a tower damage
## change shows up on the next shot, an upgrade cost on the next click.
##
## Pure presentation: it owns no balance rule and no default. Every value shown comes from the
## resource, every reset comes from the snapshot the tuner took of the file on disk.

## Width of the sheet list on the left.
const TREE_WIDTH := 300.0
const PANEL_SIZE := Vector2(1180.0, 760.0)
const ACCENT := Color(0.95, 0.82, 0.35)
const CHANGED_COLOR := Color(1.0, 0.78, 0.35)
const PLAIN_COLOR := Color(0.82, 0.88, 0.94)

var _sheets: Array[Dictionary] = []
var _selected_key := ""
var _filter := ""

var _tree: Tree
var _fields_box: VBoxContainer
var _status: Label
var _search: LineEdit
var _save_button: Button
var _title: Label
## Guard while rebuilding rows, so programmatic value changes do not write back.
var _building_rows := false


func _ready() -> void:
	name = "SandboxBalanceEditor"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	## Swallows clicks so editing numbers never also issues a move order in the world.
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	## A CenterContainer does the centring, so the panel needs no offset arithmetic and
	## stays centred when the window is resized.
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = PANEL_SIZE
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _panel_style())
	centre.add_child(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	_build_header(column)
	_build_body(column)
	_build_footer(column)
	reload()


## Rebuilds the sheet list from disk. Cheap enough to call on every open.
func reload() -> void:
	_sheets = SandboxBalanceCatalog.sheets()
	## Also falls back when the remembered sheet is gone (a .tres was renamed or removed),
	## so the right-hand pane is never blank with no way back.
	if _selected_sheet().is_empty() and not _sheets.is_empty():
		_selected_key = str(_sheets[0]["key"])
	_rebuild_tree()
	_rebuild_fields()
	_refresh_status()


func open_editor() -> void:
	reload()
	visible = true
	if _search != null:
		_search.grab_focus()


func close_editor() -> void:
	visible = false


func toggle() -> void:
	if visible:
		close_editor()
	else:
		open_editor()


## _input, not _unhandled_input: the search field has focus right after F2 and would swallow Esc.
func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey:
		return
	var key := event as InputEventKey
	if key.pressed and not key.echo and key.physical_keycode == KEY_ESCAPE:
		close_editor()
		get_viewport().set_input_as_handled()


# --- Shell -----------------------------------------------------------------------------

func _build_header(parent: Node) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)

	_title = Label.new()
	_title.text = "Balance editor"
	_title.add_theme_font_size_override("font_size", 20)
	_title.add_theme_color_override("font_color", ACCENT)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_title)

	_search = LineEdit.new()
	_search.placeholder_text = "Filter fields and sheets"
	_search.custom_minimum_size = Vector2(260, 32)
	_search.text_changed.connect(func(text: String) -> void:
		_filter = text.strip_edges().to_lower()
		_rebuild_tree()
		_rebuild_fields()
	)
	row.add_child(_search)

	_add_button(row, "Reset all", "Put every edited value back to the one in its .tres.", _reset_all)
	_save_button = _add_button(
		row,
		"Save to .tres",
		"Write the changed values into the balance files. Only works when res:// is a real folder.",
		_save_all
	)
	_add_button(row, "Close", "Close the editor (Esc).", close_editor)


func _reset_all() -> void:
	var count := SandboxBalanceTuner.reset_all(get_tree())
	GameLog.info("SANDBOX", "balance: %d field(s) reset" % count)
	_rebuild_fields()


func _save_all() -> void:
	var written := SandboxBalanceTuner.save_to_disk()
	_rebuild_fields()
	if written.is_empty():
		_status.text = "Nothing saved — no changes, or res:// is read-only in this build."
	else:
		_status.text = "Saved %d file(s): %s" % [written.size(), ", ".join(written)]


func _build_body(parent: Node) -> void:
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(body)

	_tree = Tree.new()
	_tree.custom_minimum_size = Vector2(TREE_WIDTH, 0)
	_tree.hide_root = true
	_tree.allow_reselect = true
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree.item_selected.connect(_on_sheet_selected)
	body.add_child(_tree)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)

	_fields_box = VBoxContainer.new()
	_fields_box.add_theme_constant_override("separation", 4)
	_fields_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_fields_box)


func _build_footer(parent: Node) -> void:
	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 13)
	_status.add_theme_color_override("font_color", PLAIN_COLOR)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(_status)


# --- Sheet list ------------------------------------------------------------------------

func _rebuild_tree() -> void:
	if _tree == null:
		return
	_tree.clear()
	var root := _tree.create_item()
	var group_items := {}
	var selected_item: TreeItem = null
	for sheet in _sheets:
		if not _sheet_matches(sheet):
			continue
		var group := str(sheet["group"])
		if not group_items.has(group):
			var group_item := _tree.create_item(root)
			group_item.set_text(0, group)
			group_item.set_custom_color(0, ACCENT)
			group_item.set_selectable(0, false)
			group_items[group] = group_item
		var item := _tree.create_item(group_items[group])
		item.set_text(0, str(sheet["label"]))
		item.set_metadata(0, str(sheet["key"]))
		if str(sheet["key"]) == _selected_key:
			selected_item = item
	if selected_item != null:
		selected_item.select(0)


## A sheet is listed when the filter matches its label, its group, or any of its field names.
func _sheet_matches(sheet: Dictionary) -> bool:
	if _filter.is_empty():
		return true
	if _filter in str(sheet["label"]).to_lower() or _filter in str(sheet["group"]).to_lower():
		return true
	for field in SandboxBalanceCatalog.fields(sheet["resource"] as Resource):
		if _filter in str(field["name"]).to_lower():
			return true
	return false


func _on_sheet_selected() -> void:
	var item := _tree.get_selected()
	if item == null:
		return
	var key: Variant = item.get_metadata(0)
	if key == null:
		return
	_selected_key = str(key)
	_rebuild_fields()


func _selected_sheet() -> Dictionary:
	for sheet in _sheets:
		if str(sheet["key"]) == _selected_key:
			return sheet
	return {}


# --- Field rows ------------------------------------------------------------------------

func _rebuild_fields() -> void:
	if _fields_box == null:
		return
	_building_rows = true
	for child in _fields_box.get_children():
		## Removed first, so the rows built below are the only children this frame.
		_fields_box.remove_child(child)
		child.queue_free()
	var sheet := _selected_sheet()
	if sheet.is_empty():
		_building_rows = false
		return
	var resource: Resource = sheet["resource"]
	var path := str(sheet["path"])
	_title.text = "Balance editor — %s  (%s)" % [str(sheet["label"]), path]
	var shown := 0
	for field in SandboxBalanceCatalog.fields(resource):
		if not _field_matches(str(field["name"])):
			continue
		shown += 1
		if bool(field["table"]):
			_add_table_rows(resource, path, field)
		else:
			_add_value_row(resource, path, field)
	if shown == 0:
		var empty := Label.new()
		empty.text = "No field of this sheet matches the filter."
		empty.add_theme_color_override("font_color", PLAIN_COLOR)
		_fields_box.add_child(empty)
	_building_rows = false
	_refresh_status()


## With an active filter only matching fields are shown; the sheet label already matched, so
## a sheet selected by name still shows everything.
func _field_matches(field_name: String) -> bool:
	if _filter.is_empty():
		return true
	var sheet := _selected_sheet()
	if not sheet.is_empty() and _filter in str(sheet["label"]).to_lower():
		return true
	return _filter in field_name.to_lower()


func _add_value_row(resource: Resource, path: String, field: Dictionary) -> void:
	var property := str(field["name"])
	var row := _row(str(field["label"]))
	if int(field["type"]) == TYPE_BOOL:
		var check := CheckBox.new()
		check.button_pressed = bool(resource.get(property))
		check.focus_mode = Control.FOCUS_NONE
		check.toggled.connect(func(on: bool) -> void:
			if _building_rows:
				return
			SandboxBalanceTuner.set_value(resource, property, on, path, get_tree())
			_rebuild_fields()
		)
		row.add_child(check)
		_add_reset(row, resource, property, path)
		return
	var is_int := int(field["type"]) == TYPE_INT
	var spin := _spin_box(float(resource.get(property)), is_int)
	spin.value_changed.connect(func(value: float) -> void:
		if _building_rows:
			return
		var typed: Variant = int(round(value)) if is_int else value
		if SandboxBalanceTuner.set_value(resource, property, typed, path, get_tree()):
			_refresh_status()
			_mark_row_changed(row, resource, property)
	)
	row.add_child(spin)
	_add_reset(row, resource, property, path)


## A per-level / per-rank table becomes one row per entry, labelled with the level it drives
## (entry [0] is level 1, matching BuildingDef / SkillDef / ResearchDef).
func _add_table_rows(resource: Resource, path: String, field: Dictionary) -> void:
	var property := str(field["name"])
	var table: Variant = resource.get(property)
	if table == null or table.size() == 0:
		var hint := Label.new()
		hint.text = "%s — empty (the growth formula below is used)" % str(field["label"])
		hint.add_theme_font_size_override("font_size", 12)
		hint.add_theme_color_override("font_color", Color(0.62, 0.70, 0.78))
		_fields_box.add_child(hint)
		return
	for index in table.size():
		var row := _row("%s  ·  level %d" % [str(field["label"]), index + 1])
		var is_int := typeof(table) == TYPE_PACKED_INT32_ARRAY
		var spin := _spin_box(float(table[index]), is_int)
		var entry: int = index
		spin.value_changed.connect(func(value: float) -> void:
			if _building_rows:
				return
			if SandboxBalanceTuner.set_table_entry(resource, property, entry, value, path, get_tree()):
				_refresh_status()
				_mark_row_changed(row, resource, property)
		)
		row.add_child(spin)
		_add_reset(row, resource, property, path)


## An empty row with just its label. The caller adds the editor widget, then _add_reset().
## The label turns amber once the field differs from its .tres, so a long session never
## leaves you guessing what you touched.
func _row(label_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fields_box.add_child(row)

	var label := Label.new()
	label.name = "FieldLabel"
	label.text = label_text
	label.custom_minimum_size = Vector2(380, 0)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	return row


## Trailing per-field reset, added after the editor widget so the row reads label → value → reset.
func _add_reset(row: HBoxContainer, resource: Resource, property: String, path: String) -> void:
	var reset := Button.new()
	reset.text = "Reset"
	reset.custom_minimum_size = Vector2(72, 28)
	reset.focus_mode = Control.FOCUS_NONE
	reset.tooltip_text = "Back to the value in %s" % path
	reset.pressed.connect(func() -> void:
		SoundManager.play_ui()
		SandboxBalanceTuner.reset(resource, property, get_tree())
		_rebuild_fields()
	)
	row.add_child(reset)
	_mark_row_changed(row, resource, property)


func _mark_row_changed(row: HBoxContainer, resource: Resource, property: String) -> void:
	var label := row.get_node_or_null("FieldLabel") as Label
	if label == null:
		return
	var changed := SandboxBalanceTuner.is_changed(resource, property)
	label.add_theme_color_override("font_color", CHANGED_COLOR if changed else PLAIN_COLOR)


func _spin_box(value: float, is_int: bool) -> SpinBox:
	var spin := SpinBox.new()
	spin.custom_minimum_size = Vector2(180, 28)
	spin.allow_greater = true
	spin.allow_lesser = true
	spin.min_value = -1000000.0
	spin.max_value = 1000000.0
	## Range snaps `value` to `step`, so the step also decides how precise a balance number can
	## be here: 0.001 covers every rate and growth factor in balance/ without rounding them.
	spin.step = 1.0 if is_int else 0.001
	spin.value = value
	return spin


func _refresh_status() -> void:
	if _status == null:
		return
	var changes := SandboxBalanceTuner.changes()
	if changes.is_empty():
		_status.text = "No change — every value is the one in its .tres file."
	else:
		var names: PackedStringArray = []
		for change in changes:
			names.append("%s.%s" % [str(change["path"]).get_file().get_basename(), change["property"]])
		_status.text = "%d changed field(s): %s" % [changes.size(), ", ".join(names)]
	if _save_button != null:
		_save_button.disabled = changes.is_empty()


func _add_button(parent: Node, text: String, tooltip: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tooltip
	button.custom_minimum_size = Vector2(0, 32)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(func() -> void:
		SoundManager.play_ui()
		callback.call()
	)
	parent.add_child(button)
	return button


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.08, 0.1, 0.98)
	style.border_color = Color(0.95, 0.82, 0.35, 0.7)
	style.set_border_width_all(2)
	style.set_corner_radius_all(14)
	style.content_margin_left = 14
	style.content_margin_top = 12
	style.content_margin_right = 14
	style.content_margin_bottom = 12
	return style

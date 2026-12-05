class_name SandboxValueSection
extends GodModeFold
## One collapsible category of balance values in the god-mode panel (Inspect and All values,
## docs/sandbox.README.md §4): "› [icon] Combat  (2 changed)        5 values".
##
## The header always shows; the body (one row per value, or a grid of "L1 [240]" cells for a
## per-level table) is built only while the category is open. Open / closed is remembered per
## file and category for the whole session, so a category you closed on the Tower stays closed
## the next time you click a Tower.
##
## A value is a plain field: type a number, Enter or click away writes it. A value that differs
## from its .tres has an amber border and shows "was 100" next to it.
##
## Every write goes through SandboxBalanceTuner (same cached Resource gameplay reads, then
## apply_live), so an edit here is live on every placed copy at once.

signal edited(text: String)

## Categories open the first time they are shown; the rest start closed.
const DEFAULT_OPEN := ["health", "combat", "movement", "cost_per_level", "economy", "general"]
const FIELD_WIDTH := 84.0
const ICON_PX := 14

## "<path>::<category id>" -> bool, for the whole session.
static var _open_state: Dictionary = {}

var _path := ""
var _category: Dictionary = {}
var _columns := 4
var _force_open := false
## Suppresses writes while rows are built.
var _building := false


## `category` is one entry of SandboxBalanceLayout.categories_of(path). `columns` is the cell
## count per row of a per-level table (3 in the narrow Inspect tab, 4 in All values).
## `force_open` shows the body regardless of the remembered state (search results).
func setup(path: String, category: Dictionary, columns := 4, force_open := false) -> SandboxValueSection:
	_path = path
	_category = category
	_columns = columns
	_force_open = force_open
	var look := GodModeStyle.category_look(category)
	configure(str(category.get("title", "?")), str(look[0]), look[1] as Color, open())
	return self


static func is_open_in(path: String, id: String) -> bool:
	var key := "%s::%s" % [path, id]
	if _open_state.has(key):
		return bool(_open_state[key])
	return DEFAULT_OPEN.has(id)


static func set_open_in(path: String, id: String, open_now: bool) -> void:
	_open_state["%s::%s" % [path, id]] = open_now


func category_id() -> String:
	return str(_category.get("id", ""))


func _ready() -> void:
	super._ready()
	toggled.connect(_on_toggled)
	_rebuild()


## The header was clicked (GodModeFold already flipped is_open): remember it, build the rows.
func _on_toggled(open_now: bool) -> void:
	_force_open = false
	set_open_in(_path, category_id(), open_now)
	_rebuild()


func open() -> bool:
	return _force_open or is_open_in(_path, category_id())


func toggle() -> void:
	_force_open = false
	set_open_in(_path, category_id(), not is_open)
	set_open(not is_open)
	_rebuild()


## Re-reads every value (after an edit made elsewhere: the other tab, Start Crystals, a reset).
func refresh_values() -> void:
	_rebuild()


func _rebuild() -> void:
	_building = true
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	_refresh_header()
	if is_open:
		if bool(_category.get("table", false)):
			_build_table(_category["fields"][0] as Dictionary)
		else:
			var first := true
			for field in _category["fields"]:
				_build_row(field as Dictionary, first)
				first = false
	_building = false


func _refresh_header() -> void:
	var changed := changed_count()
	set_badge("%d changed" % changed if changed > 0 else "")
	var fields: Array = _category.get("fields", [])
	if bool(_category.get("table", false)) and not fields.is_empty():
		var field: Dictionary = fields[0]
		summary.text = SandboxBalanceLayout.table_summary(
			(field["resource"] as Resource).get(str(field["property"]))
		)
	else:
		summary.text = "%d value%s" % [fields.size(), "" if fields.size() == 1 else "s"]


## Fields (or table entries) of this category that differ from their .tres.
func changed_count() -> int:
	var count := 0
	for field in _category.get("fields", []):
		var resource: Resource = field["resource"]
		var property := str(field["property"])
		if not SandboxBalanceTuner.is_changed(resource, property):
			continue
		if bool(field["table"]):
			var now: Variant = resource.get(property)
			var was: Variant = SandboxBalanceTuner.original_of(resource, property)
			for index in now.size():
				if was == null or index >= was.size() or not is_equal_approx(float(now[index]), float(was[index])):
					count += 1
		else:
			count += 1
	return count


# --- Rows ----------------------------------------------------------------------------------

func _build_row(field: Dictionary, first: bool) -> void:
	var resource: Resource = field["resource"]
	var property := str(field["property"])
	## The thin line between rows (none above the first).
	var line := PanelContainer.new()
	line.add_theme_stylebox_override("panel", StyleBoxEmpty.new() if first else GodModeStyle.row_line_box())
	body.add_child(line)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	line.add_child(row)
	var icon_name := GodModeStyle.field_icon_name(property)
	row.add_child(GodModeStyle.icon_rect(GodModeStyle.icon(icon_name, GodModeStyle.FIELD_ICON, ICON_PX), ICON_PX))
	var label := Label.new()
	label.name = "FieldLabel"
	label.text = str(field["label"])
	label.tooltip_text = property
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 13)
	row.add_child(label)
	var was := Label.new()
	was.name = "Was"
	was.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	was.add_theme_font_size_override("font_size", 11)
	was.add_theme_color_override("font_color", GodModeStyle.HINT)
	row.add_child(was)

	if int(field["type"]) == TYPE_BOOL:
		var check := CheckBox.new()
		check.name = "Value"
		check.button_pressed = bool(resource.get(property))
		check.focus_mode = Control.FOCUS_NONE
		check.toggled.connect(func(on: bool) -> void:
			if not _building:
				_after_write(row, resource, property, SandboxBalanceTuner.set_value(resource, property, on, _path, get_tree()))
		)
		row.add_child(check)
	else:
		var is_int := int(field["type"]) == TYPE_INT
		var edit := _number_field(float(resource.get(property)), is_int)
		edit.name = "Value"
		edit.custom_minimum_size = Vector2(FIELD_WIDTH, 28)
		_on_commit(edit, func(value: float) -> void:
			var typed: Variant = int(round(value)) if is_int else value
			_after_write(row, resource, property, SandboxBalanceTuner.set_value(resource, property, typed, _path, get_tree()))
		, func() -> float: return float(resource.get(property)))
		row.add_child(edit)
	var unit := Label.new()
	unit.text = SandboxBalanceLayout.unit_of(property)
	unit.custom_minimum_size = Vector2(22, 0)
	unit.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	unit.add_theme_font_size_override("font_size", 11)
	unit.add_theme_color_override("font_color", GodModeStyle.HINT)
	row.add_child(unit)
	_mark_row(row, resource, property)


func _build_table(field: Dictionary) -> void:
	var resource: Resource = field["resource"]
	var property := str(field["property"])
	var table: Variant = resource.get(property)
	if table == null or table.size() == 0:
		_hint("No entries.")
		return
	var is_int := typeof(table) == TYPE_PACKED_INT32_ARRAY
	var grid := GridContainer.new()
	grid.columns = _columns
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	body.add_child(grid)
	for index in table.size():
		var cell := PanelContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(cell)
		var inner := HBoxContainer.new()
		inner.add_theme_constant_override("separation", 4)
		cell.add_child(inner)
		var level := Label.new()
		level.name = "Level"
		level.text = "L%d" % (index + 1)
		level.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		level.add_theme_font_size_override("font_size", 11)
		level.add_theme_color_override("font_color", GodModeStyle.HINT)
		inner.add_child(level)
		var edit := _number_field(float(table[index]), is_int)
		edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		edit.custom_minimum_size = Vector2(0, 24)
		edit.tooltip_text = "%s, level %d" % [str(field["label"]), index + 1]
		## The cell box draws the frame; the field inside is bare.
		for state in ["normal", "focus", "read_only"]:
			edit.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		var entry: int = index
		_on_commit(edit, func(value: float) -> void:
			if SandboxBalanceTuner.set_table_entry(resource, property, entry, value, _path, get_tree()):
				_mark_cell(cell, resource, property, entry)
				_refresh_header()
				edited.emit("%s L%d = %s" % [str(field["label"]), entry + 1, SandboxBalanceLayout.short_number(value)])
		, func() -> float: return float(resource.get(property)[entry]))
		inner.add_child(edit)
		_mark_cell(cell, resource, property, entry)


func _after_write(row: HBoxContainer, resource: Resource, property: String, written: bool) -> void:
	if not written:
		return
	_mark_row(row, resource, property)
	_refresh_header()
	edited.emit("%s = %s" % [SandboxBalanceLayout.label_of(property), str(resource.get(property))])


## Amber frame + "was 100" = differs from its .tres, so a long session never leaves you guessing.
func _mark_row(row: HBoxContainer, resource: Resource, property: String) -> void:
	var changed := SandboxBalanceTuner.is_changed(resource, property)
	var value := row.get_node_or_null("Value") as LineEdit
	if value != null:
		value.add_theme_stylebox_override("normal", GodModeStyle.input_box(changed))
		value.add_theme_color_override("font_color", GodModeStyle.AMBER if changed else GodModeStyle.TEXT)
	var was := row.get_node_or_null("Was") as Label
	if was != null:
		var original: Variant = SandboxBalanceTuner.original_of(resource, property)
		was.text = "was %s" % _format(original) if changed and original != null else ""


func _mark_cell(cell: PanelContainer, resource: Resource, property: String, index: int) -> void:
	var now: Variant = resource.get(property)
	var was: Variant = SandboxBalanceTuner.original_of(resource, property)
	var changed: bool = was != null and index < was.size() and not is_equal_approx(float(now[index]), float(was[index]))
	cell.add_theme_stylebox_override("panel", GodModeStyle.box(GodModeStyle.INPUT,
		GodModeStyle.AMBER if changed else GodModeStyle.BORDER, 6, 7.0, 1.0))
	cell.tooltip_text = "was %s" % _format(was[index]) if changed else ""
	var level := cell.find_child("Level", true, false) as Label
	if level != null:
		level.add_theme_color_override("font_color", GodModeStyle.AMBER if changed else GodModeStyle.HINT)


func _format(value: Variant) -> String:
	if value is float or value is int:
		return SandboxBalanceLayout.short_number(float(value))
	return str(value)


# --- Widgets -------------------------------------------------------------------------------

## A plain number field: no arrows, right-aligned, select-all on focus.
func _number_field(value: float, is_int: bool) -> LineEdit:
	var edit := LineEdit.new()
	edit.set_meta("is_int", is_int)
	_show(edit, value)
	edit.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	edit.select_all_on_focus = true
	edit.add_theme_constant_override("minimum_character_width", 3)
	edit.add_theme_font_size_override("font_size", 13)
	edit.add_theme_stylebox_override("normal", GodModeStyle.input_box())
	edit.add_theme_stylebox_override("focus", GodModeStyle.box(Color(0, 0, 0, 0), GodModeStyle.FOCUS, 6, 8.0, 4.0))
	return edit


## Enter or leaving the field writes it; text that is not a number snaps back to the value.
## Untouched text never writes, so focusing a rounded "0.333" does not round the value.
func _on_commit(edit: LineEdit, write: Callable, current: Callable) -> void:
	var commit := func() -> void:
		if _building or edit.text == str(edit.get_meta("shown", "")):
			return
		var text := edit.text.strip_edges().replace(",", ".")
		if text.is_valid_float():
			write.call(text.to_float())
		_show(edit, float(current.call()))
	edit.text_submitted.connect(func(_text: String) -> void:
		commit.call()
		edit.release_focus()
	)
	edit.focus_exited.connect(commit)


## Full precision (up to 4 decimals, no "k"): this is the text you edit.
func _show(edit: LineEdit, value: float) -> void:
	var text := ""
	if bool(edit.get_meta("is_int", false)) or is_equal_approx(value, roundf(value)):
		text = str(int(roundf(value)))
	else:
		text = ("%.4f" % value).rstrip("0").rstrip(".")
	edit.text = text
	edit.set_meta("shown", text)


func _hint(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", GodModeStyle.HINT)
	body.add_child(label)

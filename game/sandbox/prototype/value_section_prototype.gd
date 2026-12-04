class_name SandboxValueSectionPrototype
extends PanelContainer
## BACKUP (prototype): the god-mode panel as committed in 228f8bf, before the restyle.
## Not used unless project.godot's Sandbox autoload points at sandbox_panel_prototype.tscn.
## One collapsible category of balance values in the god-mode panel (Inspect and All values,
## docs/sandbox.README.md §4): "▾ [icon] Combat   2 changed   5 values".
##
## The header always shows; the body (one row per value, or a grid of "L1 [240]" cells for a
## per-level table) is built only while the category is open. Open / closed is remembered per
## file and category for the whole session, so a category you closed on the Tower stays closed
## the next time you click a Tower.
##
## Every write goes through SandboxBalanceTuner (same cached Resource gameplay reads, then
## apply_live), so an edit here is live on every placed copy at once.

signal edited(text: String)

const PLAIN_COLOR := Color(0.88, 0.91, 0.95)
const CHANGED_COLOR := Color(1.0, 0.72, 0.3)
const HINT_COLOR := Color(0.6, 0.66, 0.74)
const HEADER_COLOR := Color(0.95, 0.82, 0.35)
## Icon size in the rows (baked at twice that, for a crisp downscale).
const ICON_PX := 18
const CRYSTAL_ICON := "res://assets/sprites/buildings/crystal_assets_128/crystal_currency_128.png"
const LEVEL_ICON := "res://assets/sprites/ui/level_3.png"
const CLOCK_ICON := "res://assets/sprites/stats/cooldown_reduction.png"
const SIGHT_ICON := "res://assets/sprites/stats/loot_range.png"
## Field-name keyword -> icon. First match wins, so specific keys come before general ones
## ("crystals_per_damage" is economy, not damage; "hp_regen" is regen, not hp). A StatBlock
## Stat stands for its HUD icon (StatIcons), a String is a texture path.
const FIELD_ICON_KEYS := [
	["crystal", CRYSTAL_ICON],
	["cost", CRYSTAL_ICON],
	["bounty", CRYSTAL_ICON],
	["price", CRYSTAL_ICON],
	["mine_output", CRYSTAL_ICON],
	["crit", StatBlock.Stat.CRITICAL_CHANCE],
	["lifesteal", StatBlock.Stat.LIFESTEAL_CHANCE],
	["regen", StatBlock.Stat.HEALTH_REGENERATION],
	["heal", StatBlock.Stat.HEALTH_REGENERATION],
	["attack_speed", StatBlock.Stat.ATTACK_SPEED],
	["attack_interval", StatBlock.Stat.ATTACK_SPEED],
	["speed", StatBlock.Stat.MOVEMENT_SPEED],
	["vision", SIGHT_ICON],
	["acquisition", SIGHT_ICON],
	["range", StatBlock.Stat.ATTACK_RANGE],
	["radius", StatBlock.Stat.ATTACK_RANGE],
	["defense", StatBlock.Stat.DEFENSE],
	["armor", StatBlock.Stat.DEFENSE],
	["shield", StatBlock.Stat.DEFENSE],
	["damage", StatBlock.Stat.MELEE_DAMAGE],
	["health", StatBlock.Stat.MAX_HEALTH],
	["hp", StatBlock.Stat.MAX_HEALTH],
	["seconds", CLOCK_ICON],
	["build", CLOCK_ICON],
	["interval", CLOCK_ICON],
	["delay", CLOCK_ICON],
	["duration", CLOCK_ICON],
	["cooldown", CLOCK_ICON],
	["level", LEVEL_ICON],
	["luck", StatBlock.Stat.LUCK],
]
## Categories open the first time they are shown; the rest start closed.
const DEFAULT_OPEN := ["health", "combat", "movement", "cost_per_level", "economy", "general"]

static var _icon_cache: Dictionary = {}
## "<path>::<category id>" -> bool, for the whole session.
static var _open_state: Dictionary = {}

var _path := ""
var _category: Dictionary = {}
var _columns := 4
var _force_open := false
var _body: VBoxContainer
var _header: Button
var _badge: Label
var _summary: Label
## Suppresses writes while rows are built (SpinBox.value = x fires value_changed).
var _building := false


## `category` is one entry of SandboxBalanceLayout.categories_of(path). `columns` is the cell
## count per row of a per-level table (3 in the narrow Inspect tab, 4 in All values).
## `force_open` shows the body regardless of the remembered state (search results).
func setup(path: String, category: Dictionary, columns := 4, force_open := false) -> SandboxValueSectionPrototype:
	_path = path
	_category = category
	_columns = columns
	_force_open = force_open
	return self


static func is_open(path: String, id: String) -> bool:
	var key := "%s::%s" % [path, id]
	if _open_state.has(key):
		return bool(_open_state[key])
	return DEFAULT_OPEN.has(id)


static func set_open(path: String, id: String, open: bool) -> void:
	_open_state["%s::%s" % [path, id]] = open


func category_id() -> String:
	return str(_category.get("id", ""))


func _ready() -> void:
	add_theme_stylebox_override("panel", _card_style())
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	add_child(column)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	column.add_child(head)
	_header = Button.new()
	_header.name = "Header"
	_header.flat = true
	_header.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_header.focus_mode = Control.FOCUS_NONE
	_header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header.clip_text = true
	_header.icon = field_icon(str(_category.get("icon", "")))
	_header.expand_icon = true
	_header.add_theme_constant_override("icon_max_width", ICON_PX)
	_header.add_theme_font_size_override("font_size", 14)
	_header.add_theme_color_override("font_color", HEADER_COLOR)
	_header.add_theme_color_override("font_hover_color", Color(HEADER_COLOR, 0.8))
	_header.pressed.connect(func() -> void:
		SoundManager.play_ui()
		toggle()
	)
	head.add_child(_header)
	_badge = Label.new()
	_badge.add_theme_font_size_override("font_size", 12)
	_badge.add_theme_color_override("font_color", CHANGED_COLOR)
	head.add_child(_badge)
	_summary = Label.new()
	_summary.add_theme_font_size_override("font_size", 12)
	_summary.add_theme_color_override("font_color", HINT_COLOR)
	head.add_child(_summary)

	_body = VBoxContainer.new()
	_body.name = "Body"
	_body.add_theme_constant_override("separation", 2)
	column.add_child(_body)
	_rebuild()


func open() -> bool:
	return _force_open or is_open(_path, category_id())


func toggle() -> void:
	if _force_open:
		_force_open = false
		set_open(_path, category_id(), false)
	else:
		set_open(_path, category_id(), not open())
	_rebuild()


## Re-reads every value (after an edit made elsewhere: the other tab, Start Crystals, a reset).
func refresh_values() -> void:
	_rebuild()


func _rebuild() -> void:
	_building = true
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	var is_open_now := open()
	_header.text = "%s  %s" % ["▾" if is_open_now else "▸", str(_category.get("title", "?"))]
	_refresh_header()
	_body.visible = is_open_now
	if is_open_now:
		if bool(_category.get("table", false)):
			_build_table(_category["fields"][0] as Dictionary)
		else:
			for field in _category["fields"]:
				_build_row(field as Dictionary)
	_building = false


func _refresh_header() -> void:
	var changed := changed_count()
	_badge.text = "%d changed" % changed if changed > 0 else ""
	var fields: Array = _category.get("fields", [])
	if bool(_category.get("table", false)) and not fields.is_empty():
		var field: Dictionary = fields[0]
		_summary.text = SandboxBalanceLayout.table_summary(
			(field["resource"] as Resource).get(str(field["property"]))
		)
	else:
		_summary.text = "%d value%s" % [fields.size(), "" if fields.size() == 1 else "s"]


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

func _build_row(field: Dictionary) -> void:
	var resource: Resource = field["resource"]
	var property := str(field["property"])
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_body.add_child(row)
	row.add_child(_icon_rect(field_icon(property)))
	var label := Label.new()
	label.name = "FieldLabel"
	label.text = str(field["label"])
	label.tooltip_text = property
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", 13)
	row.add_child(label)
	var was := Label.new()
	was.name = "Was"
	was.add_theme_font_size_override("font_size", 11)
	was.add_theme_color_override("font_color", HINT_COLOR)
	row.add_child(was)

	if int(field["type"]) == TYPE_BOOL:
		var check := CheckBox.new()
		check.button_pressed = bool(resource.get(property))
		check.focus_mode = Control.FOCUS_NONE
		check.toggled.connect(func(on: bool) -> void:
			if not _building:
				_after_write(row, resource, property, SandboxBalanceTuner.set_value(resource, property, on, _path, get_tree()))
		)
		row.add_child(check)
	else:
		var is_int := int(field["type"]) == TYPE_INT
		var spin := _spin(float(resource.get(property)), is_int, 92.0)
		spin.value_changed.connect(func(value: float) -> void:
			if _building:
				return
			var typed: Variant = int(round(value)) if is_int else value
			_after_write(row, resource, property, SandboxBalanceTuner.set_value(resource, property, typed, _path, get_tree()))
		)
		row.add_child(spin)
	var unit := Label.new()
	unit.text = SandboxBalanceLayout.unit_of(property)
	unit.custom_minimum_size = Vector2(30, 0)
	unit.add_theme_font_size_override("font_size", 11)
	unit.add_theme_color_override("font_color", HINT_COLOR)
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
	grid.add_theme_constant_override("v_separation", 4)
	_body.add_child(grid)
	for index in table.size():
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 2)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(cell)
		var level := Label.new()
		level.name = "Level"
		level.text = "L%d" % (index + 1)
		level.custom_minimum_size = Vector2(26, 0)
		level.add_theme_font_size_override("font_size", 11)
		cell.add_child(level)
		var spin := _spin(float(table[index]), is_int, 0.0)
		spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spin.tooltip_text = "%s, level %d" % [str(field["label"]), index + 1]
		var entry: int = index
		spin.value_changed.connect(func(value: float) -> void:
			if _building:
				return
			if SandboxBalanceTuner.set_table_entry(resource, property, entry, value, _path, get_tree()):
				_mark_cell(cell, resource, property, entry)
				_refresh_header()
				edited.emit("%s L%d = %s" % [str(field["label"]), entry + 1, SandboxBalanceLayout.short_number(value)])
		)
		cell.add_child(spin)
		_mark_cell(cell, resource, property, entry)


func _after_write(row: HBoxContainer, resource: Resource, property: String, written: bool) -> void:
	if not written:
		return
	_mark_row(row, resource, property)
	_refresh_header()
	edited.emit("%s = %s" % [SandboxBalanceLayout.label_of(property), str(resource.get(property))])


## Amber label + "was 100" = differs from its .tres, so a long session never leaves you guessing.
func _mark_row(row: HBoxContainer, resource: Resource, property: String) -> void:
	var changed := SandboxBalanceTuner.is_changed(resource, property)
	var label := row.get_node_or_null("FieldLabel") as Label
	if label != null:
		label.add_theme_color_override("font_color", CHANGED_COLOR if changed else PLAIN_COLOR)
	var was := row.get_node_or_null("Was") as Label
	if was != null:
		var original: Variant = SandboxBalanceTuner.original_of(resource, property)
		was.text = "was %s" % _format(original) if changed and original != null else ""


func _mark_cell(cell: HBoxContainer, resource: Resource, property: String, index: int) -> void:
	var now: Variant = resource.get(property)
	var was: Variant = SandboxBalanceTuner.original_of(resource, property)
	var changed: bool = was != null and index < was.size() and not is_equal_approx(float(now[index]), float(was[index]))
	var level := cell.get_node_or_null("Level") as Label
	if level != null:
		level.add_theme_color_override("font_color", CHANGED_COLOR if changed else HINT_COLOR)
		level.tooltip_text = "was %s" % _format(was[index]) if changed else ""


func _format(value: Variant) -> String:
	if value is float or value is int:
		return SandboxBalanceLayout.short_number(float(value))
	return str(value)


# --- Widgets -------------------------------------------------------------------------------

func _spin(value: float, is_int: bool, width: float) -> SpinBox:
	var spin := SpinBox.new()
	spin.custom_minimum_size = Vector2(width, 0)
	spin.allow_greater = true
	spin.allow_lesser = true
	spin.min_value = -1000000.0
	spin.max_value = 1000000.0
	## The step decides how precise a value can be: 0.001 keeps every rate and growth factor.
	spin.step = 1.0 if is_int else 0.001
	spin.custom_arrow_step = 1.0 if is_int or absf(value) >= 10.0 else 0.05
	spin.value = value
	spin.select_all_on_focus = true
	spin.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	## A SpinBox is as wide as its LineEdit's minimum (4 characters by default); a narrower
	## minimum keeps a row of table cells from pushing the panel wider than its column.
	spin.get_line_edit().add_theme_constant_override("minimum_character_width", 3)
	return spin


func _icon_rect(texture: Texture2D) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = texture
	icon.custom_minimum_size = Vector2(ICON_PX, ICON_PX)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return icon


func _hint(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", HINT_COLOR)
	_body.add_child(label)


func _card_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.105, 0.12, 0.145, 1.0)
	style.border_color = Color(0.2, 0.23, 0.27, 1.0)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 8
	style.content_margin_top = 4
	style.content_margin_right = 8
	style.content_margin_bottom = 6
	return style


# --- Icons (static, shared by the god-mode views) -----------------------------------------

## Icon for a balance field, from its name (FIELD_ICON_KEYS). Null when nothing fits.
static func field_icon(field_name: String) -> Texture2D:
	var lower := field_name.to_lower()
	if lower.is_empty():
		return null
	for pair in FIELD_ICON_KEYS:
		if not lower.contains(str(pair[0])):
			continue
		if pair[1] is String:
			return small_icon(str(pair[1]))
		return StatIcons.icon(int(pair[1]))
	return null


## A texture baked down to 2 × ICON_PX once (the source art is 128–1024 px).
static func small_icon(path: String) -> Texture2D:
	if _icon_cache.has(path):
		return _icon_cache[path] as Texture2D
	var source := load(path) as Texture2D
	if source == null:
		return null
	var image := source.get_image()
	if image == null:
		return source
	var px := ICON_PX * 2
	if image.get_width() > px or image.get_height() > px:
		image.resize(px, px, Image.INTERPOLATE_LANCZOS)
	var baked := ImageTexture.create_from_image(image)
	_icon_cache[path] = baked
	return baked

extends Button
## Slim upgrade row for the left HUD docks (WP-41): Item Shop buy / sell entries and research.
## One 340×48 tile: icon · name + "Lv N" · headline + detail line · price on the right
## (green = affordable, red = not). The long description lives in the tooltip.
##
## Same setter API as StatUpgradeCard (set_entry / set_cost / clear_cost / set_level /
## set_custom_tooltip / set_accent / refresh), so both panels fill rows the way they filled
## cards. Presentation only: callers pass priced values and handle `pressed` themselves. Set
## `disabled` before the setters (or call refresh() afterwards) so the content dims with it.
##
## No class_name on purpose: callers preload this script (no global class cache dependency).

const ROW_SIZE := Vector2(340, 48)
const ICON_SIZE := 36.0
const COST_ICON_SIZE := 18.0
const DEFAULT_ACCENT := Color("#5d7590")
const AFFORD_COLOR := Color(0.35, 0.9, 0.45, 1.0)
const UNAFFORD_COLOR := Color(0.95, 0.35, 0.35, 1.0)
const NAME_COLOR := Color(0.9, 0.93, 0.97, 1.0)
const DETAIL_COLOR := Color(0.7, 0.75, 0.82, 1.0)
const DISABLED_CONTENT_ALPHA := 0.55

var _content: HBoxContainer
var _icon: TextureRect
var _name_label: Label
var _level_label: Label
var _headline_label: Label
var _detail_label: Label
var _cost_box: HBoxContainer
var _cost_icon: TextureRect
var _cost_label: Label

var _accent := DEFAULT_ACCENT
var _title := ""
var _custom_tooltip := ""


func _init() -> void:
	custom_minimum_size = ROW_SIZE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	clip_contents = true
	text = ""
	_build()
	_apply_style()


func set_entry(p_icon: Texture2D, title: String, headline: String, detail: String = "") -> void:
	_title = title
	_icon.texture = p_icon
	_name_label.text = title
	_headline_label.text = headline
	_headline_label.visible = not headline.is_empty()
	_detail_label.text = detail
	_apply_tooltip()
	_apply_style()


func set_icon_tint(tint: Color) -> void:
	_icon.modulate = tint


## Price on the right: green when affordable, red when not.
func set_cost(cost: float, affordable: bool) -> void:
	_cost_box.visible = true
	if _cost_icon.texture == null:
		_cost_icon.texture = BuildingIcons.crystal_icon()
	_cost_label.text = "%d" % int(roundf(cost))
	_cost_label.add_theme_color_override("font_color", AFFORD_COLOR if affordable else UNAFFORD_COLOR)
	_apply_style()


func clear_cost() -> void:
	_cost_box.visible = false
	_apply_style()


## "Lv N" ("Lv N / top" when `top` is given) next to the name; a negative level hides it.
func set_level(level: int, top := 0) -> void:
	_level_label.visible = level >= 0
	_level_label.text = "Lv %d / %d" % [level, top] if top > 0 else "Lv %d" % level
	_apply_style()


## Replaces the default tooltip (the name); empty restores it.
func set_custom_tooltip(message: String) -> void:
	_custom_tooltip = message
	_apply_tooltip()


func set_accent(color: Color, _glow: bool = false) -> void:
	_accent = color
	_apply_style()


## Re-applies the style; call after toggling `disabled`.
func refresh() -> void:
	_apply_style()


func _build() -> void:
	_content = HBoxContainer.new()
	_content.name = "Content"
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.set_anchors_preset(Control.PRESET_FULL_RECT)
	_content.offset_left = 6.0
	_content.offset_top = 4.0
	_content.offset_right = -8.0
	_content.offset_bottom = -4.0
	_content.add_theme_constant_override("separation", 8)
	add_child(_content)

	_icon = TextureRect.new()
	_icon.name = "Icon"
	_icon.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
	_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(_icon)

	var text_box := VBoxContainer.new()
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.alignment = BoxContainer.ALIGNMENT_CENTER
	text_box.add_theme_constant_override("separation", 0)
	text_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(text_box)

	var top_line := HBoxContainer.new()
	top_line.add_theme_constant_override("separation", 6)
	top_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_box.add_child(top_line)
	_name_label = _label("NameLabel", 14, NAME_COLOR, true)
	top_line.add_child(_name_label)
	_level_label = _label("LevelLabel", 12, DETAIL_COLOR)
	_level_label.visible = false
	top_line.add_child(_level_label)

	var bottom_line := HBoxContainer.new()
	bottom_line.add_theme_constant_override("separation", 5)
	bottom_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_box.add_child(bottom_line)
	_headline_label = _label("HeadlineLabel", 13, Color.WHITE)
	bottom_line.add_child(_headline_label)
	_detail_label = _label("DetailLabel", 12, DETAIL_COLOR, true)
	bottom_line.add_child(_detail_label)

	_cost_box = HBoxContainer.new()
	_cost_box.name = "Cost"
	_cost_box.visible = false
	_cost_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_cost_box.add_theme_constant_override("separation", 3)
	_cost_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(_cost_box)
	_cost_icon = TextureRect.new()
	_cost_icon.custom_minimum_size = Vector2(COST_ICON_SIZE, COST_ICON_SIZE)
	_cost_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_cost_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cost_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_cost_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cost_box.add_child(_cost_icon)
	_cost_label = _label("CostLabel", 14, AFFORD_COLOR)
	_cost_box.add_child(_cost_label)


## `stretch` labels fill the free width and trim with "…"; the others keep their text width
## (a clipped label without stretch would collapse to zero width).
func _label(node_name: String, font_size: int, color: Color, stretch := false) -> Label:
	var label := Label.new()
	label.name = node_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if stretch:
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _apply_tooltip() -> void:
	tooltip_text = _custom_tooltip if not _custom_tooltip.is_empty() else _title


func _apply_style() -> void:
	var normal := _row_box(_accent.darkened(0.7), _accent.darkened(0.15))
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = _accent.darkened(0.52)
	hover.border_color = _accent.lightened(0.25)
	var pressed_box := normal.duplicate() as StyleBoxFlat
	pressed_box.bg_color = _accent.darkened(0.42)
	var disabled_box := _row_box(_accent.darkened(0.82), _accent.darkened(0.5))
	add_theme_stylebox_override("normal", normal)
	add_theme_stylebox_override("hover", hover)
	add_theme_stylebox_override("pressed", pressed_box)
	add_theme_stylebox_override("hover_pressed", hover)
	add_theme_stylebox_override("disabled", disabled_box)
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_content.modulate = Color(1.0, 1.0, 1.0, DISABLED_CONTENT_ALPHA if disabled else 1.0)


func _row_box(background: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = background
	box.border_color = border
	box.set_border_width_all(2)
	box.set_corner_radius_all(6)
	return box

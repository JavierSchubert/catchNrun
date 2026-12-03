class_name StatUpgradeCard
extends Button
## Shared upgrade card (WP-22): Item Shop buy cards, Hunter skill ranks (WP-32) and, later,
## research (WP-27). A card shows either a stat (set_stat) or a generic entry (set_entry: icon,
## name, big line, small line) — same layout and look for both.
##
## Layout top -> bottom: large stat icon · stat name · big "+X" bonus · "(X – Y)" range ·
## footer (cost and/or level). Rarity (or any accent) is shown only through the border /
## background colour — the card never prints a rarity name.
##
## Presentation only: callers pass already-rolled / already-priced values and handle
## `pressed` (inherited from Button) themselves. Set `disabled` before the setters (or call
## refresh() afterwards) so the content dims with it.

const DEFAULT_ACCENT := Color("#5d7590")
const AFFORD_COLOR := Color(0.35, 0.9, 0.45, 1.0)
const UNAFFORD_COLOR := Color(0.95, 0.35, 0.35, 1.0)
const DISABLED_CONTENT_ALPHA := 0.55

## Editor / UI-kit preview only: shown when no caller has set a stat yet.
## Values are StatBlock.Stat ordinals (-1 = none).
@export var preview_stat := -1
@export var preview_value := 0.0
@export var preview_percent := false
@export var preview_range := Vector2.ZERO
@export var preview_accent := DEFAULT_ACCENT
## Smaller icon, fonts and padding for tight layouts (the Hunter level-up popup next to the
## selection panel). The Item Shop keeps the default size.
@export var compact := false:
	set(value):
		compact = value
		if is_node_ready():
			_apply_compact()

## [normal, compact] sizes.
const ICON_SIZE := [72.0, 40.0]
const NAME_FONT := [17, 13]
const BONUS_FONT := [34, 22]
const RANGE_FONT := [16, 12]
const CONTENT_INSET := [Vector4(12, 14, 12, 12), Vector4(8, 8, 8, 8)] ## left, top, right, bottom
const CONTENT_SEPARATION := [4, 1]

@onready var _content: Control = %Content
@onready var _icon: TextureRect = %Icon
@onready var _name_label: Label = %NameLabel
@onready var _bonus_label: Label = %BonusLabel
@onready var _range_label: Label = %RangeLabel
@onready var _footer: Control = %Footer
@onready var _cost_icon: TextureRect = %CostIcon
@onready var _cost_label: Label = %CostLabel
@onready var _level_label: Label = %LevelLabel

var _stat := -1
var _value := 0.0
var _is_percent := false
var _has_range := false
var _value_range := Vector2.ZERO
var _accent := DEFAULT_ACCENT
var _glow := false
var _has_cost := false
var _cost := 0.0
var _affordable := true
var _level := -1
var _placeholder := ""
var _custom_tooltip := ""
## Generic entry (set_entry); used instead of the stat lines while _entry_title is set.
var _entry_icon: Texture2D
var _entry_title := ""
var _entry_headline := ""
var _entry_detail := ""


func _ready() -> void:
	text = ""
	icon = null
	_apply_compact()
	if _stat < 0 and _placeholder.is_empty() and preview_stat >= 0:
		_stat = preview_stat
		_value = preview_value
		_is_percent = preview_percent
		_accent = preview_accent
		if preview_range != Vector2.ZERO:
			_has_range = true
			_value_range = preview_range
	_apply()


## Main input: which stat, how much, and whether `value` is a percent modifier.
func set_stat(stat: int, value: float, is_percent: bool) -> void:
	_stat = stat
	_value = value
	_is_percent = is_percent
	_placeholder = ""
	_apply()


## Generic card: `icon`, `title` (name line), `headline` (big line), `detail` (small line under
## it, may be ""). Replaces a stat set with set_stat() until clear_entry().
func set_entry(p_icon: Texture2D, title: String, headline: String, detail: String = "") -> void:
	_entry_icon = p_icon
	_entry_title = title
	_entry_headline = headline
	_entry_detail = detail
	_placeholder = ""
	_apply()


func clear_entry() -> void:
	_entry_title = ""
	_apply()


## Optional "(min – max)" line under the bonus; same units as `value`.
func set_value_range(value_range: Vector2) -> void:
	_has_range = true
	_value_range = value_range
	_apply()


func clear_value_range() -> void:
	_has_range = false
	_apply()


## Border / background tint. `glow` adds a soft outer shadow (top rarity).
func set_accent(color: Color, glow: bool = false) -> void:
	_accent = color
	_glow = glow
	_apply_style()


## Footer price: green when affordable, red when not.
func set_cost(cost: float, affordable: bool) -> void:
	_has_cost = true
	_cost = cost
	_affordable = affordable
	_apply()


func clear_cost() -> void:
	_has_cost = false
	_apply()


## Footer "Lv N"; pass a negative level to hide it.
func set_level(level: int) -> void:
	_level = level
	_apply()


## Stand-in text while data is not ready (e.g. "Rolling..."); hides every stat line.
func set_placeholder(message: String) -> void:
	_placeholder = message
	_apply()


## Replaces the default tooltip ("+X Stat"); empty restores the default.
func set_custom_tooltip(message: String) -> void:
	_custom_tooltip = message
	_apply()


## Re-applies every line and the style; call after toggling `disabled`.
func _apply_compact() -> void:
	var i := 1 if compact else 0
	_icon.custom_minimum_size = Vector2(ICON_SIZE[i], ICON_SIZE[i])
	_name_label.add_theme_font_size_override("font_size", NAME_FONT[i])
	_bonus_label.add_theme_font_size_override("font_size", BONUS_FONT[i])
	_range_label.add_theme_font_size_override("font_size", RANGE_FONT[i])
	var inset: Vector4 = CONTENT_INSET[i]
	_content.offset_left = inset.x
	_content.offset_top = inset.y
	_content.offset_right = -inset.z
	_content.offset_bottom = -inset.w
	_content.add_theme_constant_override("separation", CONTENT_SEPARATION[i])


func refresh() -> void:
	_apply()


func _apply() -> void:
	if not is_node_ready():
		return
	var showing_entry := _placeholder.is_empty() and not _entry_title.is_empty()
	var showing_stat := _placeholder.is_empty() and not showing_entry and _stat >= 0
	_icon.visible = showing_stat or showing_entry
	_range_label.visible = (showing_stat and _has_range) or (showing_entry and not _entry_detail.is_empty())
	if showing_entry:
		_icon.texture = _entry_icon
		_name_label.text = _entry_title
		_bonus_label.text = _entry_headline
		_range_label.text = _entry_detail
		tooltip_text = _custom_tooltip if not _custom_tooltip.is_empty() else _entry_title
	elif showing_stat:
		_icon.texture = StatIcons.icon_large(_stat)
		_name_label.text = StatIcons.display_name(_stat as StatBlock.Stat)
		_bonus_label.text = StatIcons.format_amount(_stat, _value, _is_percent)
		if _has_range:
			_range_label.text = StatIcons.format_range(_stat, _value_range, _is_percent)
		var default_tip := StatIcons.format_bonus(_stat, _value, _is_percent)
		tooltip_text = default_tip if _custom_tooltip.is_empty() else _custom_tooltip
	else:
		_icon.texture = null
		_name_label.text = _placeholder
		_bonus_label.text = ""
		_range_label.text = ""
		tooltip_text = ""
	_apply_footer(showing_stat or showing_entry)
	_apply_style()


func _apply_footer(showing_stat: bool) -> void:
	var show_cost := showing_stat and _has_cost
	var show_level := showing_stat and _level >= 0
	_footer.visible = show_cost or show_level
	_cost_icon.visible = show_cost
	_cost_label.visible = show_cost
	_level_label.visible = show_level
	if show_cost:
		if _cost_icon.texture == null:
			_cost_icon.texture = BuildingIcons.crystal_icon()
		_cost_label.text = "%d" % int(roundf(_cost))
		_cost_label.add_theme_color_override(
			"font_color", AFFORD_COLOR if _affordable else UNAFFORD_COLOR
		)
	if show_level:
		_level_label.text = "Lv %d" % _level


func _apply_style() -> void:
	if not is_node_ready():
		return
	var normal := _card_box(_accent.darkened(0.68), _accent)
	if _glow:
		normal.shadow_color = Color(_accent, 0.55)
		normal.shadow_size = 10
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = _accent.darkened(0.5)
	hover.border_color = _accent.lightened(0.25)
	var pressed_box := normal.duplicate() as StyleBoxFlat
	pressed_box.bg_color = _accent.darkened(0.42)
	var disabled_box := _card_box(_accent.darkened(0.8), _accent.darkened(0.45))
	add_theme_stylebox_override("normal", normal)
	add_theme_stylebox_override("hover", hover)
	add_theme_stylebox_override("pressed", pressed_box)
	add_theme_stylebox_override("hover_pressed", hover)
	add_theme_stylebox_override("disabled", disabled_box)
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_content.modulate = Color(1.0, 1.0, 1.0, DISABLED_CONTENT_ALPHA if disabled else 1.0)


func _card_box(background: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = background
	box.border_color = border
	box.set_border_width_all(3)
	box.set_corner_radius_all(10)
	box.content_margin_left = 10.0
	box.content_margin_top = 10.0
	box.content_margin_right = 10.0
	box.content_margin_bottom = 10.0
	return box


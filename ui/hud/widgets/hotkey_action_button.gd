class_name HotkeyActionButton
extends Button
## Shared action button for the build / manage panel (WP-21): caption `[Hotkey] Name`, an
## optional icon (on top for build slots, inline for footer actions), an optional detail line
## and an optional crystal cost row.
##
## States: normal / hover / disabled / armed. "Armed" is the toggle-pressed state of a
## `toggle_mode` button (an armed build placement); the plain pressed flash uses the same
## look. Styles come from `ui/styles/button_*_style.tres`.
##
## AI art (assets/sprites/buttons/ai/PROMPTS.md) drops in without code changes: assign the
## exported textures in the inspector, or just add the PNGs with the file names from the
## prompts file — `button_frame_<state>.png` for the shared frame and `<art_key>_icon.png`
## for the icon. Until then the caller's icon (BuildingIcons / StatIcons) and the .tres
## styles are used.

const AI_ART_DIR := "res://assets/sprites/buttons/ai/"
const NORMAL_STYLE: StyleBox = preload("res://ui/styles/button_normal_style.tres")
const HOVER_STYLE: StyleBox = preload("res://ui/styles/button_hover_style.tres")
const ARMED_STYLE: StyleBox = preload("res://ui/styles/button_accent_style.tres")
const ARMED_HOVER_STYLE: StyleBox = preload("res://ui/styles/button_accent_hover_style.tres")
## Nine-patch margin of the AI frame textures (256×96 frame, see PROMPTS.md).
const FRAME_TEXTURE_MARGIN := 24.0

const CAPTION_COLOR := Color(0.95, 0.95, 0.95, 1.0)
const CAPTION_ARMED_COLOR := Color(0.12, 0.09, 0.04, 1.0)
const DETAIL_COLOR := Color(0.72, 0.78, 0.84, 1.0)
const DETAIL_ARMED_COLOR := Color(0.2, 0.15, 0.06, 1.0)
const COST_COLOR := Color(0.95, 0.95, 0.95, 1.0)
const COST_UNAFFORDABLE_COLOR := Color(0.95, 0.45, 0.4, 1.0)
const DISABLED_ALPHA := 0.45

## Key shown in the badge, e.g. "W". Empty = no badge.
@export var hotkey := "":
	set(value):
		if hotkey == value:
			return
		hotkey = value
		_refresh_content()
## Action name after the badge, e.g. "Wall".
@export var action_name := "":
	set(value):
		if action_name == value:
			return
		action_name = value
		_refresh_content()
## Optional second line (e.g. "+38 HP"). Empty hides it.
@export var detail_text := "":
	set(value):
		if detail_text == value:
			return
		detail_text = value
		_refresh_content()
## Caller-provided fallback icon (BuildingIcons / StatIcons). `art_icon` wins when set.
@export var icon_texture: Texture2D:
	set(value):
		if icon_texture == value:
			return
		icon_texture = value
		_refresh_content()
## true = big icon above the caption (build slots); false = small icon left of the caption.
@export var icon_on_top := false:
	set(value):
		if icon_on_top == value:
			return
		icon_on_top = value
		_refresh_content()
@export var icon_px := 28:
	set(value):
		if icon_px == value:
			return
		icon_px = value
		_refresh_content()
@export var min_height := 48.0:
	set(value):
		min_height = value
		_refresh_min_size()
@export var caption_font_size := 18
@export var detail_font_size := 14
## Looks up `<art_key>_icon.png` in AI_ART_DIR when `art_icon` is not assigned.
@export var art_key := ""

@export_group("AI art (optional)")
@export var art_icon: Texture2D
@export var frame_normal: Texture2D
@export var frame_hover: Texture2D
@export var frame_armed: Texture2D
@export var frame_disabled: Texture2D

var _cost_visible := false
var _cost_value := 0
var _cost_affordable := true
var _last_draw_mode := -1

var _layout: Control
var _top_icon: TextureRect
var _inline_icon: TextureRect
var _caption: Label
var _detail: Label
var _cost_row: Control
var _cost_icon: TextureRect
var _cost_label: Label
var _mineral_icon: TextureRect
var _mineral_label: Label
var _minerals := 0
var _minerals_affordable := true


func _ready() -> void:
	text = ""
	icon = null
	focus_mode = Control.FOCUS_NONE
	_ensure_nodes()
	_apply_styles()
	if _cost_icon != null:
		_cost_icon.texture = BuildingIcons.crystal_icon()
	if _caption != null:
		_caption.add_theme_font_size_override("font_size", caption_font_size)
	if _detail != null:
		_detail.add_theme_font_size_override("font_size", detail_font_size)
	if _cost_label != null:
		_cost_label.add_theme_font_size_override("font_size", detail_font_size + 2)
	_refresh_content()
	_apply_state_colors(true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAW:
		_apply_state_colors(false)


## One-call setup used by BuildingPanel.
func configure(p_hotkey: String, p_name: String, p_icon: Texture2D = null, p_detail := "") -> void:
	hotkey = p_hotkey
	action_name = p_name
	icon_texture = p_icon
	detail_text = p_detail


## "[W] Wall" — the caption format every panel action uses.
static func format_caption(p_hotkey: String, p_name: String) -> String:
	if p_hotkey.is_empty():
		return p_name
	return "[%s] %s" % [p_hotkey, p_name]


func caption() -> String:
	return format_caption(hotkey, action_name)


func set_cost(amount: int, affordable := true) -> void:
	if _cost_visible and _cost_value == amount and _cost_affordable == affordable:
		return
	_cost_visible = true
	_cost_value = amount
	_cost_affordable = affordable
	_refresh_content()


## Second currency beside the Crystals; 0 hides it. Only shown while a cost is set.
func set_minerals(amount: int, affordable := true) -> void:
	if _minerals == amount and _minerals_affordable == affordable:
		return
	_minerals = amount
	_minerals_affordable = affordable
	_refresh_content()


func clear_cost() -> void:
	if not _cost_visible:
		return
	_cost_visible = false
	_refresh_content()


func is_armed() -> bool:
	return toggle_mode and button_pressed


func _refresh_content() -> void:
	if not is_node_ready():
		return
	_ensure_nodes()
	if _caption == null:
		return
	_caption.text = caption()
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if icon_on_top \
			else HORIZONTAL_ALIGNMENT_LEFT
	var tex := _resolved_icon()
	_top_icon.texture = tex if icon_on_top else null
	_top_icon.visible = icon_on_top and tex != null
	_top_icon.custom_minimum_size = Vector2(icon_px, icon_px)
	_inline_icon.texture = tex if not icon_on_top else null
	_inline_icon.visible = not icon_on_top and tex != null
	_inline_icon.custom_minimum_size = Vector2(icon_px, icon_px)
	_detail.text = detail_text
	_detail.visible = not detail_text.is_empty()
	_detail.horizontal_alignment = _caption.horizontal_alignment
	_cost_row.visible = _cost_visible
	_cost_label.text = str(_cost_value)
	_cost_label.add_theme_color_override(
		"font_color", COST_COLOR if _cost_affordable else COST_UNAFFORDABLE_COLOR
	)
	_mineral_icon.visible = _minerals > 0
	_mineral_label.visible = _minerals > 0
	_mineral_label.text = str(_minerals)
	_mineral_label.add_theme_color_override(
		"font_color", COST_COLOR if _minerals_affordable else COST_UNAFFORDABLE_COLOR
	)
	(_cost_row as BoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER if icon_on_top \
			else BoxContainer.ALIGNMENT_BEGIN
	_refresh_min_size()


## Button's own minimum size ignores children, so mirror the content height into
## custom_minimum_size. Width stays 0: every label trims with an ellipsis, which is what
## keeps the 2-column grids inside the panel (no horizontal overflow).
func _refresh_min_size() -> void:
	if not is_node_ready() or _layout == null:
		return
	var content_height := _layout.get_combined_minimum_size().y
	custom_minimum_size = Vector2(custom_minimum_size.x, maxf(min_height, content_height))


func _resolved_icon() -> Texture2D:
	if art_icon != null:
		return art_icon
	if not art_key.is_empty():
		var art := _load_ai_texture("%s_icon.png" % art_key)
		if art != null:
			return art
	return icon_texture


func _apply_styles() -> void:
	add_theme_stylebox_override("normal", _frame_style(frame_normal, "button_frame_normal.png", NORMAL_STYLE))
	add_theme_stylebox_override("hover", _frame_style(frame_hover, "button_frame_hover.png", HOVER_STYLE))
	add_theme_stylebox_override("pressed", _frame_style(frame_armed, "button_frame_armed.png", ARMED_STYLE))
	add_theme_stylebox_override(
		"hover_pressed", _frame_style(frame_armed, "button_frame_armed.png", ARMED_HOVER_STYLE)
	)
	add_theme_stylebox_override(
		"disabled", _frame_style(frame_disabled, "button_frame_disabled.png", NORMAL_STYLE)
	)
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())


func _frame_style(texture: Texture2D, file_name: String, fallback: StyleBox) -> StyleBox:
	var tex := texture if texture != null else _load_ai_texture(file_name)
	if tex == null:
		return fallback
	var box := StyleBoxTexture.new()
	box.texture = tex
	box.texture_margin_left = FRAME_TEXTURE_MARGIN
	box.texture_margin_top = FRAME_TEXTURE_MARGIN
	box.texture_margin_right = FRAME_TEXTURE_MARGIN
	box.texture_margin_bottom = FRAME_TEXTURE_MARGIN
	box.content_margin_left = 14.0
	box.content_margin_top = 10.0
	box.content_margin_right = 14.0
	box.content_margin_bottom = 10.0
	return box


static func _load_ai_texture(file_name: String) -> Texture2D:
	var path := AI_ART_DIR + file_name
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


## Children are plain Labels, so the Button's font colors never reach them — tint them per
## draw mode instead. Runs from NOTIFICATION_DRAW, which Button triggers on every state
## change (hover, press, toggle, disabled).
func _apply_state_colors(force: bool) -> void:
	if _layout == null or _caption == null:
		return
	var mode := get_draw_mode()
	if not force and mode == _last_draw_mode:
		return
	_last_draw_mode = mode
	var armed := mode == DRAW_PRESSED or mode == DRAW_HOVER_PRESSED
	_layout.modulate = Color(1, 1, 1, DISABLED_ALPHA) if mode == DRAW_DISABLED else Color.WHITE
	_caption.add_theme_color_override("font_color", CAPTION_ARMED_COLOR if armed else CAPTION_COLOR)
	_detail.add_theme_color_override("font_color", DETAIL_ARMED_COLOR if armed else DETAIL_COLOR)


func _ensure_nodes() -> void:
	if _layout == null:
		_layout = get_node_or_null("Layout") as Control
	if _top_icon == null:
		_top_icon = get_node_or_null("%TopIcon") as TextureRect
	if _inline_icon == null:
		_inline_icon = get_node_or_null("%InlineIcon") as TextureRect
	if _caption == null:
		_caption = get_node_or_null("%Caption") as Label
	if _detail == null:
		_detail = get_node_or_null("%Detail") as Label
	if _cost_row == null:
		_cost_row = get_node_or_null("%CostRow") as Control
	if _cost_icon == null:
		_cost_icon = get_node_or_null("%CostIcon") as TextureRect
	if _cost_label == null:
		_cost_label = get_node_or_null("%CostLabel") as Label
	if _mineral_label == null and _cost_row != null:
		_mineral_icon = _cost_icon.duplicate() as TextureRect
		_mineral_icon.name = "MineralIcon"
		_mineral_icon.texture = BuildingIcons.mineral_icon()
		_cost_row.add_child(_mineral_icon)
		_mineral_label = _cost_label.duplicate() as Label
		_mineral_label.name = "MineralLabel"
		_cost_row.add_child(_mineral_label)

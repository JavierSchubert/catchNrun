class_name GodModeFold
extends PanelContainer
## A collapsible card of the god-mode panel (GodModeStyle look):
##   [›] [icon] Title   (2 changed)            5 values
## The whole header row is one flat Button; the body below it shows while the card is open.
## Used by the Game tab categories (sandbox_panel._fold) and every balance category
## (SandboxValueSection).

signal toggled(open: bool)

var title := ""
var icon_name := ""
var accent := GodModeStyle.MUTED
var is_open := true

var header: Button
var body: VBoxContainer
var badge: Label
var summary: Label
var _chevron: TextureRect
var _column: VBoxContainer


func configure(fold_title: String, fold_icon: String, fold_accent: Color, open := true) -> GodModeFold:
	title = fold_title
	icon_name = fold_icon
	accent = fold_accent
	is_open = open
	_build()
	return self


func _ready() -> void:
	_build()


## Built on configure() (so a caller can fill `body` right away) or, without it, on _ready.
func _build() -> void:
	if header != null:
		return
	add_theme_stylebox_override("panel", GodModeStyle.card_box())
	_column = VBoxContainer.new()
	_column.add_theme_constant_override("separation", 0)
	add_child(_column)

	header = Button.new()
	header.name = "Header"
	header.flat = true
	header.focus_mode = Control.FOCUS_NONE
	header.custom_minimum_size = Vector2(0, 34)
	header.tooltip_text = title
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		header.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	header.pressed.connect(func() -> void:
		SoundManager.play_ui()
		set_open(not is_open)
		toggled.emit(is_open)
	)
	_column.add_child(header)

	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	header.add_child(row)
	_chevron = GodModeStyle.icon_rect(null, 14)
	row.add_child(_chevron)
	if not icon_name.is_empty():
		row.add_child(GodModeStyle.icon_rect(GodModeStyle.icon(icon_name, accent, 16), 16))
	var title_label := Label.new()
	title_label.text = title
	title_label.add_theme_font_override("font", GodModeStyle.bold_font())
	title_label.add_theme_font_size_override("font_size", 13)
	title_label.add_theme_color_override("font_color", GodModeStyle.TEXT)
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	## No clip_text: a clipped Label has no minimum width and would vanish in this row.
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(title_label)
	badge = GodModeStyle.chip("", GodModeStyle.AMBER, GodModeStyle.AMBER_BG)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.visible = false
	row.add_child(badge)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)
	summary = Label.new()
	summary.add_theme_font_size_override("font_size", 12)
	summary.add_theme_color_override("font_color", GodModeStyle.HINT)
	summary.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	summary.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(summary)

	body = VBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override("separation", 6)
	_column.add_child(body)
	_apply_open()


func set_open(open: bool) -> void:
	is_open = open
	if body != null:
		_apply_open()


func set_badge(text: String) -> void:
	badge.text = text
	badge.visible = not text.is_empty()


func _apply_open() -> void:
	body.visible = is_open
	_chevron.texture = GodModeStyle.icon(
		"chevron_down" if is_open else "chevron_right", GodModeStyle.HINT, 14
	)
	## A little air under the body; none when only the header shows.
	var style := GodModeStyle.card_box()
	style.content_margin_bottom = 10.0 if is_open else 2.0
	add_theme_stylebox_override("panel", style)

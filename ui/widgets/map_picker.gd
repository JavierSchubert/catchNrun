class_name MapPicker
extends HBoxContainer
## One card per match map (MapCatalog): picture, name, how many players it is made for. Used in
## the lobby and in the sandbox scenario picker. It only reports the click; the caller decides
## what it means and sets `selected`.

signal map_chosen(id: StringName)

const ACCENT := Color(0.95, 0.82, 0.35)
const EDGE := Color(0.3, 0.35, 0.4)

var selected: StringName = MapCatalog.current:
	set(value):
		selected = value
		_refresh()
## False: only shows which map is played (everyone but the lobby host).
var editable := true:
	set(value):
		editable = value
		_refresh()

var _cards := {}


func _init() -> void:
	add_theme_constant_override("separation", 10)
	for id in MapCatalog.ids():
		_add_card(id)
	_refresh()


func _add_card(id: StringName) -> void:
	var map := MapCatalog.entry(id)
	var card := Button.new()
	card.name = String(id).to_pascal_case()
	card.focus_mode = Control.FOCUS_NONE
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(150, 142)
	card.tooltip_text = map.summary
	card.pressed.connect(func() -> void:
		SoundManager.play_ui()
		map_chosen.emit(id)
	)
	add_child(card)
	_cards[id] = card
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 7)
	box.add_theme_constant_override("separation", 1)
	card.add_child(box)
	var picture := TextureRect.new()
	picture.texture = MapCatalog.picture(id)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(picture)
	_add_line(box, map.title, 15, Color(0.95, 0.95, 0.92))
	_add_line(box, map.players, 12, Color(0.72, 0.78, 0.84))


func _add_line(parent: Node, text: String, font_size: int, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)


func _refresh() -> void:
	for id: StringName in _cards:
		var card: Button = _cards[id]
		var chosen := id == selected
		card.disabled = not editable
		card.modulate = Color.WHITE if chosen or editable else Color(1.0, 1.0, 1.0, 0.45)
		for state in ["normal", "pressed", "disabled"]:
			card.add_theme_stylebox_override(state, _style(ACCENT if chosen else EDGE, 3 if chosen else 1))
		card.add_theme_stylebox_override("hover", _style(ACCENT if chosen else EDGE.lightened(0.4), 3 if chosen else 2))


func _style(edge: Color, width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.11, 0.13, 0.16)
	style.border_color = edge
	style.set_border_width_all(width)
	style.set_corner_radius_all(10)
	return style

class_name PracticePicker
extends Control
## Set-up of a practice match against computer players (GameManager.start_practice): map, side,
## number of Runners, difficulty. It only reports the choice; the map is set right
## before.

signal start_wanted(role: int, runners: int, easy: bool)

const ACCENT := SandboxScenarioPicker.ACCENT
const LAYER := SandboxScenarioPicker.LAYER
const RUNNER_CHOICES: Array[int] = [1, 2, 3, 4, 5, 7]

## Kept while the game runs, so the next practice match starts from the last choice.
static var role := RoleConfig.Role.RUNNER
static var runners := 3
static var easy := true

var _maps := MapPicker.new()
var _note := Label.new()


static func open_over(host: Node) -> PracticePicker:
	var layer := CanvasLayer.new()
	layer.name = "PracticePickerLayer"
	layer.layer = LAYER
	host.add_child(layer)
	var picker := PracticePicker.new()
	picker.name = "PracticePicker"
	picker.tree_exiting.connect(layer.queue_free, CONNECT_ONE_SHOT)
	layer.add_child(picker)
	return picker


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(Color(0.07, 0.08, 0.1, 0.98), Color(ACCENT, 0.7), 2, 18.0))
	centre.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)

	_add_text(column, "Practice against bots", 24, ACCENT)
	_maps.map_chosen.connect(func(id: StringName) -> void: _maps.selected = id)
	column.add_child(_maps)
	_add_choice(column, "You play", ["Runner", "Hunter"], [RoleConfig.Role.RUNNER, RoleConfig.Role.HUNTER], role,
		func(value: int) -> void: role = value as RoleConfig.Role)
	_add_choice(column, "Runners in total", RUNNER_CHOICES.map(func(n: int) -> String: return str(n)), RUNNER_CHOICES, runners,
		func(value: int) -> void: runners = value)
	_add_choice(column, "Difficulty", ["Easy", "Normal"], [1, 0], int(easy),
		func(value: int) -> void: easy = value == 1)
	_note.custom_minimum_size = Vector2(520.0, 0.0)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.add_theme_font_size_override("font_size", 14)
	_note.add_theme_color_override("font_color", Color(0.72, 0.78, 0.84))
	column.add_child(_note)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", 10)
	column.add_child(footer)
	var cancel := _button("Cancel")
	cancel.pressed.connect(_cancel)
	footer.add_child(cancel)
	var start := _button("Start")
	start.name = "Start"
	_mark(start, true)
	start.pressed.connect(func() -> void:
		SoundManager.play_ui()
		MapCatalog.current = _maps.selected
		start_wanted.emit(role, runners, easy)
		queue_free()
	)
	footer.add_child(start)
	_refresh_note()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_cancel()


func _cancel() -> void:
	SoundManager.play_ui()
	queue_free()


## A row of buttons of which one is chosen.
func _add_choice(parent: Node, title: String, texts: Array, values: Array, current: int, chosen: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var label := _add_text(row, title, 16, Color(0.9, 0.92, 0.95))
	label.custom_minimum_size = Vector2(150.0, 0.0)
	var buttons: Array[Button] = []
	for i in values.size():
		var button := _button(texts[i])
		button.name = "%s%s" % [title.to_pascal_case(), texts[i]]
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_mark(button, values[i] == current)
		buttons.append(button)
		row.add_child(button)
		button.pressed.connect(func() -> void:
			SoundManager.play_ui()
			chosen.call(values[i])
			for other in buttons:
				_mark(other, other == button)
			_refresh_note()
		)


func _refresh_note() -> void:
	var goal := "Build a base on a plateau, close its ramp and bring the Hunter down." if role == RoleConfig.Role.RUNNER \
		else "Break into the bases and catch every Runner."
	var help := ""
	if easy:
		help = " You have twice the time to prepare." if role == RoleConfig.Role.RUNNER else " The bots have half the time to prepare."
	_note.text = "%s%s Practice wins do not count for skins." % [goal, help]


func _add_text(parent: Node, text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(60.0, 38.0)
	button.focus_mode = Control.FOCUS_NONE
	_mark(button, false)
	return button


func _mark(button: Button, on: bool) -> void:
	var edge := ACCENT if on else Color(0.3, 0.35, 0.4)
	var fill := Color(0.3, 0.26, 0.12) if on else Color(0.11, 0.13, 0.16)
	button.add_theme_stylebox_override("normal", _style(fill, edge, 2 if on else 1, 8.0))
	button.add_theme_stylebox_override("pressed", _style(fill, edge, 2 if on else 1, 8.0))
	button.add_theme_stylebox_override("hover", _style(fill.lightened(0.06), edge.lightened(0.3), 2, 8.0))


func _style(fill: Color, edge: Color, width: int, margin: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(width)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(margin)
	return style

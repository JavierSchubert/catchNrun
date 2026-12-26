class_name SandboxScenarioPicker
extends Control
## Modal card picker for the sandbox scenarios (SandboxScenarios, docs/sandbox.README.md).
##
## Used twice with the same code: the lobby's Sandbox button opens it before entering the
## match scene, and the in-match sandbox chrome opens it to switch scenario without going back
## to the lobby. It only reports which card was pressed — the caller decides whether that means
## prepare_sandbox() or restart_sandbox(). The map picked above the cards is set right before.

signal scenario_chosen(scenario_id: String)
signal cancelled

const CARD_SIZE := Vector2(300.0, 210.0)
const ACCENT := Color(0.95, 0.82, 0.35)

## Scenario the caller is already on; its card is highlighted and labelled "Current".
var _current_id := ""
var _maps := MapPicker.new()


## While a picker is open it is in this group; the god-mode panel minimizes to its header row
## then, so the cards never sit under (or on top of) the panel.
const GROUP := "sandbox_scenario_picker"
## Above the god-mode panel's layer (100): the picker always covers the whole screen.
const LAYER := 120


## Opens a picker on a full-screen layer of its own under `host` and returns it. The layer
## matters: `host` may be a small Control (the sandbox controls inside the god-mode panel), and
## a full-rect child of it would only fill that panel. The picker frees itself (and its layer)
## once a card is pressed or it is cancelled.
static func open_over(host: Node, current_id := "") -> SandboxScenarioPicker:
	var layer := CanvasLayer.new()
	layer.name = "SandboxScenarioPickerLayer"
	layer.layer = LAYER
	host.add_child(layer)
	var picker := SandboxScenarioPicker.new()
	picker._current_id = current_id
	picker.tree_exiting.connect(layer.queue_free, CONNECT_ONE_SHOT)
	layer.add_child(picker)
	return picker


func _ready() -> void:
	name = "SandboxScenarioPicker"
	add_to_group(GROUP)
	## ...and_offsets: under a CanvasLayer the offsets must be reset too, or the picker keeps
	## a zero size and sits top-left without its dim.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	## A CenterContainer sizes and centres the panel around the cards, so the picker needs no
	## offset arithmetic and still fits when a scenario is added to SandboxScenarios.DEFS.
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _panel_style())
	centre.add_child(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)

	var title := Label.new()
	title.text = "Choose a map and a sandbox scenario"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", ACCENT)
	column.add_child(title)

	_maps.map_chosen.connect(func(id: StringName) -> void: _maps.selected = id)
	column.add_child(_maps)

	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 12)
	column.add_child(cards)
	for scenario_id in SandboxScenarios.ids():
		_add_card(cards, scenario_id)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(footer)
	var cancel := Button.new()
	cancel.text = "Cancel"
	cancel.custom_minimum_size = Vector2(120, 34)
	cancel.focus_mode = Control.FOCUS_NONE
	cancel.pressed.connect(_cancel)
	footer.add_child(cancel)


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	var key := event as InputEventKey
	if key.pressed and not key.echo and key.physical_keycode == KEY_ESCAPE:
		_cancel()
		get_viewport().set_input_as_handled()


func _add_card(parent: Node, scenario_id: String) -> void:
	var card := PanelContainer.new()
	card.custom_minimum_size = CARD_SIZE
	card.add_theme_stylebox_override("panel", _card_style(scenario_id == _current_id))
	parent.add_child(card)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	card.add_child(box)

	var title := Label.new()
	title.text = SandboxScenarios.title_of(scenario_id)
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", ACCENT)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(title)

	var summary := Label.new()
	summary.text = SandboxScenarios.summary_of(scenario_id)
	summary.add_theme_font_size_override("font_size", 13)
	summary.add_theme_color_override("font_color", Color(0.80, 0.87, 0.93))
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(summary)

	var start := Button.new()
	start.text = "Current" if scenario_id == _current_id else "Start"
	start.custom_minimum_size = Vector2(0, 34)
	start.focus_mode = Control.FOCUS_NONE
	start.pressed.connect(func() -> void:
		SoundManager.play_ui()
		## Only now: a cancelled picker leaves the running sandbox on its map.
		MapCatalog.current = _maps.selected
		scenario_chosen.emit(scenario_id)
		queue_free()
	)
	box.add_child(start)


func _cancel() -> void:
	SoundManager.play_ui()
	cancelled.emit()
	queue_free()


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.08, 0.1, 0.98)
	style.border_color = Color(0.95, 0.82, 0.35, 0.7)
	style.set_border_width_all(2)
	style.set_corner_radius_all(14)
	style.content_margin_left = 16
	style.content_margin_top = 14
	style.content_margin_right = 16
	style.content_margin_bottom = 14
	return style


func _card_style(current: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.11, 0.13, 0.16, 1.0)
	style.border_color = ACCENT if current else Color(0.3, 0.35, 0.4, 1.0)
	style.set_border_width_all(2 if current else 1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 12
	style.content_margin_top = 10
	style.content_margin_right = 12
	style.content_margin_bottom = 10
	return style

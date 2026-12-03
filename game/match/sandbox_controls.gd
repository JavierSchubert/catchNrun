class_name SandboxControls
extends PanelContainer
## Start-menu sandbox panel (GameManager.sandbox_mode). Lets the one local
## player hop between the Runner and the Hunter, restart the scene, or leave. Clicking a
## character in the world does the same as its button (SelectionManager follows the click).
## Pure presentation: character ownership lives in GameManager, nothing here is gameplay.
## Placed into the "Controls" slot of game/sandbox/sandbox_layout.tscn: the layout owned by the
## debug panel (one shared left column) when it is shown, otherwise a private copy of the layout
## under the HUD. Either way it is freed together with the match HUD.

const SandboxLayout := preload("res://game/sandbox/sandbox_layout.gd")

const BORDER_COLOR := Color(0.95, 0.82, 0.35, 0.55)
const PANEL_WIDTH := SandboxLayout.COLUMN_WIDTH

var _runner_button: Button
var _hunter_button: Button
var _hint: Label
var _scenario_label: Label


func _ready() -> void:
	name = "SandboxControls"
	custom_minimum_size = Vector2(PANEL_WIDTH, 0.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", _panel_style())

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	add_child(box)

	var title := Label.new()
	title.text = "Sandbox"
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color(0.95, 0.82, 0.35))
	box.add_child(title)

	_scenario_label = Label.new()
	_scenario_label.add_theme_font_size_override("font_size", 12)
	_scenario_label.add_theme_color_override("font_color", Color(0.95, 0.82, 0.35, 0.8))
	_scenario_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_scenario_label)

	var characters := HBoxContainer.new()
	characters.add_theme_constant_override("separation", 6)
	box.add_child(characters)
	_runner_button = _add_button(characters, "Runner", true)
	_hunter_button = _add_button(characters, "Hunter", true)
	_runner_button.pressed.connect(_play.bind(GameManager.SANDBOX_RUNNER_ID))
	_hunter_button.pressed.connect(_play.bind(GameManager.SANDBOX_HUNTER_ID))

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	box.add_child(actions)
	var scenario := _add_button(actions, "Scenario", false)
	scenario.tooltip_text = "Switch to another sandbox scenario (restarts the sandbox)."
	scenario.pressed.connect(_open_scenario_picker)
	var restart := _add_button(actions, "Restart", false)
	restart.tooltip_text = "Fresh sandbox: both characters respawn, buildings are removed."
	restart.pressed.connect(func() -> void:
		SoundManager.play_ui()
		GameManager.restart_sandbox()
	)
	var leave := _add_button(actions, "Exit", false)
	leave.tooltip_text = "Back to the start menu."
	leave.pressed.connect(func() -> void:
		SoundManager.play_ui()
		GameManager.exit_sandbox()
	)

	_hint = Label.new()
	_hint.add_theme_font_size_override("font_size", 12)
	_hint.add_theme_color_override("font_color", Color(0.75, 0.85, 0.95))
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_hint)
	_dock.call_deferred()


## Moves this panel into the Controls slot of the sandbox layout (see header comment).
func _dock() -> void:
	var host := get_parent()
	if host == null:
		return
	var layout := get_tree().get_first_node_in_group(SandboxLayout.GROUP) as Control
	if layout == null or not layout.is_visible_in_tree():
		layout = SandboxLayout.instantiate()
		host.add_child(layout)
	else:
		## The shared layout outlives the match scene: leave together with the HUD.
		host.tree_exiting.connect(queue_free, CONNECT_ONE_SHOT)
	SandboxLayout.place(self, layout, SandboxLayout.Slot.CONTROLS)


## Opens the scenario cards; picking one restarts the sandbox into it.
func _open_scenario_picker() -> void:
	SoundManager.play_ui()
	var picker := SandboxScenarioPicker.open_over(self, GameManager.sandbox_scenario)
	picker.scenario_chosen.connect(func(scenario_id: String) -> void:
		GameManager.restart_sandbox(scenario_id)
	)


func _process(_delta: float) -> void:
	var active := GameManager.local_peer_id()
	_runner_button.set_pressed_no_signal(active == GameManager.SANDBOX_RUNNER_ID)
	_hunter_button.set_pressed_no_signal(active == GameManager.SANDBOX_HUNTER_ID)
	_runner_button.disabled = not _is_character_alive(GameManager.SANDBOX_RUNNER_ID)
	_hunter_button.disabled = not _is_character_alive(GameManager.SANDBOX_HUNTER_ID)
	_scenario_label.text = SandboxScenarios.title_of(GameManager.sandbox_scenario)
	if active == GameManager.SANDBOX_HUNTER_ID:
		_hint.text = "Hunter: RMB an enemy or structure to attack, A + LMB attack-move."
	else:
		_hint.text = "Runner: build with the panel bottom right, RMB a damaged structure to repair."


func _play(peer_id: int) -> void:
	SoundManager.play_ui()
	var unit := _unit_for(peer_id)
	if unit == null or not unit.is_alive():
		return
	var manager := SelectionQueries.manager(get_tree())
	if manager != null:
		## Selecting the unit makes it the active character (SelectionManager).
		manager.select_entity(unit)
	else:
		GameManager.set_sandbox_active(peer_id)
	var camera := get_viewport().get_camera_2d()
	if camera != null and camera.has_method("center_on"):
		camera.call("center_on", unit.global_position)


func _is_character_alive(peer_id: int) -> bool:
	var unit := _unit_for(peer_id)
	return unit != null and unit.is_alive()


func _unit_for(peer_id: int) -> Unit:
	for node in get_tree().get_nodes_in_group("units"):
		if node is Unit and (node as Unit).peer_id == peer_id:
			return node as Unit
	return null


func _add_button(parent: Node, text: String, toggle: bool) -> Button:
	var button := Button.new()
	button.text = text
	button.toggle_mode = toggle
	button.custom_minimum_size = Vector2(0, 32)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_NONE
	parent.add_child(button)
	return button


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.08, 0.1, 0.92)
	style.border_color = BORDER_COLOR
	style.set_border_width_all(1)
	style.set_corner_radius_all(12)
	style.content_margin_left = 10
	style.content_margin_top = 8
	style.content_margin_right = 10
	style.content_margin_bottom = 8
	return style

class_name SandboxControls
extends PanelContainer
## Start-menu sandbox panel (GameManager.sandbox_mode). Lets the one local
## player hop between the Runner and the Hunter, restart the scene, or leave. Clicking a
## character in the world does the same as its button (SelectionManager follows the click).
## Pure presentation: character ownership lives in GameManager, nothing here is gameplay.
## Docked into the Sandbox tab of the god-mode panel (game/sandbox/sandbox_panel.gd) when that
## panel exists, so the sandbox has one panel, not two. Without it (a release build started
## without --sandbox) it sits in the GodMode slot of a private copy of
## game/sandbox/sandbox_layout.tscn under the HUD. Either way it is freed with the match HUD.

const SandboxLayout := preload("res://game/sandbox/sandbox_layout.gd")

const BORDER_COLOR := Color(0.95, 0.82, 0.35, 0.55)
const PANEL_WIDTH := SandboxLayout.COLUMN_WIDTH
const ECONOMY_PATH := "res://balance/rules/economy.tres"
const RUNNER_START_KEY := "runner_starting_crystals"
const HUNTER_START_KEY := "hunter_starting_crystals"

var _runner_button: Button
var _hunter_button: Button
var _hint: Label
var _scenario_label: Label
var _title: Label
var _crystals_row: VBoxContainer
var _crystals_buttons: HBoxContainer
var _runner_crystals_spin: SpinBox
var _hunter_crystals_spin: SpinBox


func _ready() -> void:
	name = "SandboxControls"
	custom_minimum_size = Vector2(PANEL_WIDTH, 0.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", _panel_style())

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	add_child(box)

	_title = Label.new()
	_title.text = "Sandbox"
	_title.add_theme_font_size_override("font_size", 16)
	_title.add_theme_color_override("font_color", Color(0.95, 0.82, 0.35))
	box.add_child(_title)

	_scenario_label = Label.new()
	_scenario_label.add_theme_font_size_override("font_size", 12)
	_scenario_label.add_theme_color_override("font_color", Color(0.95, 0.82, 0.35, 0.8))
	_scenario_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_scenario_label)

	var characters := HBoxContainer.new()
	characters.add_theme_constant_override("separation", 6)
	box.add_child(characters)
	_runner_button = _add_button(characters, "Runner", true, "body")
	_hunter_button = _add_button(characters, "Hunter", true, "sword")
	_runner_button.pressed.connect(_play.bind(GameManager.SANDBOX_RUNNER_ID))
	_hunter_button.pressed.connect(_play.bind(GameManager.SANDBOX_HUNTER_ID))

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	box.add_child(actions)
	var scenario := _add_button(actions, "Scenario", false, "grid")
	scenario.tooltip_text = "Switch to another sandbox scenario (restarts the sandbox)."
	scenario.pressed.connect(_open_scenario_picker)
	var restart := _add_button(actions, "Restart", false, "restart")
	restart.tooltip_text = "Fresh sandbox: both characters respawn, buildings are removed."
	restart.pressed.connect(func() -> void:
		SoundManager.play_ui()
		GameManager.restart_sandbox()
	)
	var skins := _add_button(characters, "Skins", false, "users")
	skins.name = "SkinsButton"
	skins.tooltip_text = "Choose the looks of the Runner and the Hunter."
	skins.pressed.connect(func() -> void:
		SoundManager.play_ui()
		var hunter := GameManager.local_peer_id() == GameManager.SANDBOX_HUNTER_ID
		SkinScreen.open_over(get_tree().current_scene, RoleConfig.Role.HUNTER if hunter else RoleConfig.Role.RUNNER)
	)
	var leave := _add_button(actions, "Exit", false, "exit")
	leave.tooltip_text = "Back to the start menu."
	leave.pressed.connect(func() -> void:
		SoundManager.play_ui()
		GameManager.exit_sandbox()
	)

	_build_start_crystals(box)

	_hint = Label.new()
	_hint.add_theme_font_size_override("font_size", 12)
	_hint.add_theme_color_override("font_color", Color(0.75, 0.85, 0.95))
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_hint)
	_dock.call_deferred()


## Moves this panel into the god-mode Sandbox tab, or a slot of its own (see header comment).
func _dock() -> void:
	var host := get_parent()
	if host == null:
		return
	var page := get_tree().get_first_node_in_group(SandboxLayout.SANDBOX_PAGE_GROUP) as Control
	if page != null:
		## Inside the tab the god-mode panel supplies frame and title: drop our own.
		add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		_title.visible = false
		## The panel header's chip names the scenario; the hint reads as quiet help text.
		_scenario_label.visible = false
		_hint.add_theme_color_override("font_color", GodModeStyle.HINT)
		custom_minimum_size = Vector2.ZERO
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		## The god-mode panel outlives the match scene: leave together with the HUD.
		host.tree_exiting.connect(queue_free, CONNECT_ONE_SHOT)
		reparent(page, false)
		return
	var layout := SandboxLayout.instantiate()
	host.add_child(layout)
	SandboxLayout.place(self, layout, SandboxLayout.Slot.GOD_MODE)


## Start-Crystals dials for scenarios that use the match economy (Free play, Early game): one for
## the Runner, one for the Hunter. They edit EconomyConfig.runner_starting_crystals /
## hunter_starting_crystals through SandboxBalanceTuner — the same in-memory values the F2 editor
## shows — so they are balance values, not a sandbox copy: they appear as changes in F2,
## "Default" / Reset all restore the .tres, Save to .tres persists them. The values are read when
## the sandbox is prepared, hence "Apply & Restart".
func _build_start_crystals(parent: Node) -> void:
	_crystals_row = VBoxContainer.new()
	_crystals_row.add_theme_constant_override("separation", 4)
	parent.add_child(_crystals_row)
	_runner_crystals_spin = _add_crystals_dial(_crystals_row, "Runner start", RUNNER_START_KEY)
	_hunter_crystals_spin = _add_crystals_dial(_crystals_row, "Hunter start", HUNTER_START_KEY)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 6)
	parent.add_child(buttons)
	_crystals_buttons = buttons
	var apply := GodModeStyle.primary(_add_button(buttons, "Apply & Restart", false))
	apply.tooltip_text = "Set the Runner's and the Hunter's starting Crystals and restart the sandbox."
	apply.pressed.connect(func() -> void:
		SoundManager.play_ui()
		apply_start_crystals(_runner_crystals_spin.value, _hunter_crystals_spin.value)
	)
	var default_button := _add_button(buttons, "Default", false)
	default_button.tooltip_text = "Back to the values in balance/rules/economy.tres and restart."
	default_button.pressed.connect(func() -> void:
		SoundManager.play_ui()
		reset_start_crystals()
	)


func _add_crystals_dial(parent: Node, text: String, key: String) -> SpinBox:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	row.add_child(GodModeStyle.icon_rect(GodModeStyle.icon("crystal", GodModeStyle.VIOLET, 14), 14))
	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(96, 0)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 13)
	row.add_child(label)
	var spin := SpinBox.new()
	spin.name = key
	spin.min_value = 0.0
	spin.max_value = 10000000.0
	spin.step = 10.0
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spin.value = float(_economy().get(key)) if _economy() != null else 0.0
	row.add_child(spin)
	return spin


## Writes both starting-Crystals balance values and restarts the sandbox so they take effect.
func apply_start_crystals(runner_value: float, hunter_value: float) -> void:
	var economy := _economy()
	if economy != null:
		SandboxBalanceTuner.set_value(economy, RUNNER_START_KEY, runner_value, ECONOMY_PATH, get_tree())
		SandboxBalanceTuner.set_value(economy, HUNTER_START_KEY, hunter_value, ECONOMY_PATH, get_tree())
	GameManager.restart_sandbox()


## Restores both starting-Crystals values from disk and restarts the sandbox.
func reset_start_crystals() -> void:
	var economy := _economy()
	if economy != null:
		SandboxBalanceTuner.reset(economy, RUNNER_START_KEY, get_tree())
		SandboxBalanceTuner.reset(economy, HUNTER_START_KEY, get_tree())
		_runner_crystals_spin.set_value_no_signal(economy.runner_starting_crystals)
		_hunter_crystals_spin.set_value_no_signal(economy.hunter_starting_crystals)
	GameManager.restart_sandbox()

func _economy() -> EconomyConfig:
	return GameManager.economy_config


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
	## Only scenarios that use the match economy read the starting Crystals; the others fix them.
	var adjustable := SandboxScenarios.uses_match_crystals(GameManager.sandbox_scenario)
	_crystals_row.visible = adjustable
	_crystals_buttons.visible = adjustable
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


func _add_button(parent: Node, text: String, toggle: bool, icon_name := "") -> Button:
	var button := Button.new()
	button.text = text
	if not icon_name.is_empty():
		button.icon = GodModeStyle.icon(icon_name, GodModeStyle.FIELD_ICON, 15)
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

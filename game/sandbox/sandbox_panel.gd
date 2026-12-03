extends Node
## God-mode panel for local multiplayer, the start-menu sandbox and the dedicated-server
## browser host. Hidden for bots, headless runs, release builds without --sandbox, and
## non-host browser clients.
##
## ONE panel with tabs, so no two debug panels can overlap or offer the same button twice. It
## sits in the single "GodMode" slot of game/sandbox/sandbox_layout.tscn (flush left, see
## sandbox_layout.gd). Its size is fixed — COLLAPSED_HEIGHT minimized, EXPANDED_HEIGHT open —
## so switching tabs never moves anything; a page that is too long scrolls inside the panel.
## `G` minimizes / expands it, `F2` opens the balance editor.
##
## Tabs (only the ones that apply are shown, see available_tabs()):
##   Sandbox  start-menu sandbox: play Runner / Hunter, scenario, restart, exit, start Crystals
##            (the SandboxControls of the match HUD dock into this page)
##   Test     active sandbox character: Hunter level / skills, switches, stat bumps, balance F2
##   Dummies  training-dummy dials and DPS readout (only while dummies are on the map)
##   Session  multiplayer test tools outside the sandbox: host, bots, continue, skip, reset,
##            open a screen directly
##   Log      match state, peers, game log
## The status line under the tabs is shared: every button reports there.

const SandboxLayout := preload("res://game/sandbox/sandbox_layout.gd")
const RUNNER_ICON := preload("res://assets/sprites/units/Player_1.png")
const HUNTER_ICON := preload("res://assets/sprites/units/Enemy_1.png")

## Height of the minimized panel: just its header row plus the panel margins.
const COLLAPSED_HEIGHT := 48.0
## Height of the open panel. Fixed, so a tab switch never resizes it; pages scroll inside.
## Must keep the panel above the match timer (tools/test/test_sandbox_left_half.py).
const EXPANDED_HEIGHT := 760.0
const ACCENT := Color(0.95, 0.82, 0.35)

enum Tab { SANDBOX, TEST, DUMMIES, SESSION, LOG }
const TAB_TITLES := {
	Tab.SANDBOX: "Sandbox",
	Tab.TEST: "Test",
	Tab.DUMMIES: "Dummies",
	Tab.SESSION: "Session",
	Tab.LOG: "Log",
}

var _status: Label
var _state: Label
var _peers: Label
var _log_view: RichTextLabel
var _log_scroll: ScrollContainer
var _bin_edit: LineEdit
var _headless: CheckBox
var _root: Control
var _layout: Control
var _panel: PanelContainer
## Everything below the header; hidden while minimized.
var _body: Control
var _toggle_button: Button
var _collapsed := true
var _tab_buttons: Dictionary = {} ## Tab -> Button
var _pages: Dictionary = {} ## Tab -> ScrollContainer
var _current_tab: int = Tab.SESSION
var _last_sandbox_mode := false
var _runner_button: Button
var _hunter_button: Button
var _continue_button: Button
var _skip_button: Button
var _reset_button: Button
var _is_web_client := false
var _runner_count := 0
var _hunter_count := 0
var _log_listener: Callable
## Flat StatModifiers applied via the Test tab (cleared with Reset stats).
var _sandbox_stat_mods: Array[StatModifier] = []
var _stats_readout: Label
var _no_cooldowns_check: CheckBox
var _instant_build_check: CheckBox
## Live balance editor overlay (F2). Built once, hidden until opened.
var _balance_editor: SandboxBalanceEditor
var _dummy_readout: Label
var _dummy_hp_spin: SpinBox
var _dummy_invincible_check: CheckBox


func _ready() -> void:
	if not LaunchOptions.sandbox_enabled:
		set_process(false)
		return

	_is_web_client = OS.has_feature("web")
	_status = Label.new()
	_state = Label.new()
	_peers = Label.new()
	_bin_edit = LineEdit.new()
	_headless = CheckBox.new()
	_stats_readout = Label.new()

	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	_root = root

	## Hand-editable slot position (game/sandbox/sandbox_layout.tscn). The group lets the HUD
	## dock (hud_dock.gd) keep clear of it.
	_layout = SandboxLayout.instantiate()
	_layout.add_to_group(SandboxLayout.GROUP)
	root.add_child(_layout)

	_build_panel()
	## On top of the panel, so the overlay covers the values it can change.
	_balance_editor = SandboxBalanceEditor.new()
	root.add_child(_balance_editor)
	_log_listener = _on_game_log_line
	GameLog.add_listener(_log_listener)
	GameManager.test_bot_request_completed.connect(_on_test_bot_request_completed)
	_seed_log_view()
	_refresh()


func _exit_tree() -> void:
	if _log_listener.is_valid():
		GameLog.remove_listener(_log_listener)


func _process(_delta: float) -> void:
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	## _ready() bails out without building anything when the sandbox is off (bots, headless,
	## release builds), so no sandbox hotkey may swallow input in those runs.
	if _root == null or not LaunchOptions.sandbox_enabled:
		return
	if not event is InputEventKey:
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	if not _root.visible:
		return
	## F2 is free of gameplay bindings (Q/W/E/R, 1–4, A, C, F, G, H, T, Space) on purpose.
	if key.physical_keycode == KEY_F2:
		_toggle_balance_editor()
		get_viewport().set_input_as_handled()
		return
	if _panel == null or key.physical_keycode != KEY_G:
		return
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	_toggle_collapsed()
	get_viewport().set_input_as_handled()


## The tabs that make sense right now, in display order. Pure, so tests can check it.
## In the sandbox the multiplayer Session tools do nothing (and their Runner / Hunter / Reset
## buttons would read like the sandbox's own), so Session is a non-sandbox tab and the
## sandbox ones only exist in the sandbox.
static func available_tabs(sandbox_mode: bool, has_dummies: bool) -> Array[int]:
	var tabs: Array[int] = []
	if sandbox_mode:
		tabs.append(Tab.SANDBOX)
		tabs.append(Tab.TEST)
		if has_dummies:
			tabs.append(Tab.DUMMIES)
	else:
		tabs.append(Tab.SESSION)
	tabs.append(Tab.LOG)
	return tabs


# --- Panel shell -------------------------------------------------------------------------

func _build_panel() -> void:
	_panel = PanelContainer.new()
	_panel.name = "GodModePanel"
	_panel.custom_minimum_size = Vector2(SandboxLayout.COLUMN_WIDTH, COLLAPSED_HEIGHT)
	_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.07, 0.08, 0.1, 0.94)))
	SandboxLayout.place(_panel, _layout, SandboxLayout.Slot.GOD_MODE)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	_panel.add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	column.add_child(header)
	var title := Label.new()
	title.text = "God mode"
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", ACCENT)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_toggle_button = Button.new()
	_toggle_button.custom_minimum_size = Vector2(84, 28)
	## No focus, so Space / Enter never re-trigger it after a click.
	_toggle_button.focus_mode = Control.FOCUS_NONE
	_toggle_button.pressed.connect(func() -> void:
		SoundManager.play_ui()
		_toggle_collapsed()
	)
	header.add_child(_toggle_button)

	var body := VBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override("separation", 6)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(body)
	_body = body

	## Tab buttons wrap inside the narrow column; one ButtonGroup = exactly one is pressed.
	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation", 4)
	tabs.add_theme_constant_override("v_separation", 4)
	body.add_child(tabs)
	var group := ButtonGroup.new()
	for tab in TAB_TITLES:
		var button := Button.new()
		button.text = str(TAB_TITLES[tab])
		button.toggle_mode = true
		button.button_group = group
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(0, 28)
		button.pressed.connect(func() -> void:
			SoundManager.play_ui()
			_select_tab(tab)
		)
		tabs.add_child(button)
		_tab_buttons[tab] = button

	body.add_child(HSeparator.new())
	_build_sandbox_page(_new_page(body, Tab.SANDBOX))
	_build_test_page(_new_page(body, Tab.TEST))
	_build_dummy_page(_new_page(body, Tab.DUMMIES))
	_build_session_page(_new_page(body, Tab.SESSION))
	_build_log_page(_new_page(body, Tab.LOG))

	body.add_child(HSeparator.new())
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_font_size_override("font_size", 12)
	_status.add_theme_color_override("font_color", Color(0.75, 0.85, 0.95))
	body.add_child(_status)

	_select_tab(Tab.SESSION)
	_set_collapsed(true)


## A scrolling page for `tab`; returns the VBox its controls go into.
func _new_page(body: Control, tab: int) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = "%sPage" % str(TAB_TITLES[tab])
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	body.add_child(scroll)
	_pages[tab] = scroll
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	return box


func _select_tab(tab: int) -> void:
	_current_tab = tab
	for key in _pages:
		(_pages[key] as Control).visible = key == tab
	var button := _tab_buttons.get(tab) as Button
	if button != null:
		button.set_pressed_no_signal(true)


func _set_collapsed(collapsed: bool) -> void:
	_collapsed = collapsed
	_body.visible = not collapsed
	_panel.custom_minimum_size = Vector2(
		SandboxLayout.COLUMN_WIDTH, COLLAPSED_HEIGHT if collapsed else EXPANDED_HEIGHT
	)
	_panel.reset_size()
	_toggle_button.text = "Expand" if collapsed else "Minimize"
	_toggle_button.tooltip_text = "%s the god-mode panel (G)" % ("Expand" if collapsed else "Minimize")


## `G`: minimize / expand the god-mode panel.
func _toggle_collapsed() -> void:
	_set_collapsed(not _collapsed)


func _toggle_balance_editor() -> void:
	if _balance_editor == null or _status == null:
		return
	_balance_editor.toggle()
	_status.text = "Balance editor %s (F2)." % ("open" if _balance_editor.visible else "closed")


# --- Pages -------------------------------------------------------------------------------

## The match HUD's SandboxControls (Runner / Hunter, Scenario, Restart, Exit, Start Crystals)
## dock into this page through the group, so they are part of the panel instead of a second one.
func _build_sandbox_page(page: VBoxContainer) -> void:
	page.add_to_group(SandboxLayout.SANDBOX_PAGE_GROUP)


## Test tab (WP-32): Hunter level and skills, the two test switches (no skill cooldowns,
## instant build), the balance editor and flat stat bumps for the active sandbox character.
func _build_test_page(page: VBoxContainer) -> void:
	_stats_readout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stats_readout.add_theme_font_size_override("font_size", 12)
	_stats_readout.add_theme_color_override("font_color", Color(0.78, 0.86, 0.92))
	_stats_readout.text = "Select a unit in the match"
	page.add_child(_stats_readout)

	## Hunter level: − / + one level, or straight to Lv 1 / max. 0 XP into the new level.
	_section_label(page, "Hunter")
	var level_row := _row(page)
	_add_text_button(level_row, "−", _sandbox_change_level.bind(-1))
	_add_text_button(level_row, "+", _sandbox_change_level.bind(1))
	_add_text_button(level_row, "Lv 1", _sandbox_set_level.bind(1))
	_add_text_button(level_row, "Max", _sandbox_set_level.bind(XpProgress.max_level()))
	var skills_row := _row(page)
	_add_text_button(skills_row, "Choose skills", _sandbox_open_loadout)
	_add_text_button(skills_row, "Reset skills", _sandbox_reset_skills)

	_section_label(page, "Switches")
	_no_cooldowns_check = _add_check(page, "No skill cooldowns", _on_no_cooldowns_toggled)
	_no_cooldowns_check.tooltip_text = "Hunter skills are ready again right after a cast."
	_instant_build_check = _add_check(page, "Instant build", _on_instant_build_toggled)
	_instant_build_check.tooltip_text = "Construction and upgrades finish at once."

	## Live balance (F2): every number under balance/ while the game runs. Reset lives in the
	## editor itself (Reset / Reset all), so it is not repeated here.
	_section_label(page, "Balance")
	var edit_values := _add_text_button(_row(page), "Edit values (F2)", _toggle_balance_editor)
	edit_values.tooltip_text = \
		"Change tower damage, upgrade costs, Hunter stats … and see it immediately."

	_section_label(page, "Stats")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	page.add_child(grid)
	for button in [
		_add_text_button(grid, "Crit +25%", _sandbox_add_crit_chance),
		_add_text_button(grid, "Crit dmg +50%", _sandbox_add_crit_damage),
		_add_text_button(grid, "Lifesteal +25%", _sandbox_add_lifesteal_chance),
		_add_text_button(grid, "LS amount +10", _sandbox_add_lifesteal_amount),
		_add_text_button(grid, "Damage +15", _sandbox_add_damage),
		_add_text_button(grid, "Regen +5/s", _sandbox_add_regen),
		_add_text_button(grid, "Reset stats", _sandbox_clear_stat_mods),
	]:
		(button as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL


## Training-dummy dials of the "Hunter training ground" scenario (SandboxScenarios). The tab
## only shows while dummies are on the map.
func _build_dummy_page(page: VBoxContainer) -> void:
	_dummy_readout = Label.new()
	_dummy_readout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dummy_readout.add_theme_font_size_override("font_size", 12)
	_dummy_readout.add_theme_color_override("font_color", Color(0.78, 0.86, 0.92))
	page.add_child(_dummy_readout)

	var hp_row := _row(page)
	var hp_label := Label.new()
	hp_label.text = "HP"
	hp_label.add_theme_font_size_override("font_size", 12)
	hp_row.add_child(hp_label)
	_dummy_hp_spin = SpinBox.new()
	_dummy_hp_spin.min_value = 1.0
	_dummy_hp_spin.max_value = 10000000.0
	_dummy_hp_spin.step = 50.0
	_dummy_hp_spin.value = TrainingDummy.max_health_setting
	_dummy_hp_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dummy_hp_spin.value_changed.connect(_on_dummy_hp_changed)
	hp_row.add_child(_dummy_hp_spin)

	_dummy_invincible_check = _add_check(page, "Invincible", _on_dummy_invincible_toggled)
	_dummy_invincible_check.tooltip_text = \
		"The dummy never goes down, so a sustained-DPS run is never cut short."

	var reset_row := _row(page)
	_add_text_button(reset_row, "Reset dummies", _reset_dummies)
	_add_text_button(reset_row, "Clear DPS", _clear_dummy_stats)


## Multiplayer test tools (outside the sandbox): host, bots, match flow, open a screen directly.
func _build_session_page(page: VBoxContainer) -> void:
	_section_label(page, "Session")
	var actions := HFlowContainer.new()
	actions.add_theme_constant_override("h_separation", 6)
	actions.add_theme_constant_override("v_separation", 6)
	page.add_child(actions)
	if not _is_web_client:
		_add_text_button(actions, "Host", _host)
	_continue_button = _add_text_button(actions, "Continue", _continue_to_selection)
	_skip_button = _add_text_button(actions, "Skip", _skip_preparation)
	_skip_button.tooltip_text = "Skip Runner preparation and spawn the Hunter."
	_reset_button = _add_text_button(actions, "Reset match", _reset_match)

	_section_label(page, "Bots")
	var bots := HFlowContainer.new()
	bots.add_theme_constant_override("h_separation", 6)
	bots.add_theme_constant_override("v_separation", 6)
	page.add_child(bots)
	_runner_button = _add_icon_button(bots, "+ Runner", RUNNER_ICON, _add_runner)
	_runner_button.tooltip_text = "Start a Runner bot that joins the lobby."
	_hunter_button = _add_icon_button(bots, "+ Hunter", HUNTER_ICON, _add_hunter)
	_hunter_button.tooltip_text = "Start a Hunter bot that joins the lobby."
	var quick := _add_text_button(bots, "1H+2R", _quick_start)
	quick.tooltip_text = "Host and start 1 Hunter and 2 Runner bots."
	if not _is_web_client:
		_headless.text = "Headless"
		_headless.button_pressed = true
		_headless.tooltip_text = "Launch bots without a window"
		page.add_child(_headless)
		_bin_edit.placeholder_text = "Godot executable"
		_bin_edit.text = OS.get_executable_path()
		_bin_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page.add_child(_bin_edit)

		_section_label(page, "Open a screen directly")
		var screens := _row(page)
		_add_text_button(screens, "Lobby", _test_lobby)
		_add_text_button(screens, "Roles", _test_selection)
		_add_text_button(screens, "Game", _test_game)


func _build_log_page(page: VBoxContainer) -> void:
	_log_scroll = _pages[Tab.LOG] as ScrollContainer
	_state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_peers.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_state.add_theme_font_size_override("font_size", 12)
	_peers.add_theme_font_size_override("font_size", 12)
	page.add_child(_state)
	page.add_child(_peers)
	_log_view = RichTextLabel.new()
	_log_view.bbcode_enabled = false
	_log_view.fit_content = true
	_log_view.scroll_active = false
	_log_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_view.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log_view.add_theme_font_size_override("normal_font_size", 12)
	_log_view.add_theme_color_override("default_color", Color(0.78, 0.86, 0.92))
	page.add_child(_log_view)


# --- Widgets -----------------------------------------------------------------------------

func _row(parent: Node) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	return row


func _section_label(parent: Node, text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", Color(ACCENT, 0.85))
	parent.add_child(label)
	return label


func _add_check(parent: Node, text: String, callback: Callable) -> CheckBox:
	var check := CheckBox.new()
	check.text = text
	check.focus_mode = Control.FOCUS_NONE
	check.toggled.connect(func(on: bool) -> void:
		SoundManager.play_ui()
		callback.call(on)
	)
	parent.add_child(check)
	return check


## Buttons in a row share its width; in a flow container they keep their own.
func _add_text_button(parent: Node, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 32)
	button.focus_mode = Control.FOCUS_NONE
	if parent is HBoxContainer or parent is GridContainer:
		## Rows / grids share the fixed panel width: a long label is cut ("…") instead of
		## widening the panel. Not in a flow container, where a clipped button would shrink
		## to nothing instead of wrapping.
		button.clip_text = true
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.tooltip_text = text
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(func() -> void:
		SoundManager.play_ui()
		callback.call()
	)
	parent.add_child(button)
	return button


func _add_icon_button(parent: Node, label: String, icon: Texture2D, callback: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.icon = icon
	button.expand_icon = true
	button.custom_minimum_size = Vector2(108, 40)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_constant_override("icon_max_width", 28)
	button.pressed.connect(func() -> void:
		SoundManager.play_ui()
		callback.call()
	)
	parent.add_child(button)
	return button


func _panel_style(bg: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = Color(ACCENT, 0.55)
	style.set_border_width_all(1)
	style.set_corner_radius_all(12)
	style.content_margin_left = 10
	style.content_margin_top = 8
	style.content_margin_right = 10
	style.content_margin_bottom = 8
	return style


# --- Training dummies --------------------------------------------------------------------

func _on_dummy_hp_changed(value: float) -> void:
	TrainingDummy.max_health_setting = maxf(value, 1.0)
	for dummy in SandboxDummyField.all(get_tree()):
		dummy.refresh_from_settings()
	_status.text = "Sandbox: dummy HP %.0f." % TrainingDummy.max_health_setting


func _on_dummy_invincible_toggled(on: bool) -> void:
	TrainingDummy.invincible = on
	_status.text = "Sandbox: dummies %s." % ("invincible" if on else "destructible")


func _reset_dummies() -> void:
	var dummies := SandboxDummyField.all(get_tree())
	for dummy in dummies:
		dummy.reset_now()
	_status.text = "Sandbox: %d dummy/dummies reset." % dummies.size()


func _clear_dummy_stats() -> void:
	for dummy in SandboxDummyField.all(get_tree()):
		dummy.reset_stats()
	_status.text = "Sandbox: dummy damage counters cleared."


# --- Test tab ----------------------------------------------------------------------------

func _active_sandbox_unit() -> Unit:
	if not GameManager.sandbox_mode:
		return null
	var peer := GameManager.local_peer_id()
	for node in get_tree().get_nodes_in_group("units"):
		if not node is Unit:
			continue
		var unit := node as Unit
		if unit.peer_id == peer and unit.is_alive():
			return unit
	return null


func _sandbox_add_flat(stat: StatBlock.Stat, value: float, label: String) -> void:
	var unit := _active_sandbox_unit()
	if unit == null:
		_status.text = "No active sandbox unit to buff."
		return
	var modifier := StatModifier.new()
	modifier.kind = StatModifier.Kind.FLAT
	modifier.scope = StatModifier.Scope.ONE_STAT
	modifier.stat = stat
	modifier.value = value
	unit.stats.add_modifier(modifier)
	_sandbox_stat_mods.append(modifier)
	_status.text = "Sandbox: %s on %s" % [label, unit.name_label.text if unit.name_label else str(unit.peer_id)]
	_refresh_stats_readout()


func _sandbox_add_crit_chance() -> void:
	_sandbox_add_flat(StatBlock.Stat.CRITICAL_CHANCE, 0.25, "Crit chance +25%")


func _sandbox_add_crit_damage() -> void:
	_sandbox_add_flat(StatBlock.Stat.CRITICAL_DAMAGE_MULTIPLIER, 0.5, "Crit damage +50%")


func _sandbox_add_lifesteal_chance() -> void:
	_sandbox_add_flat(StatBlock.Stat.LIFESTEAL_CHANCE, 0.25, "Lifesteal chance +25%")


func _sandbox_add_lifesteal_amount() -> void:
	_sandbox_add_flat(StatBlock.Stat.LIFESTEAL_AMOUNT, 10.0, "Lifesteal amount +10")


func _sandbox_add_damage() -> void:
	_sandbox_add_flat(StatBlock.Stat.MELEE_DAMAGE, 15.0, "Melee damage +15")


func _sandbox_add_regen() -> void:
	_sandbox_add_flat(StatBlock.Stat.HEALTH_REGENERATION, 5.0, "Regen +5/s")


## The active sandbox character when it is the Hunter; else null with a status hint.
func _active_hunter() -> Unit:
	var unit := _active_sandbox_unit()
	if unit == null or unit.role() != RoleConfig.Role.HUNTER:
		_status.text = "Play the Hunter for this (Sandbox tab: Hunter)."
		return null
	return unit


func _sandbox_change_level(step: int) -> void:
	var hunter := _active_hunter()
	if hunter != null:
		_sandbox_set_level(hunter.level + step)


func _sandbox_set_level(target_level: int) -> void:
	var hunter := _active_hunter()
	if hunter == null:
		return
	hunter.debug_set_level(target_level)
	_status.text = "Sandbox: Hunter Lv %d, %d skill point(s) to spend (keys 1–4)." % [
		hunter.level, hunter.unspent_skill_points()
	]
	_refresh_stats_readout()


func _sandbox_reset_skills() -> void:
	var hunter := _active_hunter()
	if hunter == null:
		return
	hunter.server_reset_skills()
	_status.text = "Sandbox: skill ranks reset, %d point(s) to spend." % hunter.unspent_skill_points()
	_refresh_stats_readout()


func _sandbox_open_loadout() -> void:
	if _active_hunter() == null:
		return
	var picker := get_tree().get_first_node_in_group(HunterLoadoutPanel.GROUP)
	if picker == null or not picker.has_method("open_panel"):
		_status.text = "The skill picker lives in the match HUD — enter the match first."
		return
	picker.call("open_panel")


func _on_no_cooldowns_toggled(on: bool) -> void:
	GameManager.debug_no_skill_cooldowns = on
	if on:
		for node in get_tree().get_nodes_in_group("units"):
			if node is Unit and (node as Unit).role() == RoleConfig.Role.HUNTER:
				(node as Unit).debug_clear_cooldowns()
	_status.text = "Sandbox: skill cooldowns %s." % ("off" if on else "on")


func _on_instant_build_toggled(on: bool) -> void:
	GameManager.debug_instant_build = on
	_status.text = "Sandbox: instant build %s." % ("on" if on else "off")


func _sandbox_clear_stat_mods() -> void:
	var unit := _active_sandbox_unit()
	if unit != null:
		for modifier in _sandbox_stat_mods:
			if modifier != null:
				unit.stats.remove_modifier(modifier)
	## Also strip mods that may have been left on the other sandbox character.
	for node in get_tree().get_nodes_in_group("units"):
		if not node is Unit:
			continue
		var other := node as Unit
		if not GameManager.is_sandbox_character(other.peer_id):
			continue
		for modifier in _sandbox_stat_mods:
			if modifier != null:
				other.stats.remove_modifier(modifier)
	_sandbox_stat_mods.clear()
	_status.text = "Sandbox stat modifiers cleared."
	_refresh_stats_readout()


func _refresh_stats_readout() -> void:
	if _stats_readout == null:
		return
	var unit := _active_sandbox_unit()
	if unit == null or unit.stats == null:
		_stats_readout.text = "No active unit — enter the match and select Runner/Hunter"
		return
	var sheet := unit.stats
	var skills := ""
	if unit.role() == RoleConfig.Role.HUNTER:
		var parts: PackedStringArray = []
		for slot in HunterSkills.SLOT_COUNT:
			var skill := unit.skill_def(slot)
			parts.append("%s %s %d" % [
				HunterSkills.CAST_LABELS[slot], skill.display_name if skill else "?", unit.skill_rank(slot)
			])
		skills = "\n%s | %d pt" % [" · ".join(parts), unit.unspent_skill_points()]
	_stats_readout.text = "Lv %d | XP %.0f / %.0f\nDMG %.0f | Crit %.0f%% ×%.1f\nLS %.0f%% +%.0f | Regen %.1f%s" % [
		unit.level,
		unit.xp,
		XpProgress.xp_to_next(unit.level),
		sheet.final_value(StatBlock.Stat.MELEE_DAMAGE),
		sheet.final_value(StatBlock.Stat.CRITICAL_CHANCE) * 100.0,
		sheet.final_value(StatBlock.Stat.CRITICAL_DAMAGE_MULTIPLIER),
		sheet.final_value(StatBlock.Stat.LIFESTEAL_CHANCE) * 100.0,
		sheet.final_value(StatBlock.Stat.LIFESTEAL_AMOUNT),
		sheet.final_value(StatBlock.Stat.HEALTH_REGENERATION),
		skills,
	]


# --- Session tab -------------------------------------------------------------------------

func _host() -> void:
	var err: Error = NetworkManager.start_server()
	if err == OK:
		_status.text = "Hosting WebSocket on port %d." % NetworkManager.PORT
	else:
		_status.text = "Could not host: %s" % error_string(err)


func _quick_start() -> void:
	if _is_web_client:
		if not _can_launch_web_bot():
			return
		if GameManager.players.size() + 3 > NetworkManager.MAX_PLAYERS:
			_status.text = "Not enough lobby slots for 1 Hunter and 2 Runner bots."
			return
		_launch_bot("hunter", "Hunter")
		_launch_bot("runner", "Runner 1")
		_launch_bot("runner", "Runner 2")
		_status.text = "Starting 1 Hunter and 2 Runner bots."
		return
	if NetworkManager.is_online() and not multiplayer.is_server():
		_status.text = "Leave the current game before starting a scenario."
		return
	if GameManager.phase != GameManager.Phase.LOBBY:
		_status.text = "Reset the match before starting a new scenario."
		return
	if not NetworkManager.is_online():
		var err: Error = NetworkManager.start_server()
		if err != OK:
			_status.text = "Could not host: %s" % error_string(err)
			return
	if not _launch_bot("hunter", "Hunter"):
		return
	if not _launch_bot("runner", "Runner 1"):
		return
	if not _launch_bot("runner", "Runner 2"):
		return
	_hunter_count = 1
	_runner_count = 2
	_status.text = "Hosting with 1 Hunter bot and 2 Runner bots. Continue when they appear."


func _add_runner() -> void:
	_runner_count += 1
	if not _launch_bot("runner", "Runner %d" % _runner_count):
		_runner_count -= 1


func _add_hunter() -> void:
	_hunter_count += 1
	if not _launch_bot("hunter", "Hunter %d" % _hunter_count):
		_hunter_count -= 1


func _test_lobby() -> void:
	if not _can_open_scene_directly():
		return
	GameManager.prepare_lobby_test()
	SceneTransitionManager.transition("", SceneTransitionManager.LOBBY)
	_status.text = "Lobby opened on its own."


func _test_selection() -> void:
	if not _can_open_scene_directly():
		return
	GameManager.prepare_selection_test()
	SceneTransitionManager.transition("", SceneTransitionManager.ROLE_SELECTION)
	_status.text = "Role selection opened on its own."


func _test_game() -> void:
	if not _can_open_scene_directly():
		return
	GameManager.prepare_game_test()
	SceneTransitionManager.transition("", SceneTransitionManager.GAME)
	_status.text = "Game opened on its own as a Runner."


func _can_open_scene_directly() -> bool:
	if NetworkManager.is_online():
		_status.text = "Leave the session before opening a scene on its own."
		return false
	return true


func _continue_to_selection() -> void:
	if not NetworkManager.is_online() or not GameManager.is_host():
		_status.text = "Only the host can open role selection."
		return
	GameManager.continue_to_selection()
	if GameManager.phase == GameManager.Phase.LOBBY:
		_status.text = "Need %d players in the lobby." % GameManager.required_players()
	else:
		_status.text = "Role selection opened."


func _skip_preparation() -> void:
	if not NetworkManager.is_online() or not GameManager.is_host():
		_status.text = "Only the host can skip preparation."
		return
	if GameManager.phase != GameManager.Phase.RUNNER_PREPARATION:
		_status.text = "Preparation is not running."
		return
	GameManager.request_skip_preparation()
	_status.text = "Skipping preparation."


func _reset_match() -> void:
	if NetworkManager.is_online() and not GameManager.is_host():
		_status.text = "Only the host can reset the match."
		return
	_runner_count = 0
	_hunter_count = 0
	GameManager.reset_match()
	_status.text = "Match reset."


func _launch_bot(role: String, bot_name: String) -> bool:
	if _is_web_client:
		if not _can_launch_web_bot():
			return false
		GameManager.request_test_bot(role)
		_status.text = "Requesting %s bot." % role.capitalize()
		return true
	var bin := _bin_edit.text.strip_edges().trim_prefix("\"").trim_suffix("\"")
	if bin.is_empty():
		_status.text = "Set the Godot executable path before launching bots."
		return false
	var args := PackedStringArray()
	if _headless.button_pressed:
		args.append("--headless")
	if _is_godot_editor_binary(bin):
		args.append("--path")
		args.append(ProjectSettings.globalize_path("res://"))
	args.append("--")
	args.append("--bot=%s" % role)
	args.append("--bot-name=%s" % bot_name)
	var pid := OS.create_process(bin, args)
	if pid <= 0:
		_status.text = "Could not start %s. Check the Godot path." % bot_name
		return false
	GameLog.info("SANDBOX", "started %s as %s (pid %d)" % [bot_name, role, pid])
	_status.text = "Started %s." % bot_name
	return true


func _can_launch_web_bot() -> bool:
	if not NetworkManager.dedicated_server or not GameManager.is_host():
		_status.text = "Only the dedicated-server lobby host can add bots."
		return false
	if not GameManager.test_bots_enabled:
		_status.text = "Bot controls are not available on this server."
		return false
	if GameManager.phase != GameManager.Phase.LOBBY:
		_status.text = "Bots can only be added in the lobby."
		return false
	if GameManager.players.size() >= NetworkManager.MAX_PLAYERS:
		_status.text = "The lobby is full."
		return false
	return true


func _is_godot_editor_binary(bin: String) -> bool:
	var bin_dir := bin.get_base_dir()
	var bin_name := bin.get_file().to_lower()

	var dir := DirAccess.open(bin_dir)
	if dir != null:
		for file_name in dir.get_files():
			if file_name.to_lower().ends_with(".pck"):
				return false

	if not OS.has_feature("editor") and bin == OS.get_executable_path():
		return false

	if "godot" in bin_name:
		return true

	var project_dir := ProjectSettings.globalize_path("res://").trim_suffix("/").trim_suffix("\\")
	bin_dir = bin_dir.trim_suffix("/").trim_suffix("\\")
	if bin_dir == project_dir:
		return FileAccess.file_exists(bin_dir.path_join("project.godot"))

	return false


# --- Log tab -----------------------------------------------------------------------------

func _seed_log_view() -> void:
	if _log_view == null:
		return
	_log_view.clear()
	for line in GameLog.history:
		_log_view.append_text(line + "\n")
	_scroll_log_to_end()


func _on_game_log_line(line: String) -> void:
	if _log_view == null:
		return
	_log_view.append_text(line + "\n")
	_scroll_log_to_end()


func _on_test_bot_request_completed(success: bool, message: String) -> void:
	_status.text = message
	var color := Color(0.75, 0.85, 0.95) if success else Color(1.0, 0.62, 0.55)
	_status.add_theme_color_override("font_color", color)


func _scroll_log_to_end() -> void:
	if _log_scroll == null:
		return
	await get_tree().process_frame
	if _log_scroll != null:
		_log_scroll.scroll_vertical = int(_log_scroll.get_v_scroll_bar().max_value)


# --- Refresh -----------------------------------------------------------------------------

func _refresh() -> void:
	_refresh_tabs()
	if _is_web_client:
		var is_host := _should_show_web_panel(
			NetworkManager.is_online(),
			NetworkManager.dedicated_server,
			GameManager.is_host()
		)
		_root.visible = is_host
		_runner_button.disabled = (
			not GameManager.test_bots_enabled
			or GameManager.phase != GameManager.Phase.LOBBY
			or GameManager.players.size() >= NetworkManager.MAX_PLAYERS
		)
		_hunter_button.disabled = _runner_button.disabled
		_continue_button.disabled = not GameManager.can_continue_to_selection()
		_skip_button.disabled = not is_host or GameManager.phase != GameManager.Phase.RUNNER_PREPARATION
		_reset_button.disabled = not is_host
	var seconds := int(ceil(GameManager.time_left))
	var timer := ""
	if GameManager.phase == GameManager.Phase.RUNNER_PREPARATION:
		@warning_ignore("integer_division")
		timer = " (%d:%02d)" % [seconds / 60, seconds % 60]
	_state.text = "State: %s%s" % [GameManager.phase_label(), timer]
	_peers.text = _peer_block()
	_refresh_stats_readout()
	## The switches live in GameManager (session-wide); mirror them without re-firing.
	if _no_cooldowns_check != null:
		_no_cooldowns_check.set_pressed_no_signal(GameManager.debug_no_skill_cooldowns)
	if _instant_build_check != null:
		_instant_build_check.set_pressed_no_signal(GameManager.debug_instant_build)
	if _dummy_invincible_check != null:
		_dummy_invincible_check.set_pressed_no_signal(TrainingDummy.invincible)
	_refresh_dummy_readout()


## Shows only the tabs that apply. Entering the sandbox opens the panel on its Sandbox tab
## (it carries the sandbox's own controls); leaving it goes back to Session.
func _refresh_tabs() -> void:
	if _panel == null:
		return
	var sandbox := GameManager.sandbox_mode
	var tabs := available_tabs(sandbox, not SandboxDummyField.all(get_tree()).is_empty())
	for tab in _tab_buttons:
		(_tab_buttons[tab] as Control).visible = tabs.has(tab)
	if sandbox != _last_sandbox_mode:
		_last_sandbox_mode = sandbox
		_select_tab(Tab.SANDBOX if sandbox else Tab.SESSION)
		if sandbox:
			_set_collapsed(false)
	elif not tabs.has(_current_tab):
		_select_tab(tabs[0])


## Total damage and rolling DPS over every training dummy on the map (SandboxDummyField).
func _refresh_dummy_readout() -> void:
	if _dummy_readout == null:
		return
	var data := SandboxDummyField.readout(get_tree())
	if int(data["count"]) == 0:
		_dummy_readout.text = "No dummy here — pick the \"%s\" scenario." % \
			SandboxScenarios.title_of(SandboxScenarios.HUNTER_DUMMY)
		return
	_dummy_readout.text = "%d dummies | %.0f damage | %.1f DPS (%.0f s window)" % [
		int(data["count"]), float(data["total"]), float(data["dps"]), TrainingDummy.DPS_WINDOW
	]


func _should_show_web_panel(is_online: bool, is_dedicated_server: bool, is_host: bool) -> bool:
	return is_online and is_dedicated_server and is_host


func _peer_block() -> String:
	var lines: PackedStringArray = PackedStringArray()
	if not NetworkManager.is_online():
		lines.append("Peers: offline")
	else:
		var ids: Array[int] = [multiplayer.get_unique_id()]
		for peer_id in multiplayer.get_peers():
			ids.append(int(peer_id))
		ids.sort()
		lines.append("Peers: %s" % str(ids))
	for key in GameManager.players.keys():
		var id := int(key)
		var entry: Dictionary = GameManager.players[id]
		var who := "host" if id == GameManager.session_host_id else "client"
		var player_name := str(entry.get("name", "Player"))
		if GameManager.phase == GameManager.Phase.ROLE_SELECTION:
			var preference := GameManager.role_label(int(entry.get("preferred_role", GameManager.ANY_ROLE)))
			lines.append("%d %s %s — prefers %s" % [id, who, player_name, preference])
		elif GameManager.phase == GameManager.Phase.LOBBY:
			lines.append("%d %s %s" % [id, who, player_name])
		else:
			var role_name := GameManager.role_label(int(entry.get("role", GameManager.ANY_ROLE)))
			lines.append("%d %s %s — %s" % [id, who, player_name, role_name])
	return "\n".join(lines)

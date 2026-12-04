extends Node
## God-mode panel for local multiplayer, the start-menu sandbox and the dedicated-server
## browser host. Hidden for bots, headless runs, release builds without --sandbox, and
## non-host browser clients.
##
## ONE panel with four tabs, so no two debug panels can overlap or offer the same control
## twice. It sits in the single "GodMode" slot of game/sandbox/sandbox_layout.tscn (flush left,
## see sandbox_layout.gd). Its height is fixed — COLLAPSED_HEIGHT minimized, EXPANDED_HEIGHT
## open — so switching tabs never moves anything vertically; a long page scrolls inside. It is
## COLUMN_WIDTH wide, WIDE_WIDTH on the All values tab (file list + values side by side).
## `G` minimizes / expands it, `F2` opens All values (again, or Esc: back to the last tab).
## While the scenario picker is open the panel shrinks to its header, so they never overlap.
##
## Tabs:
##   Game        what you play and how, in collapsible categories: in the sandbox the
##               SandboxControls (scenario, Runner / Hunter, Restart, Exit, Start Crystals) dock
##               in here; outside it the multiplayer test tools (host, continue, skip, reset,
##               bots, open a screen directly). The session-wide switches are always there.
##   Inspect     SandboxInspectView: what you selected — its actions (heal, destroy, Hunter
##               level / skills, training dummies) and its balance values in collapsible
##               categories, only the fields the game reads.
##   All values  SandboxAllValuesView: every balance file, searchable, same categories.
##   Log         match state, peers, game log.
## The status line under the pages is shared: every control reports there.
##
## Layout and look live in the scene game/sandbox/god_mode_panel.tscn (header, tabs, the Game
## tab cards and buttons, Log, status) with the theme ui/sandbox/god_mode_theme.tres; this
## script wires it. Inspect and All values are built in code: what they show comes from the
## selection and the balance files.

const SandboxLayout := preload("res://game/sandbox/sandbox_layout.gd")
## The panel itself: open it in the editor to see the layout (see _build_panel).
const PanelScene := preload("res://game/sandbox/god_mode_panel.tscn")

## Height of the minimized panel: just its header row plus the panel margins.
const COLLAPSED_HEIGHT := 48.0
## Height of the open panel. Fixed, so a tab switch never resizes it; pages scroll inside.
## Must keep the panel above the match timer (tools/test/test_sandbox_left_half.py).
const EXPANDED_HEIGHT := 760.0
## Width on the All values tab: file list (SandboxAllValuesView.LIST_WIDTH) + values.
const WIDE_WIDTH := 800.0

enum Tab { GAME, INSPECT, ALL_VALUES, LOG }
const TAB_TITLES := {
	Tab.GAME: "Game",
	Tab.INSPECT: "Inspect",
	Tab.ALL_VALUES: "All values",
	Tab.LOG: "Log",
}
## The tab buttons in the panel scene (unique names).
const TAB_NODES := {
	Tab.GAME: "GameTab",
	Tab.INSPECT: "InspectTab",
	Tab.ALL_VALUES: "AllValuesTab",
	Tab.LOG: "LogTab",
}
## Game tab categories open on first show; the open state is kept for the session.
static var _fold_open: Dictionary = {}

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
## Header chip with the sandbox scenario ("Free play"); hidden outside the sandbox.
var _scenario_chip: Label
var _collapsed := true
var _tab_buttons: Dictionary = {} ## Tab -> Button
var _pages: Dictionary = {} ## Tab -> ScrollContainer
var _current_tab: int = Tab.GAME
var _last_sandbox_mode := false
## Game tab: the part shown in the sandbox (SandboxControls dock in) and the one outside it.
var _sandbox_section: VBoxContainer
var _session_section: VBoxContainer
var _inspect: SandboxInspectView
var _all_values: SandboxAllValuesView
## The tab F2 / Esc returns to from All values.
var _previous_tab: int = Tab.GAME
## The panel minimized itself for the scenario picker; restore it when the picker closes.
var _minimized_for_picker := false
var _restore_after_picker := false
var _runner_button: Button
var _hunter_button: Button
var _continue_button: Button
var _skip_button: Button
var _reset_button: Button
var _is_web_client := false
var _runner_count := 0
var _hunter_count := 0
var _log_listener: Callable
var _no_cooldowns_check: CheckBox
var _instant_build_check: CheckBox


func _ready() -> void:
	if not LaunchOptions.sandbox_enabled:
		set_process(false)
		return

	_is_web_client = OS.has_feature("web")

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
		_toggle_all_values()
		get_viewport().set_input_as_handled()
		return
	if _panel == null or key.physical_keycode != KEY_G:
		return
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	_toggle_collapsed()
	get_viewport().set_input_as_handled()


# --- Panel shell -------------------------------------------------------------------------

## The panel is the scene game/sandbox/god_mode_panel.tscn (open it in the editor to see and
## edit the layout). Here it is only wired: tabs, fold cards, buttons, the code-built pages.
func _build_panel() -> void:
	_panel = PanelScene.instantiate() as PanelContainer
	_panel.name = "GodModePanel"
	_panel.custom_minimum_size = Vector2(SandboxLayout.COLUMN_WIDTH, COLLAPSED_HEIGHT)
	## The theme file when it exists, else the same theme built from code.
	_panel.theme = GodModeStyle.theme()
	## The scene shows the icon files; in the game they are drawn like every other god-mode icon.
	GodModeStyle.use_runtime_icons(_panel)
	SandboxLayout.place(_panel, _layout, SandboxLayout.Slot.GOD_MODE)

	_scenario_chip = _node("ScenarioChip") as Label
	_scenario_chip.visible = false
	_toggle_button = _node("ToggleButton") as Button
	_toggle_button.add_theme_color_override("icon_normal_color", Color.WHITE)
	_toggle_button.pressed.connect(func() -> void:
		SoundManager.play_ui()
		_toggle_collapsed()
	)
	_body = _node("Body") as Control
	_status = _node("Status") as Label

	for tab in TAB_NODES:
		var button := _node(str(TAB_NODES[tab])) as Button
		button.pressed.connect(func() -> void:
			SoundManager.play_ui()
			_select_tab(tab)
		)
		_tab_buttons[tab] = button
	_pages[Tab.GAME] = _node("GamePage")
	_pages[Tab.INSPECT] = _node("InspectPage")
	_pages[Tab.LOG] = _node("LogPage")

	_wire_game_page()
	_build_inspect_page(_node("InspectPage").get_node("Box") as VBoxContainer)
	_build_all_values_page(_body)
	_wire_log_page()

	_select_tab(Tab.GAME)
	_set_collapsed(true)


## A node of the panel scene by its unique name (%Name).
func _node(unique_name: String) -> Node:
	return _panel.get_node("%" + unique_name)


func _select_tab(tab: int) -> void:
	if tab != _current_tab and _current_tab != Tab.ALL_VALUES:
		_previous_tab = _current_tab
	_current_tab = tab
	for key in _pages:
		(_pages[key] as Control).visible = key == tab
	var button := _tab_buttons.get(tab) as Button
	if button != null:
		button.set_pressed_no_signal(true)
	_apply_size()


## Panel width for the current tab: the file list of All values needs the wide panel.
func panel_width() -> float:
	return WIDE_WIDTH if _current_tab == Tab.ALL_VALUES and not _collapsed else SandboxLayout.COLUMN_WIDTH


func _set_collapsed(collapsed: bool) -> void:
	_collapsed = collapsed
	_body.visible = not collapsed
	_apply_size()
	## "+ G" / "− G": the key is the label, the tooltip says what it does. The icon is drawn in
	## its colour (the scene's tint for the editor preview is lifted in _build_panel).
	_toggle_button.text = "G"
	_toggle_button.icon = GodModeStyle.icon("plus" if collapsed else "minus", GodModeStyle.HINT, 12, 1.0)
	_toggle_button.tooltip_text = "%s the god-mode panel (G)" % ("Expand" if collapsed else "Minimize")


func _apply_size() -> void:
	if _panel == null or _body == null:
		return
	_panel.custom_minimum_size = Vector2(panel_width(), COLLAPSED_HEIGHT if _collapsed else EXPANDED_HEIGHT)
	_panel.reset_size()


## `G`: minimize / expand the god-mode panel.
func _toggle_collapsed() -> void:
	_set_collapsed(not _collapsed)


## `F2`: All values, on the file the Inspect tab shows; again (or Esc) back to the last tab.
func _toggle_all_values() -> void:
	if _panel == null:
		return
	if _current_tab == Tab.ALL_VALUES and not _collapsed:
		_select_tab(_previous_tab)
		_status.text = "All values closed (F2)."
		return
	if _inspect != null and not _inspect.current_path().is_empty():
		_all_values.open_file(_inspect.current_path())
	_select_tab(Tab.ALL_VALUES)
	_set_collapsed(false)
	_status.text = "All values (F2 or Esc: back)."


## _input, not _unhandled_input: the search field has focus on All values and would swallow Esc.
func _input(event: InputEvent) -> void:
	if _panel == null or _collapsed or _current_tab != Tab.ALL_VALUES:
		return
	if not event is InputEventKey:
		return
	var key := event as InputEventKey
	if key.pressed and not key.echo and key.physical_keycode == KEY_ESCAPE:
		_select_tab(_previous_tab)
		get_viewport().set_input_as_handled()


# --- Pages -------------------------------------------------------------------------------

## Game tab, in collapsible cards (laid out in the scene). The Sandbox card is where the match
## HUD's SandboxControls dock (group), so the sandbox has one panel; the session cards hold the
## multiplayer tools, which do nothing in the sandbox and would read like its own Runner /
## Hunter / Restart buttons there.
func _wire_game_page() -> void:
	_sandbox_section = _fold("SandboxFold", "sandbox")
	_sandbox_section.add_to_group(SandboxLayout.SANDBOX_PAGE_GROUP)
	_session_section = _node("SessionSection") as VBoxContainer

	_fold("SessionFold", "session")
	var host := _wire(_node("HostButton"), _host)
	host.visible = not _is_web_client
	_continue_button = _wire(_node("ContinueButton"), _continue_to_selection)
	_skip_button = _wire(_node("SkipButton"), _skip_preparation)
	_reset_button = _wire(_node("ResetMatchButton"), _reset_match)

	_fold("BotsFold", "bots")
	_runner_button = _wire(_node("RunnerBotButton"), _add_runner)
	_hunter_button = _wire(_node("HunterBotButton"), _add_hunter)
	_wire(_node("QuickStartButton"), _quick_start)
	_headless = _node("Headless") as CheckBox
	_bin_edit = _node("BinEdit") as LineEdit
	_bin_edit.text = OS.get_executable_path()
	## Browser clients ask the server for bots: no local process, no screens to open alone.
	_headless.visible = not _is_web_client
	_bin_edit.visible = not _is_web_client

	var screens := _fold("ScreensFold", "screens")
	screens.get_parent().get_parent().visible = not _is_web_client
	_wire(_node("LobbyButton"), _test_lobby)
	_wire(_node("RolesButton"), _test_selection)
	_wire(_node("GameSceneButton"), _test_game)

	_fold("SwitchesFold", "switches")
	_no_cooldowns_check = _wire_check(_node("NoCooldowns"), _on_no_cooldowns_toggled)
	_instant_build_check = _wire_check(_node("InstantBuild"), _on_instant_build_toggled)


func _build_inspect_page(page: VBoxContainer) -> void:
	_inspect = SandboxInspectView.new()
	_inspect.status.connect(func(text: String) -> void: _status.text = text)
	page.add_child(_inspect)


## Not a scrolling page: the file list and the values scroll on their own. Built in code (the
## list comes from the balance files) and put right after the Inspect page.
func _build_all_values_page(body: Control) -> void:
	_all_values = SandboxAllValuesView.new()
	_all_values.name = "AllValuesPage"
	_all_values.status.connect(func(text: String) -> void: _status.text = text)
	body.add_child(_all_values)
	body.move_child(_all_values, (_pages[Tab.INSPECT] as Node).get_index() + 1)
	_pages[Tab.ALL_VALUES] = _all_values


## A fold card of the scene (GodModeFold): opens it as last left, remembers clicks, returns
## the body its controls are in. The card is the body's grandparent (card → column → body),
## so hiding a whole category means hiding `body.get_parent().get_parent()`.
func _fold(unique_name: String, id: String) -> VBoxContainer:
	var card := _node(unique_name) as GodModeFold
	card.adopt(bool(_fold_open.get(id, true)))
	card.toggled.connect(func(open: bool) -> void: _fold_open[id] = open)
	return card.body


func _wire_log_page() -> void:
	_log_scroll = _pages[Tab.LOG] as ScrollContainer
	_state = _node("State") as Label
	_peers = _node("Peers") as Label
	_log_view = _node("LogView") as RichTextLabel


func _on_no_cooldowns_toggled(on: bool) -> void:
	GameManager.debug_no_skill_cooldowns = on
	if on:
		for node in get_tree().get_nodes_in_group("units"):
			if node is Unit and (node as Unit).role() == RoleConfig.Role.HUNTER:
				(node as Unit).debug_clear_cooldowns()
	_status.text = "Switch: skill cooldowns %s." % ("off" if on else "on")


func _on_instant_build_toggled(on: bool) -> void:
	GameManager.debug_instant_build = on
	_status.text = "Switch: instant build %s." % ("on" if on else "off")


# --- Widgets -----------------------------------------------------------------------------

## A button of the scene: click sound, then `callback`.
func _wire(node: Node, callback: Callable) -> Button:
	var button := node as Button
	button.pressed.connect(func() -> void:
		SoundManager.play_ui()
		callback.call()
	)
	return button


## A check box of the scene ("No skill cooldowns", "Instant build"): click sound, then `callback`.
func _wire_check(node: Node, callback: Callable) -> CheckBox:
	var check := node as CheckBox
	check.toggled.connect(func(on: bool) -> void:
		SoundManager.play_ui()
		callback.call(on)
	)
	return check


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
	_refresh_sections()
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
	## The switches live in GameManager (session-wide); mirror them without re-firing.
	if _no_cooldowns_check != null:
		_no_cooldowns_check.set_pressed_no_signal(GameManager.debug_no_skill_cooldowns)
	if _instant_build_check != null:
		_instant_build_check.set_pressed_no_signal(GameManager.debug_instant_build)
	if _inspect != null and not _collapsed and _current_tab == Tab.INSPECT:
		_inspect.refresh()
	if _all_values != null and not _collapsed and _current_tab == Tab.ALL_VALUES:
		_all_values.refresh()
	_follow_scenario_picker()


## Sandbox section in the sandbox, session section outside it. Entering the sandbox opens the
## panel on the Game tab, where its controls are.
func _refresh_sections() -> void:
	if _panel == null:
		return
	var sandbox := GameManager.sandbox_mode
	## The fold card (header + body) around the docked SandboxControls, see _fold().
	_sandbox_section.get_parent().get_parent().visible = sandbox
	_session_section.visible = not sandbox
	_scenario_chip.visible = sandbox
	if sandbox:
		_scenario_chip.text = SandboxScenarios.title_of(GameManager.sandbox_scenario)
	if sandbox != _last_sandbox_mode:
		_last_sandbox_mode = sandbox
		if sandbox:
			_select_tab(Tab.GAME)
			_set_collapsed(false)


## While the scenario picker is open the panel shrinks to its header row, so the centred cards
## never sit under it; it reopens when the picker closes (unless it was minimized before).
func _follow_scenario_picker() -> void:
	if _panel == null:
		return
	var open := get_tree().get_first_node_in_group(SandboxScenarioPicker.GROUP) != null
	if open and not _minimized_for_picker:
		_minimized_for_picker = true
		_restore_after_picker = not _collapsed
		_set_collapsed(true)
	elif not open and _minimized_for_picker:
		_minimized_for_picker = false
		if _restore_after_picker:
			_set_collapsed(false)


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

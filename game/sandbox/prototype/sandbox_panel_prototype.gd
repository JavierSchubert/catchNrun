extends Node
## BACKUP (prototype): the god-mode panel as committed in 228f8bf, before the restyle.
## Not used unless project.godot's Sandbox autoload points at sandbox_panel_prototype.tscn.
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
##   Inspect     SandboxInspectViewPrototype: what you selected — its actions (heal, destroy, Hunter
##               level / skills, training dummies) and its balance values in collapsible
##               categories, only the fields the game reads.
##   All values  SandboxAllValuesViewPrototype: every balance file, searchable, same categories.
##   Log         match state, peers, game log.
## The status line under the pages is shared: every control reports there.

const SandboxLayout := preload("res://game/sandbox/sandbox_layout.gd")
const RUNNER_ICON := preload("res://assets/pictures/runner_core.webp")
const HUNTER_ICON := preload("res://assets/pictures/hunter_guardian.webp")
const INSPECT_ICON := "res://assets/sprites/ui/stats_button.png"
const ALL_VALUES_ICON := "res://assets/sprites/ui/inventory_button.png"
const LOG_ICON := "res://assets/sprites/ui/refresh.png"

## Height of the minimized panel: just its header row plus the panel margins.
const COLLAPSED_HEIGHT := 48.0
## Height of the open panel. Fixed, so a tab switch never resizes it; pages scroll inside.
## Must keep the panel above the match timer (tools/test/test_sandbox_left_half.py).
const EXPANDED_HEIGHT := 760.0
## Width on the All values tab: file list (SandboxAllValuesViewPrototype.LIST_WIDTH) + values.
const WIDE_WIDTH := 800.0
const ACCENT := Color(0.95, 0.82, 0.35)

enum Tab { GAME, INSPECT, ALL_VALUES, LOG }
const TAB_TITLES := {
	Tab.GAME: "Game",
	Tab.INSPECT: "Inspect",
	Tab.ALL_VALUES: "All values",
	Tab.LOG: "Log",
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
var _collapsed := true
var _tab_buttons: Dictionary = {} ## Tab -> Button
var _pages: Dictionary = {} ## Tab -> ScrollContainer
var _current_tab: int = Tab.GAME
var _last_sandbox_mode := false
## Game tab: the part shown in the sandbox (SandboxControls dock in) and the one outside it.
var _sandbox_section: VBoxContainer
var _session_section: VBoxContainer
var _inspect: SandboxInspectViewPrototype
var _all_values: SandboxAllValuesViewPrototype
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
	_status = Label.new()
	_state = Label.new()
	_peers = Label.new()
	_bin_edit = LineEdit.new()
	_headless = CheckBox.new()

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

	## The tabs share the width; one ButtonGroup = exactly one is pressed.
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	body.add_child(tabs)
	var group := ButtonGroup.new()
	var icons := {
		Tab.GAME: RUNNER_ICON,
		Tab.INSPECT: SandboxValueSectionPrototype.small_icon(INSPECT_ICON),
		Tab.ALL_VALUES: SandboxValueSectionPrototype.small_icon(ALL_VALUES_ICON),
		Tab.LOG: SandboxValueSectionPrototype.small_icon(LOG_ICON),
	}
	for tab in TAB_TITLES:
		var button := Button.new()
		button.text = str(TAB_TITLES[tab])
		button.icon = icons[tab]
		button.expand_icon = true
		button.add_theme_constant_override("icon_max_width", 18)
		button.toggle_mode = true
		button.button_group = group
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(0, 32)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		## The four tabs share the fixed width; a label is cut rather than widening the panel.
		button.clip_text = true
		if tab == Tab.ALL_VALUES:
			button.tooltip_text = "Every balance value, searchable (F2)."
		button.pressed.connect(func() -> void:
			SoundManager.play_ui()
			_select_tab(tab)
		)
		tabs.add_child(button)
		_tab_buttons[tab] = button

	body.add_child(HSeparator.new())
	_build_game_page(_new_page(body, Tab.GAME))
	_build_inspect_page(_new_page(body, Tab.INSPECT))
	_build_all_values_page(body)
	_build_log_page(_new_page(body, Tab.LOG))

	body.add_child(HSeparator.new())
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_font_size_override("font_size", 12)
	_status.add_theme_color_override("font_color", Color(0.75, 0.85, 0.95))
	body.add_child(_status)

	_select_tab(Tab.GAME)
	_set_collapsed(true)


## A scrolling page for `tab`; returns the VBox its controls go into.
func _new_page(body: Control, tab: int) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = "%sPage" % str(TAB_TITLES[tab]).replace(" ", "")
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
	_toggle_button.text = "Expand" if collapsed else "Minimize"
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

## Game tab, in collapsible categories. The sandbox category is where the match HUD's
## SandboxControls dock (group), so the sandbox has one panel; the session categories hold the
## multiplayer tools, which do nothing in the sandbox and would read like its own Runner /
## Hunter / Restart buttons there.
func _build_game_page(page: VBoxContainer) -> void:
	_sandbox_section = _fold(page, "sandbox", "Sandbox", RUNNER_ICON)
	_sandbox_section.add_to_group(SandboxLayout.SANDBOX_PAGE_GROUP)

	_session_section = VBoxContainer.new()
	_session_section.add_theme_constant_override("separation", 6)
	page.add_child(_session_section)
	_build_session_section(_session_section)

	var switches := _fold(page, "switches", "Switches", SandboxValueSectionPrototype.small_icon(SandboxValueSectionPrototype.CLOCK_ICON))
	_no_cooldowns_check = _add_check(switches, "No skill cooldowns", _on_no_cooldowns_toggled)
	_no_cooldowns_check.tooltip_text = "Hunter skills are ready again right after a cast."
	_instant_build_check = _add_check(switches, "Instant build", _on_instant_build_toggled)
	_instant_build_check.tooltip_text = "Construction and upgrades finish at once."


func _build_inspect_page(page: VBoxContainer) -> void:
	_inspect = SandboxInspectViewPrototype.new()
	_inspect.status.connect(func(text: String) -> void: _status.text = text)
	page.add_child(_inspect)


## Not a scrolling page: the file list and the values scroll on their own.
func _build_all_values_page(body: Control) -> void:
	_all_values = SandboxAllValuesViewPrototype.new()
	_all_values.name = "AllValuesPage"
	_all_values.status.connect(func(text: String) -> void: _status.text = text)
	body.add_child(_all_values)
	_pages[Tab.ALL_VALUES] = _all_values


## A collapsible category of the Game tab ("▾ Switches"): returns the body its controls go
## into. The wrapper (header + body) is the body's parent, so hiding a whole category means
## hiding `body.get_parent()`.
func _fold(parent: Node, id: String, title: String, icon: Texture2D) -> VBoxContainer:
	var card := PanelContainer.new()
	card.name = "%sFold" % title.replace(" ", "")
	card.add_theme_stylebox_override("panel", _fold_style())
	parent.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	card.add_child(column)
	var header := Button.new()
	header.flat = true
	header.alignment = HORIZONTAL_ALIGNMENT_LEFT
	header.focus_mode = Control.FOCUS_NONE
	header.icon = icon
	header.expand_icon = true
	header.add_theme_constant_override("icon_max_width", 18)
	header.add_theme_font_size_override("font_size", 14)
	header.add_theme_color_override("font_color", ACCENT)
	column.add_child(header)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	column.add_child(body)
	var open := bool(_fold_open.get(id, true))
	var apply := func(is_open: bool) -> void:
		body.visible = is_open
		header.text = "%s  %s" % ["▾" if is_open else "▸", title]
	apply.call(open)
	header.pressed.connect(func() -> void:
		SoundManager.play_ui()
		var next := not bool(_fold_open.get(id, true))
		_fold_open[id] = next
		apply.call(next)
	)
	return body


func _fold_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.105, 0.12, 0.145, 1.0)
	style.border_color = Color(0.2, 0.23, 0.27, 1.0)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 8
	style.content_margin_top = 4
	style.content_margin_right = 8
	style.content_margin_bottom = 8
	return style


## Multiplayer test tools (outside the sandbox): host, bots, match flow, open a screen directly.
func _build_session_section(page: VBoxContainer) -> void:
	var session := _fold(page, "session", "Session", SandboxValueSectionPrototype.small_icon(LOG_ICON))
	var actions := HFlowContainer.new()
	actions.add_theme_constant_override("h_separation", 6)
	actions.add_theme_constant_override("v_separation", 6)
	session.add_child(actions)
	if not _is_web_client:
		_add_text_button(actions, "Host", _host)
	_continue_button = _add_text_button(actions, "Continue", _continue_to_selection)
	_skip_button = _add_text_button(actions, "Skip", _skip_preparation)
	_skip_button.tooltip_text = "Skip Runner preparation and spawn the Hunter."
	_reset_button = _add_text_button(actions, "Reset match", _reset_match)

	var bots_fold := _fold(page, "bots", "Bots", HUNTER_ICON)
	var bots := HFlowContainer.new()
	bots.add_theme_constant_override("h_separation", 6)
	bots.add_theme_constant_override("v_separation", 6)
	bots_fold.add_child(bots)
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
		bots_fold.add_child(_headless)
		_bin_edit.placeholder_text = "Godot executable"
		_bin_edit.text = OS.get_executable_path()
		_bin_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bots_fold.add_child(_bin_edit)

		var screens := _row(_fold(page, "screens", "Open a screen directly", SandboxValueSectionPrototype.small_icon(INSPECT_ICON)))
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

func _row(parent: Node) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	return row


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

extends Node
## Checks the lobby and the role-selection rules without opening a multiplayer game.
## Run with the project so autoloads exist:
##   godot --headless --path . res://tests/session/lobby_and_selection_test.tscn

## Static helpers are called through their scripts (calling them on the autoload instance
## raises STATIC_CALLED_ON_INSTANCE).
const GAME_MANAGER_SCRIPT := preload("res://autoloads/game_manager.gd")
const LAUNCH_OPTIONS_SCRIPT := preload("res://autoloads/launch_options.gd")
const LOBBY_SCENE := "res://ui/lobby/lobby.tscn"
const SELECTION_SCENE := "res://ui/role_selection/role_selection.tscn"

var _failures: PackedStringArray = PackedStringArray()


func _ready() -> void:
	await _run()


func _run() -> void:
	_test_hunter_choice()
	_test_session_host_permissions()
	_test_abandoned_session()
	_test_browser_bot_request_policy()
	_test_chain_modifiers()
	_test_sandbox_action_bar()
	_test_sandbox_panels_minimize()
	_test_sandbox_roster()
	_test_sprite_sync_data()
	_test_skin_progress()
	await _test_skin_screen()
	await _test_victory_screen()
	_test_health_bar()
	_test_match_presentation()
	await _test_lobby()
	await _test_map_choice()
	await _test_role_selection()
	if _failures.is_empty():
		print("PASS: lobby and role selection")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _test_hunter_choice() -> void:
	_check(GAME_MANAGER_SCRIPT.choose_hunter_id({}) == -1, "an empty roster has no hunter")
	var only_hunter := {
		1: _entry("Ada", RoleConfig.Role.RUNNER),
		4: _entry("Bo", RoleConfig.Role.HUNTER),
	}
	var rng := RandomNumberGenerator.new()
	for seed_value in range(1, 11):
		rng.seed = seed_value
		var chosen := GAME_MANAGER_SCRIPT.choose_hunter_id(only_hunter, rng)
		_check(chosen == 4, "the only Hunter request wins (seed %d)" % seed_value)
	rng.seed = 7
	var first := GAME_MANAGER_SCRIPT.choose_hunter_id(only_hunter, rng)
	rng.seed = 7
	var second := GAME_MANAGER_SCRIPT.choose_hunter_id(only_hunter, rng)
	_check(first == second, "the same seed chooses the same hunter")

	var several := {
		2: _entry("Hunter A", RoleConfig.Role.HUNTER),
		3: _entry("Runner", RoleConfig.Role.RUNNER),
		4: _entry("Hunter B", RoleConfig.Role.HUNTER),
	}
	var seen := {}
	for seed_value in range(1, 41):
		rng.seed = seed_value
		var picked := GAME_MANAGER_SCRIPT.choose_hunter_id(several, rng)
		_check(picked == 2 or picked == 4, "a Runner is not chosen while Hunters requested (seed %d)" % seed_value)
		seen[picked] = true
	_check(seen.has(2) and seen.has(4), "several Hunter requests can select either candidate")

	var nobody := {
		1: _entry("Ada", GameManager.ANY_ROLE),
		2: _entry("Bo", RoleConfig.Role.RUNNER),
		3: _entry("Cia", RoleConfig.Role.RUNNER),
	}
	var anybody := {}
	for seed_value in range(1, 41):
		rng.seed = seed_value
		var picked_any := GAME_MANAGER_SCRIPT.choose_hunter_id(nobody, rng)
		_check(picked_any == 1 or picked_any == 2 or picked_any == 3, "with no Hunter request the choice stays in the roster")
		anybody[picked_any] = true
	_check(anybody.size() >= 2, "with no Hunter request more than one player can be chosen")


func _test_session_host_permissions() -> void:
	_check(
		GAME_MANAGER_SCRIPT.is_session_host_peer(2, false, true, 2),
		"the registered client can control a dedicated-server lobby"
	)
	_check(
		not GAME_MANAGER_SCRIPT.is_session_host_peer(3, false, true, 2),
		"other clients cannot control a dedicated-server lobby"
	)
	_check(
		not GAME_MANAGER_SCRIPT.is_session_host_peer(1, true, true, 2),
		"the dedicated server is not treated as a player host"
	)
	_check(
		GAME_MANAGER_SCRIPT.is_session_host_peer(1, true, false, 1),
		"a native listen-server host keeps lobby controls"
	)


func _test_abandoned_session() -> void:
	for current_phase in [
		GameManager.Phase.ROLE_SELECTION,
		GameManager.Phase.RUNNER_PREPARATION,
		GameManager.Phase.HUNTER_ACTIVE,
		GameManager.Phase.ENDED,
	]:
		_check(
			GAME_MANAGER_SCRIPT.is_session_abandoned(current_phase, 0),
			"an empty server in %s returns to the lobby" % GameManager._phase_name(current_phase)
		)
		_check(
			not GAME_MANAGER_SCRIPT.is_session_abandoned(current_phase, 1),
			"a server in %s with a remaining player keeps its match" % GameManager._phase_name(current_phase)
		)
	_check(
		not GAME_MANAGER_SCRIPT.is_session_abandoned(GameManager.Phase.LOBBY, 0),
		"an empty lobby is not reset again"
	)


func _test_browser_bot_request_policy() -> void:
	_check(
		LAUNCH_OPTIONS_SCRIPT._should_enable_sandbox(false, false, true, false, false),
		"browser release builds enable the sandbox"
	)
	_check(
		not LAUNCH_OPTIONS_SCRIPT._should_enable_sandbox(false, false, true, true, false),
		"bot clients do not enable the sandbox"
	)
	_check(
		not LAUNCH_OPTIONS_SCRIPT._should_enable_sandbox(false, false, true, false, true),
		"headless clients do not enable the sandbox"
	)
	_check(
		not LaunchOptions.server_mode or GameManager.test_bots_enabled,
		"dedicated servers enable browser test bots"
	)
	_check(
		GAME_MANAGER_SCRIPT.test_bot_request_error("runner", 2, 2, GameManager.Phase.LOBBY, 2, 0, true, 8).is_empty(),
		"the enabled lobby host can add a Runner bot"
	)
	_check(
		GAME_MANAGER_SCRIPT.test_bot_request_error("hunter", 2, 2, GameManager.Phase.LOBBY, 2, 0, false, 8)
			== "Test bots are disabled on this server.",
		"test bots are rejected unless the server explicitly enables them"
	)
	_check(
		GAME_MANAGER_SCRIPT.test_bot_request_error("runner", 3, 2, GameManager.Phase.LOBBY, 2, 0, true, 8)
			== "Only the lobby host can add test bots.",
		"non-host players cannot start bot processes"
	)
	_check(
		GAME_MANAGER_SCRIPT.test_bot_request_error("runner", 2, 2, GameManager.Phase.HUNTER_ACTIVE, 2, 0, true, 8)
			== "Test bots can only be added in the lobby.",
		"test bots cannot join after the lobby closes"
	)
	_check(
		GAME_MANAGER_SCRIPT.test_bot_request_error("runner", 2, 2, GameManager.Phase.LOBBY, 7, 1, true, 8)
			== "The lobby is full.",
		"pending bot processes count toward the lobby limit"
	)
	_check(
		GAME_MANAGER_SCRIPT.test_bot_request_error("admin", 2, 2, GameManager.Phase.LOBBY, 2, 0, true, 8)
			== "Unknown bot role.",
		"only known bot roles can be launched"
	)


func _test_chain_modifiers() -> void:
	var plain_click := InputEventMouseButton.new()
	var shift_click := InputEventMouseButton.new()
	shift_click.shift_pressed = true
	var ctrl_click := InputEventMouseButton.new()
	ctrl_click.ctrl_pressed = true
	_check(not SelectionManager.is_chain_modifier_held(plain_click), "plain clicks do not append chain waypoints")
	_check(SelectionManager.is_chain_modifier_held(shift_click), "Shift still appends chain waypoints")
	_check(SelectionManager.is_chain_modifier_held(ctrl_click), "Ctrl appends chain waypoints for browser users")


func _test_sandbox_action_bar() -> void:
	var root := VBoxContainer.new()
	add_child(root)
	var sandbox := Node.new()
	sandbox.set_script(load("res://game/sandbox/sandbox_panel.gd"))
	add_child(sandbox)
	_check(
		sandbox.call("_should_show_web_panel", true, true, true),
		"browser sandbox is visible to the dedicated-server lobby host"
	)
	_check(
		not sandbox.call("_should_show_web_panel", true, true, false),
		"browser sandbox is hidden from other players"
	)
	_check(
		not sandbox.call("_should_show_web_panel", true, false, true),
		"browser sandbox requires a dedicated server"
	)
	sandbox.set("_headless", CheckBox.new())
	sandbox.set("_bin_edit", LineEdit.new())
	sandbox.call("_build_session_section", root)
	var runner_button := _button_with_text(root, "+ Runner")
	var hunter_button := _button_with_text(root, "+ Hunter")
	_check(runner_button != null and runner_button.icon != null, "sandbox shows a Runner bot icon")
	_check(hunter_button != null and hunter_button.icon != null, "sandbox shows a Hunter bot icon")
	_check(_button_with_text(root, "Skip") != null, "sandbox has a preparation-skip button")
	root.free()
	sandbox.free()


## One god-mode panel with three tabs (Game, Values, Log): it starts minimized, G expands /
## minimizes it, the Game tab swaps sandbox and session tools, and no button label appears
## twice on a page.
func _test_sandbox_panels_minimize() -> void:
	var host := Control.new()
	add_child(host)
	var sandbox := Node.new()
	sandbox.set_script(load("res://game/sandbox/sandbox_panel.gd"))
	add_child(sandbox)
	for field in ["_state", "_peers", "_status"]:
		sandbox.set(field, Label.new())
	sandbox.set("_headless", CheckBox.new())
	sandbox.set("_bin_edit", LineEdit.new())
	sandbox.set("_layout", host)
	sandbox.call("_build_panel")
	var panel := sandbox.get("_panel") as Control
	var body := sandbox.get("_body") as Control
	_check(panel != null and panel.get_parent() == host, "one god-mode panel is built")
	_check(body != null and not body.visible, "the god-mode panel starts minimized")
	var toggle := sandbox.get("_toggle_button") as Button
	_check(toggle != null and toggle.tooltip_text.begins_with("Expand"), "the minimized panel offers Expand (G)")
	sandbox.call("_toggle_collapsed")
	_check(body.visible, "G expands the panel")
	sandbox.call("_toggle_collapsed")
	_check(not body.visible, "G minimizes it again")

	var tab_buttons: Dictionary = sandbox.get("_tab_buttons")
	var titles: Array = []
	for key in tab_buttons:
		titles.append((tab_buttons[key] as Button).text)
	_check(titles == ["Game", "Inspect", "All values", "Log"],
		"four tabs: Game, Inspect, All values, Log (got %s)" % [titles])
	_check(sandbox.get("_inspect") is SandboxInspectView, "the Inspect tab is the entity inspector")
	_check(sandbox.get("_all_values") is SandboxAllValuesView, "the All values tab lists every file")

	## Wider than the old 260 px column; All values widens it further, F2 toggles it.
	sandbox.call("_toggle_collapsed")
	_check(is_equal_approx(panel.custom_minimum_size.x, 460.0), "the panel is 460 px wide")
	sandbox.call("_toggle_all_values")
	_check(int(sandbox.get("_current_tab")) == 2, "F2 opens All values")
	_check(is_equal_approx(panel.custom_minimum_size.x, 800.0), "All values widens the panel to 800 px")
	sandbox.call("_toggle_all_values")
	_check(int(sandbox.get("_current_tab")) != 2, "F2 again goes back")
	_check(is_equal_approx(panel.custom_minimum_size.x, 460.0), "and the panel narrows again")
	sandbox.call("_toggle_collapsed")

	var sandbox_section := sandbox.get("_sandbox_section") as Control
	## The fold card around the docked controls (header + body), see sandbox_panel._fold.
	var sandbox_card := sandbox_section.get_parent().get_parent() as Control
	var session_section := sandbox.get("_session_section") as Control
	var was_sandbox := GameManager.sandbox_mode
	GameManager.sandbox_mode = false
	sandbox.call("_refresh_sections")
	_check(session_section.visible and not sandbox_card.visible,
		"outside the sandbox the Game tab shows the session tools")
	GameManager.sandbox_mode = true
	sandbox.call("_refresh_sections")
	_check(sandbox_card.visible and not session_section.visible,
		"in the sandbox the Game tab shows the sandbox controls, not the session tools")
	_check(sandbox_section.is_in_group("god_mode_sandbox_page"), "SandboxControls dock into the Game tab")
	GameManager.sandbox_mode = was_sandbox

	## Deduplicated: inside one page, no two buttons share a label.
	var pages: Dictionary = sandbox.get("_pages")
	for key in pages:
		var seen := {}
		for node in (pages[key] as Node).find_children("*", "Button", true, false):
			var text := (node as Button).text
			if text.is_empty() or node is CheckBox:
				continue
			_check(not seen.has(text), "page %d has one '%s' button" % [key, text])
			seen[text] = true

	host.free()
	sandbox.free()


## Start-menu sandbox: one Runner + one Hunter, and the local player switches between them.
func _test_sandbox_roster() -> void:
	GameManager.prepare_sandbox()
	_check(GameManager.sandbox_mode, "prepare_sandbox turns sandbox mode on")
	_check(GameManager.players.size() == 2, "the sandbox has exactly two characters")
	_check(
		int(GameManager.players[GameManager.SANDBOX_RUNNER_ID].role) == RoleConfig.Role.RUNNER,
		"the sandbox has a Runner"
	)
	_check(
		int(GameManager.players[GameManager.SANDBOX_HUNTER_ID].role) == RoleConfig.Role.HUNTER,
		"the sandbox has a Hunter"
	)
	_check(GameManager.phase == GameManager.Phase.HUNTER_ACTIVE, "the Hunter is already active in the sandbox")
	_check(GameManager.local_peer_id() == GameManager.SANDBOX_RUNNER_ID, "the sandbox starts on the Runner")
	## Free play (the default scenario) uses each role's match starting Crystals (docs/sandbox.README.md).
	_check(is_equal_approx(GameManager.crystals_for(GameManager.SANDBOX_HUNTER_ID),
			GameManager.economy_config.hunter_starting_crystals),
		"the Hunter starts with the Hunter starting Crystals")
	_check(is_equal_approx(GameManager.crystals_for(GameManager.SANDBOX_RUNNER_ID),
			GameManager.economy_config.runner_starting_crystals),
		"the Runner starts with the Runner starting Crystals")

	GameManager.set_sandbox_active(GameManager.SANDBOX_HUNTER_ID)
	_check(GameManager.local_peer_id() == GameManager.SANDBOX_HUNTER_ID, "switching hands the controls to the Hunter")
	_check(
		GameManager.is_sandbox_character(GameManager.SANDBOX_HUNTER_ID) and not GameManager.is_sandbox_character(7),
		"only the two sandbox characters are recognised"
	)
	GameManager.set_sandbox_active(7)
	_check(GameManager.local_peer_id() == GameManager.SANDBOX_HUNTER_ID, "an unknown character is ignored")

	## The sandbox never ends on its own, even when a whole side is down.
	GameManager.eliminate_player(GameManager.SANDBOX_RUNNER_ID)
	_check(GameManager.phase == GameManager.Phase.HUNTER_ACTIVE, "the sandbox does not end when the Runner falls")

	GameManager._reset_to_lobby_local()
	_check(not GameManager.sandbox_mode, "leaving the sandbox clears sandbox mode")
	_check(GameManager.players.is_empty(), "leaving the sandbox removes the phantom roster")
	_check(GameManager.local_peer_id() == 1, "outside the sandbox the local id is the network id again")


func _first_of_type(root: Node, type_name: String) -> Node:
	for node in _walk(root):
		if node.is_class(type_name):
			return node
	return null


func _test_sprite_sync_data() -> void:
	var normalized := GameManager._normalize_players({
		1: {"name": "Ada", "skins": PackedInt32Array([1, 3])},
		2: {"name": "Bo"},
	})
	_check(normalized[1].skins == PackedInt32Array([1, 3]), "both skins survive roster synchronization")
	_check(normalized[2].skins == PackedInt32Array([0, 0]), "a missing skin choice gets the default")


## Light skins one after another, then the dark one of the light skin that wins.
func _test_skin_progress() -> void:
	var runner := RoleConfig.Role.RUNNER
	var hunter := RoleConfig.Role.HUNTER
	var progress := SkinProgress.new(2)
	_check(progress.is_unlocked(runner, 0) and progress.is_unlocked(hunter, 0), "both level 1 light skins are free")
	_check(not progress.is_unlocked(runner, 1) and not progress.is_unlocked(runner, SkinProgress.look_of(0, true)), "everything else is locked")
	_check(progress.add_win(runner, 0) == SkinProgress.NONE, "one win is not enough")
	_check(progress.add_win(runner, 0) == 1, "the second win unlocks level 2")
	_check(not progress.is_unlocked(hunter, 1), "Runner wins do not count for the Hunter")
	while not progress.dark_open(runner):
		progress.add_win(runner, 0)
	_check(progress.wins_for(runner, SkinProgress.look_of(0, true)) == 0, "wins for light skins do not count for dark ones")
	progress.add_win(runner, 2)
	_check(progress.add_win(runner, 2) == SkinProgress.look_of(2, true), "winning with a light skin unlocks its dark version")
	_check(not progress.is_unlocked(runner, SkinProgress.look_of(1, true)), "and only this one")
	_check(progress.next_goal(runner, SkinProgress.look_of(2, true)) == SkinProgress.NONE, "wins with a dark skin count for nothing")
	var loaded := SkinProgress.new(2)
	loaded.from_data(progress.to_data())
	_check(loaded.is_unlocked(runner, SkinProgress.look_of(2, true)) and loaded.dark_open(runner), "saved wins are read back")
	loaded.from_data({"light": "x", "dark": PackedInt32Array([1])})
	_check(loaded.dark_open(runner), "damaged data is ignored")


## The skin screen: one choice per role, locked skins only on trial in the sandbox.
func _test_skin_screen() -> void:
	var kept := SettingsManager.skins.duplicate()
	var kept_progress := SettingsManager.progress
	SettingsManager.progress = SkinProgress.new(1)
	SettingsManager.skins = PackedInt32Array([0, 0])
	var runner := RoleConfig.Role.RUNNER
	var hunter := RoleConfig.Role.HUNTER
	while not SettingsManager.progress.dark_open(runner):
		SettingsManager.progress.add_win(runner, 0)
	GameManager.prepare_selection_test()
	var screen := SkinScreen.open_over(self, runner)
	await get_tree().process_frame
	screen.card(3).pressed.emit()
	_check(GameManager.skin_of(1, runner) == 3, "a card dresses the Runner")
	screen.show_version(true)
	screen.card(1).pressed.emit()
	_check(GameManager.skin_of(1, runner) == 3 and SettingsManager.skin_for(runner) == 3, "a locked dark skin cannot be worn")
	SettingsManager.progress.add_win(runner, 1)
	screen.card(1).pressed.emit()
	_check(GameManager.skin_of(1, runner) == SkinProgress.look_of(1, true), "an unlocked dark skin can")
	screen.show_role(hunter)
	screen.card(1).pressed.emit()
	_check(GameManager.skin_of(1, hunter) == 0, "a locked Hunter skin cannot be worn")
	GameManager.set_skin(hunter, GameManager.SPRITE_COUNT)
	_check(SettingsManager.skin_for(hunter) == 0, "an unknown skin is ignored")
	GameManager.prepare_sandbox()
	screen.card(1).pressed.emit()
	_check(GameManager.skin_of(GameManager.SANDBOX_HUNTER_ID, hunter) == 1, "the sandbox lets a locked skin be tried on")
	_check(SettingsManager.skin_for(hunter) == 0, "but it is not kept")
	_check(GameManager.skin_of(GameManager.SANDBOX_RUNNER_ID, runner) == SkinProgress.look_of(1, true), "each role keeps its own skin")
	screen.close()
	GameManager._reset_to_lobby_local()
	SettingsManager.skins = kept
	SettingsManager.progress = kept_progress
	await get_tree().process_frame


## The end of a match: the win counts, the screen names the winners and leads to the lobby.
func _test_victory_screen() -> void:
	var kept_progress := SettingsManager.progress
	SettingsManager.progress = SkinProgress.new(1)
	GameManager.prepare_selection_test()
	GameManager.players[1].role = RoleConfig.Role.RUNNER
	GameManager._finish_match("runner")
	_check(bool(GameManager.last_result.won) and not bool(GameManager.last_result.counted), "a win without an opponent does not count")
	GameManager.players[2] = _entry("Hunter A", RoleConfig.Role.HUNTER)
	GameManager.players[2].role = RoleConfig.Role.HUNTER
	GameManager._finish_match("hunter")
	_check(not bool(GameManager.last_result.won) and not SettingsManager.progress.is_unlocked(RoleConfig.Role.RUNNER, 1), "a defeat does not count")
	GameManager._finish_match("runner")
	_check(int(GameManager.last_result.unlocked) == 1, "a win unlocks the next skin")
	var screen := VictoryScreen.open_over(self, GameManager.last_result)
	await get_tree().process_frame
	_check((screen.find_child("Title", true, false) as Label).text.contains("RUNNERS"), "the screen names the winning side")
	_check((screen.find_child("SkinProgress", true, false) as Label).text.contains("unlocked"), "and the new skin")
	_check(screen.find_child("ReturnToLobby", true, false) is Button, "there is a way back to the lobby")
	screen.get_parent().queue_free()
	GameManager._reset_to_lobby_local()
	_check(GameManager.phase == GameManager.Phase.LOBBY, "the match is over")
	SettingsManager.progress = kept_progress
	await get_tree().process_frame


func _test_health_bar() -> void:
	var health_bar_scene := load("res://ui/hud/health_bar/health_bar.tscn") as PackedScene
	if health_bar_scene == null:
		_fail("the health bar scene loads")
		return
	var health_bar := health_bar_scene.instantiate() as HealthBar
	if health_bar == null:
		_fail("the health bar scene uses its HealthBar script")
		return
	add_child(health_bar)

	var health := HealthComponent.new()
	health.health_changed.connect(health_bar.update_for_health)
	health.setup(100.0)
	health.take_damage(25.0, 100.0)
	_check(is_equal_approx(health_bar.progress_bar.value, 0.75), "health changes update the bar")
	_check(health_bar.health_label.text == "75", "health changes update the visible amount")
	_check(
		health_bar.health_label.get_theme_font_size("font_size") >= 18,
		"the health amount uses a readable font size"
	)
	var fill_style := health_bar.progress_bar.get_theme_stylebox("fill") as StyleBoxFlat
	_check(fill_style != null and fill_style.bg_color.a > 0.0, "the health bar keeps its visible fill style")
	health.free()
	health_bar.free()


func _test_match_presentation() -> void:
	GameManager.players[1] = _entry("Runner", RoleConfig.Role.RUNNER)
	GameManager.players[1].skins = PackedInt32Array([0, 2])
	GameManager.players[2] = _entry("Hunter", RoleConfig.Role.HUNTER)
	GameManager.players[2].skins = PackedInt32Array([4, 0])
	var scene_paths := [
		"res://src/units/runner/runner.tscn",
		"res://src/units/hunter/hunter.tscn",
	]
	var peer_ids := [1, 2]
	var expected_looks := [2, 4]
	var shapes: Array[Shape2D] = []
	for index in scene_paths.size():
		var scene_path: String = scene_paths[index]
		var unit_scene := load(scene_path) as PackedScene
		if unit_scene == null:
			_fail("%s loads" % scene_path)
			continue
		var unit := unit_scene.instantiate()
		unit.name = str(peer_ids[index])
		add_child(unit)
		_check(unit.get_node_or_null("HealthBar") is HealthBar, "%s includes a health bar" % scene_path)
		var health_bar := unit.get_node_or_null("HealthBar") as HealthBar
		var name_label := unit.get_node_or_null("NameLabel") as Label
		var collision := unit.get_node_or_null("CollisionShape2D") as CollisionShape2D
		var collision_circle := collision.shape as CircleShape2D if collision != null else null
		## WP-38: the body radius comes from RoleConfig.
		var radius: float = (unit as Unit).config.body_radius
		_check(
			name_label != null and health_bar != null
				and name_label.offset_bottom < health_bar.offset_top
				and health_bar.scale.is_equal_approx(Vector2.ONE),
			"%s places the name above an unscaled health bar" % scene_path
		)
		_check(
			collision_circle != null and is_equal_approx(collision_circle.radius, radius),
			"%s uses a circular collision shape of its body size (r %s)" % [scene_path, radius]
		)
		if collision_circle != null:
			_check(not shapes.has(collision_circle), "%s owns its collision shape (not the shared one)" % scene_path)
			shapes.append(collision_circle)
		_check(
			(unit as Unit).look() == expected_looks[index],
			"%s has the look chosen in the lobby" % scene_path
		)
		_check(
			health_bar != null and is_equal_approx(health_bar.progress_bar.value, 1.0),
			"%s initializes a visible full health bar" % scene_path
		)
		if index == 0:
			unit.global_position = PlateauMap.world_bounds().end + Vector2(200.0, 100.0)
			unit._clamp_to_map()
			_check(
				unit.global_position.is_equal_approx(PlateauMap.world_bounds().end - Vector2.ONE * Unit.MAP_INSET),
				"units stay inside the map boundary"
			)
		unit.free()

	var match_scene := load("res://game/match/match.tscn") as PackedScene
	if match_scene == null:
		_fail("the match scene loads")
		return
	var match_root := match_scene.instantiate()
	var arena := MapCatalog.create()
	var camera := match_root.get_node_or_null("MatchCamera") as Camera2D
	var camera_script := load("res://game/camera/match_camera.gd") as Script
	var default_camera := Camera2D.new()
	default_camera.set_script(camera_script)
	_check(
		arena != null and arena.position.is_equal_approx(PlateauMap.world_bounds().position),
		"the map stands centred on the origin"
	)
	## Players spawn on the map's Spawns/Player* markers (match.gd _position_for); the map
	## test (tests/maps/arena_maps_test) checks they are free lowland.
	var spawn_root := arena.get_node_or_null("Spawns") if arena != null else null
	_check(spawn_root != null and spawn_root.get_node_or_null("Hunter") != null,
		"the map has runner and Hunter spawn markers")
	if spawn_root != null:
		for i in range(1, 5):
			var marker := spawn_root.get_node_or_null("Player%d" % i) as Node2D
			_check(
				marker != null and PlateauMap.world_bounds().has_point(PlateauMap.map_to_world(marker.position)),
				"spawn marker Player%d lies inside the map" % i
			)
	_check(
		camera != null and is_equal_approx(camera.zoom_factor, float(default_camera.get("zoom_factor")))
			and camera.bounds == PlateauMap.world_bounds(),
		"the match camera uses the configurable script zoom factor without a scene override"
	)
	if camera != null:
		camera.zoom_factor = 2.0
		_check(camera.zoom.is_equal_approx(Vector2(2.0, 2.0)), "changing zoom_factor updates camera zoom")
		camera.zoom_factor = 1.0
		_check(camera.zoom.is_equal_approx(Vector2.ONE), "a zoom factor of 1 resets the camera zoom")

	add_child(default_camera)
	default_camera.bounds = Rect2(-1000.0, -500.0, 2000.0, 1000.0)
	default_camera.bound_padding = 100.0
	default_camera.zoom = Vector2.ONE
	default_camera.global_position = Vector2(-10000.0, 10000.0)
	default_camera._clamp_to_bounds()
	var viewport_size := default_camera.get_viewport().get_visible_rect().size
	var half_view := viewport_size * 0.5
	var expected := Vector2(
		clampf(-10000.0, -1000.0 + half_view.x - 100.0, 1000.0 - half_view.x + 100.0),
		clampf(10000.0, -500.0 + half_view.y - 100.0, 500.0 - half_view.y + 100.0)
	)
	_check(
		default_camera.global_position.is_equal_approx(expected),
		"the match camera clamps with a screen-pixel edge offset"
	)
	_check_camera_ui_padding(default_camera, half_view)
	default_camera.free()
	match_root.free()


## docs/controls.README.md §2.2: the camera scrolls past the map edge as far as the HUD covers
## that side (+ ui_clearance), so a map corner can be scrolled out from under the building panel.
func _check_camera_ui_padding(camera: Camera2D, half_view: Vector2) -> void:
	var CameraScript: GDScript = camera.get_script()
	var view := Vector2(1920.0, 1080.0)
	var rects: Array[Rect2] = [
		Rect2(view.x - 436.0, view.y - 616.0, 420.0, 600.0), ## building panel, bottom-right corner
		Rect2(view.x * 0.5 - 260.0, view.y - 216.0, 520.0, 200.0), ## selection panel, bottom
		Rect2(16.0, view.y - 162.0, 220.0, 146.0), ## minimap, bottom-left corner
		Rect2(700.0, 300.0, 400.0, 300.0), ## floating dialog: no edge
		Rect2(Vector2.ZERO, view), ## full-screen root
	]
	var insets: Vector4 = CameraScript.ui_insets(rects, view)
	_check(is_equal_approx(insets.z, 436.0), "a corner panel counts on the side it reaches less into (right 436, got %s)" % insets)
	_check(is_equal_approx(insets.w, 216.0), "the bottom inset is the deepest bottom panel (216)")
	_check(is_equal_approx(insets.x, 0.0) and is_equal_approx(insets.y, 0.0),
		"the minimap counts at the bottom, floating and full-screen controls nowhere")

	## Padding grows at once with the HUD, then eases back when the panel closes.
	camera.bound_padding = 100.0
	camera.ui_clearance = 48.0
	camera._ui_scan_wait = 1000.0 ## keep the injected insets; no tree scan
	camera._ui_insets = Vector4(0.0, 0.0, 436.0, 0.0)
	camera._update_padding(0.016)
	_check(is_equal_approx(camera.padding().z, 484.0) and is_equal_approx(camera.padding().x, 100.0),
		"the right side pads by the panel + clearance, the others keep bound_padding")
	camera.global_position = Vector2(10000.0, 0.0)
	camera._clamp_to_bounds()
	_check(is_equal_approx(camera.global_position.x, 1000.0 - half_view.x + 484.0),
		"the camera scrolls the map edge out past the panel")
	camera._ui_insets = Vector4.ZERO
	camera._update_padding(0.1)
	_check(camera.padding().z < 484.0 and camera.padding().z > 100.0, "closing the panel eases the padding back, no jump")
	camera._update_padding(5.0)
	_check(is_equal_approx(camera.padding().z, 100.0), "and settles on bound_padding")


func _test_map_choice() -> void:
	GameManager.prepare_lobby_test()
	var lobby := (load(LOBBY_SCENE) as PackedScene).instantiate()
	add_child(lobby)
	await get_tree().process_frame
	var picker := lobby.find_children("*", "MapPicker", true, false)[0] as MapPicker
	_check(picker.editable and picker.selected == MapCatalog.current, "the host can pick the map in the lobby")
	picker.map_chosen.emit(MapCatalog.WINTER)
	_check(MapCatalog.current == MapCatalog.WINTER and picker.selected == MapCatalog.WINTER, "the clicked map is chosen and marked")
	_check(PlateauMap.world_bounds().size == MapCatalog.entry(MapCatalog.WINTER).size, "the world bounds follow the map")
	GameManager.choose_map(&"no_such_map")
	_check(MapCatalog.current == MapCatalog.WINTER, "an unknown map changes nothing")
	var kept := GameManager.session_host_id
	GameManager.session_host_id = 99
	GameManager.players_changed.emit()
	_check(GameManager.is_host() or not picker.editable, "others only see the choice")
	GameManager.session_host_id = kept
	var phase := GameManager.phase
	GameManager.phase = GameManager.Phase.ROLE_SELECTION
	GameManager.choose_map(MapCatalog.OASIS)
	_check(MapCatalog.current == MapCatalog.WINTER, "the map is fixed once the lobby is over")
	GameManager.phase = phase
	GameManager.choose_map(MapCatalog.VOLCANO)
	lobby.free()


func _test_lobby() -> void:
	GameManager.prepare_lobby_test()
	var lobby := (load(LOBBY_SCENE) as PackedScene).instantiate()
	add_child(lobby)
	await get_tree().process_frame

	var buttons := _button_texts(lobby)
	_check(buttons.has("Host local"), "lobby can host locally")
	_check(buttons.has("Join local"), "lobby can join locally")
	_check(buttons.has("Sandbox"), "lobby offers the Runner + Hunter sandbox")
	_check(buttons.has("Continue (need %d players)" % GameManager.required_players()), "lobby asks for enough players before continuing")
	_check(not buttons.has("Join Runners") and not buttons.has("Join Hunter"), "lobby does not choose roles")

	GameManager.players[1] = _entry("Ada", GameManager.ANY_ROLE)
	GameManager.players[2] = _entry("Bo", GameManager.ANY_ROLE)
	GameManager.players_changed.emit()
	await get_tree().process_frame

	var listed := _list_texts(lobby)
	_check(listed.has("Ada (host)"), "lobby lists the host by name")
	_check(listed.has("Bo"), "lobby lists the other player by name")
	_check(not _contains_role_word(listed), "lobby list does not show roles")
	_check(GameManager.can_continue_to_selection(), "two players can continue to role selection")
	_check(int(GameManager.players[1].preferred_role) == GameManager.ANY_ROLE, "the host has not chosen a side")
	_check(GameManager.resolved_hunter_id < 0, "lobby has not resolved a hunter")

	var scene_before := get_tree().current_scene.scene_file_path
	GameManager.continue_to_selection()
	await get_tree().process_frame
	_check(GameManager.phase == GameManager.Phase.ROLE_SELECTION, "continue opens role selection")
	_check(get_tree().current_scene.scene_file_path == scene_before, "a transition from the wrong scene stays put")
	_check(GameManager.resolved_hunter_id < 0, "continuing does not assign the hunter yet")
	lobby.free()


func _test_role_selection() -> void:
	GameManager.local_player_name = "Ada"
	GameManager.prepare_selection_test()
	GameManager.players[2] = _entry("Bo", RoleConfig.Role.RUNNER)
	GameManager.players[3] = _entry("Hunter A", RoleConfig.Role.HUNTER)
	GameManager.players[4] = _entry("Hunter B", RoleConfig.Role.HUNTER)
	var selection := (load(SELECTION_SCENE) as PackedScene).instantiate()
	add_child(selection)
	GameManager.players_changed.emit()
	await get_tree().process_frame
	await get_tree().process_frame

	var runners := selection.find_child("RunnerSide", true, false) as RoleSide
	var hunters := selection.find_child("HunterSide", true, false) as RoleSide
	_check(runners != null and hunters != null, "role selection has a Runner and a Hunter side")
	if runners == null or hunters == null:
		selection.queue_free()
		return
	_check(runners.get_index() < hunters.get_index(), "the Runners are on the left, the Hunter on the right")
	_check(runners.player_names().has("Bo"), "a Runner request is on the left")
	_check(hunters.player_names().has("Hunter A") and hunters.player_names().has("Hunter B"), "every Hunter request is on the right")
	_check(str(selection.call("waiting_text")).contains("Ada (you)"), "a player who has not chosen is named as waiting")

	var actions := _button_texts(selection)
	_check(not actions.has("Join Runners") and not actions.has("Join Hunter"), "the sides themselves are the buttons")
	_check(actions.has("Resolve vote") and actions.has("Start game"), "the host can resolve the vote and start")

	hunters.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	_check(hunters.player_names().has("Ada (you)"), "a click on the right side makes the player a Hunter")
	runners.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	_check(runners.player_names().has("Ada (you)"), "a click on the left side makes the player a Runner")
	_check(not hunters.player_names().has("Ada (you)"), "and takes the player off the other side")
	_check(not str(selection.call("waiting_text")).contains("Ada"), "nobody waits any more")

	GameManager.resolve_roles()
	var resolved_hunter := GameManager.resolved_hunter_id
	_check(resolved_hunter == 3 or resolved_hunter == 4, "resolving the vote picks one of the Hunter requests")
	if not GameManager.players.has(resolved_hunter):
		_fail("resolving the vote assigns an existing player as Hunter")
		selection.queue_free()
		return
	_check(int(GameManager.players[resolved_hunter].role) == RoleConfig.Role.HUNTER, "the resolved player is assigned to the Hunter team")
	var hunter_count := 0
	for key in GameManager.players.keys():
		if int(GameManager.players[key].role) == RoleConfig.Role.HUNTER:
			hunter_count += 1
		else:
			_check(int(GameManager.players[key].role) == RoleConfig.Role.RUNNER, "every non-selected player is assigned to Runners")
	_check(hunter_count == 1, "the vote assigns exactly one Hunter")
	GameManager.resolved_hunter_id = -1
	GameManager._sync_players(GameManager.players)
	_check(
		GameManager.resolved_hunter_id == resolved_hunter,
		"the resolved Hunter is recovered from the synchronized roles"
	)

	var reroll_rng := RandomNumberGenerator.new()
	var reroll_seed := 1
	while true:
		reroll_rng.seed = reroll_seed
		if GAME_MANAGER_SCRIPT.choose_hunter_id(GameManager.players, reroll_rng) != resolved_hunter:
			break
		reroll_seed += 1
	GameManager._assign_roles(reroll_rng)
	_check(
		GameManager.resolved_hunter_id == resolved_hunter,
		"starting after resolving does not choose a different Hunter"
	)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(hunters.player_names() == PackedStringArray([str(GameManager.players[resolved_hunter].name)]), "only the resolved Hunter is on the Hunter side")
	_check(runners.player_names().size() == GameManager.players.size() - 1, "all other players are on the Runner side")
	selection.queue_free()


func _entry(player_name: String, preferred_role: int) -> Dictionary:
	return {
		"name": player_name,
		"preferred_role": preferred_role,
		"role": RoleConfig.Role.RUNNER,
		"skins": PackedInt32Array([0, 0]),
		"alive": true,
	}


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
		print("failed: %s" % message)


func _fail(message: String) -> void:
	_failures.append(message)
	print("failed: %s" % message)


func _button_texts(root: Node) -> PackedStringArray:
	var texts := PackedStringArray()
	for node in _walk(root):
		if node is Button:
			texts.append((node as Button).text)
	return texts


func _button_with_text(root: Node, text: String) -> Button:
	for node in _walk(root):
		if node is Button and (node as Button).text == text:
			return node as Button
	return null


func _list_texts(root: Node) -> PackedStringArray:
	var texts := PackedStringArray()
	for node in _walk(root):
		if node is ItemList:
			var list := node as ItemList
			for index in list.item_count:
				texts.append(list.get_item_text(index))
	return texts


func _contains_role_word(texts: PackedStringArray) -> bool:
	for text in texts:
		if text.contains("Hunter") or text.contains("Runner"):
			return true
	return false


func _walk(node: Node) -> Array[Node]:
	var found: Array[Node] = []
	for child in node.get_children():
		found.append(child)
		found.append_array(_walk(child))
	return found

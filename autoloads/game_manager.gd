extends Node
## MATCH RULES. The server is the only peer that changes shared state.
##
## Clients send requests (register, side vote, movement intent, skip, reset). The server
## validates requests and replicates results; the session host controls lobby actions.
## Scene changes go through SceneTransitionManager.

signal players_changed
signal phase_changed(phase: Phase)
## The next match is played on another map (MapCatalog.current).
signal map_changed
signal player_removed(peer_id: int)
signal player_eliminated(peer_id: int)
## Host-only: a fallen player is back in the roster, as a Catcher; the match scene spawns the unit.
signal player_returned(peer_id: int)
signal match_finished(winner_team: String)
signal all_players_loaded
signal auto_host_failed(error_code: Error)
signal test_bot_request_completed(success: bool, message: String)
## Sandbox only: the locally played character changed (see local_peer_id()).
signal sandbox_character_changed(peer_id: int)
## Host-only: a player finished a research level (WP-27). Clients see it in `players`.
signal research_changed(peer_id: int, research_id: String, level: int)
## Emitted on the machine of the Hunter `peer_id` who just got a structure bounty (H-22);
## the resource bar shows `amount` once next to the balance.
signal bounty_paid(peer_id: int, amount: float)

enum Phase { LOBBY, ROLE_SELECTION, RUNNER_PREPARATION, HUNTER_ACTIVE, ENDED }

const ANY_ROLE := -1
const TEST_PLAYER_ID := 1000
## Roster ids of the computer players ("ai" in their entry). The host plays them; they have no
## connection of their own.
const AI_PLAYER_ID := 2000
const AI_NAMES: Array[String] = ["Bot Ada", "Bot Bruno", "Bot Cleo", "Bot Dario", "Bot Emmi", "Bot Falk", "Bot Greta"]
## Looks per role, light and dark (SkinProgress).
const SPRITE_COUNT := SkinProgress.LOOKS
## Crystal income (mine ticks, Hunter damage) only replicates this often. Spends and
## roster/phase changes bypass the throttle and flush straight away.
const PLAYERS_SYNC_INTERVAL := 0.25
## Single-player sandbox (start menu): one local player owns BOTH roster entries and plays
## whichever character is currently selected. Offline only, so peer 1 is the server.
const SANDBOX_RUNNER_ID := 1
const SANDBOX_HUNTER_ID := TEST_PLAYER_ID
## Test budget for both sandbox characters, so every build / upgrade can be tried. Scenarios
## that want the real match economy ask for EconomyConfig.starting_crystals_for(role) instead.
const SANDBOX_CRYSTALS := SandboxScenarios.TEST_CRYSTALS

var resolved_hunter_id := -1
## True while the start-menu sandbox is running. Cleared by _reset_state().
var sandbox_mode := false
## Sandbox only: the roster id of the character the local player is currently playing.
var sandbox_active_peer := SANDBOX_RUNNER_ID
## Sandbox only: the scenario the sandbox was prepared with (SandboxScenarios ids). Read by the
## match scene (training dummies) and shown in the sandbox chrome.
var sandbox_scenario := SandboxScenarios.FREE
var _next_test_player_id := TEST_PLAYER_ID
var session_host_id := 0
var test_bots_enabled := false
## Test switches of the sandbox Test panel (game/sandbox/sandbox_panel.gd), read on the host.
## Session-wide on purpose (a sandbox restart keeps them); off by default.
##   debug_no_skill_cooldowns: Hunter skills are ready again right after a cast.
##   debug_instant_build: construction and upgrades finish on the next tick.
var debug_no_skill_cooldowns := false
var debug_instant_build := false

var config: MatchConfig
var economy_config: EconomyConfig
var phase := Phase.LOBBY
## peer id -> {name, preferred_role, role, skins, alive, ai, catcher, returns_at, crystals, minerals,
## research}. `catcher`: a caught Runner who now hunts (role HUNTER); `returns_at`: match_elapsed at
## which a fallen player comes back, -1 = he does not. Role is
## assigned when the match starts; skins is one look per RoleConfig.Role; research is {research id -> level} (WP-27).
var players: Dictionary = {}
var time_left := 0.0
## Seconds since preparation / match start (ticks locally on every peer).
var match_elapsed := 0.0
var head_start_duration := 60.0
var local_player_name := "Player"
var local_preferred_role := ANY_ROLE

var runner_spawn_count := 0
var hunter_spawned := false
var hunter_spawned_during_preparation := false
## Host: what everybody did in the running match (result screen).
var match_stats := MatchStats.new()
## Length of the preparation of this match, for a rematch.
var _preparation_seconds := 0.0
## The last finished match for the local player (VictoryScreen): {winner, won, role, look, unlocked, stats}.
var last_result := {}
## Online, on the result screen: seconds until everybody returns to the lobby.
var result_left := 0.0
var phases_seen: Array[String] = []
var players_at_hunter_phase: Array = []

var _loaded_peers: Dictionary = {}
var _announced_loaded := false
var _test_bot_processes: Dictionary = {}
var _next_test_bot_number := 1
var _players_dirty := false
var _players_sync_timer := 0.0


func _ready() -> void:
	config = load("res://balance/rules/match.tres") as MatchConfig
	if config == null:
		push_error("Match config is missing at res://balance/rules/match.tres")
		config = MatchConfig.new()
	economy_config = load("res://balance/rules/economy.tres") as EconomyConfig
	if economy_config == null:
		push_error("Economy config is missing at res://balance/rules/economy.tres")
		economy_config = EconomyConfig.new()
	head_start_duration = config.runner_head_start_duration
	test_bots_enabled = LaunchOptions.server_mode
	if LaunchOptions.head_start >= 0.0:
		head_start_duration = LaunchOptions.head_start
		GameLog.info("MATCH", "head start overridden to %.1f s" % head_start_duration)
	if not LaunchOptions.player_name.is_empty():
		local_player_name = LaunchOptions.player_name
	elif LaunchOptions.host_on_start:
		local_player_name = "Host"
	if not LaunchOptions.bot_role.is_empty():
		local_player_name = LaunchOptions.bot_name

	NetworkManager.hosting_started.connect(_on_hosting_started)
	NetworkManager.joined_server.connect(_on_joined_server)
	NetworkManager.peer_left.connect(_on_peer_left)
	NetworkManager.disconnected.connect(_on_disconnected)
	_reset_state()
	if LaunchOptions.server_mode or LaunchOptions.host_on_start:
		call_deferred("_auto_host")


func _process(delta: float) -> void:
	_tick_players_sync(delta)
	if phase == Phase.RUNNER_PREPARATION or phase == Phase.HUNTER_ACTIVE:
		match_elapsed += delta
		_tick_returns()
	if phase == Phase.ENDED and NetworkManager.is_online() and result_left > 0.0:
		result_left = maxf(result_left - delta, 0.0)
		if result_left <= 0.0 and multiplayer.is_server():
			reset_match()
	if phase != Phase.RUNNER_PREPARATION:
		return
	time_left = maxf(time_left - delta, 0.0)
	if multiplayer.is_server() and time_left <= 0.0:
		_enter_hunter_phase()


func match_elapsed_clock() -> String:
	var total := int(floor(match_elapsed))
	@warning_ignore("integer_division")
	var hours := total / 3600
	@warning_ignore("integer_division")
	var mins := (total % 3600) / 60
	var secs := total % 60
	if hours > 0:
		return "%d:%02d:%02d" % [hours, mins, secs]
	return "%d:%02d" % [mins, secs]


func _auto_host() -> void:
	var err: Error = NetworkManager.start_server()
	if err != OK:
		GameLog.info("MATCH", "auto host failed: %s" % error_string(err))
		auto_host_failed.emit(err)
		if LaunchOptions.server_mode:
			get_tree().quit(1)


func is_host() -> bool:
	return is_session_host_peer(
		multiplayer.get_unique_id(),
		multiplayer.is_server(),
		NetworkManager.dedicated_server,
		session_host_id
	)


static func is_session_host_peer(peer_id: int, server_peer: bool, dedicated_server: bool, host_id: int) -> bool:
	if server_peer:
		return not dedicated_server
	return peer_id == host_id


func required_players() -> int:
	return config.min_players if config != null else 2


func phase_label() -> String:
	return _phase_name(phase)


func role_label(role: int) -> String:
	match role:
		RoleConfig.Role.HUNTER:
			return "Hunter"
		RoleConfig.Role.RUNNER:
			return "Runner"
		_:
			return "Any"


func can_continue_to_selection() -> bool:
	return is_host() and phase == Phase.LOBBY and players.size() >= required_players()


func everyone_loaded() -> bool:
	if players.is_empty():
		return false
	for key in players.keys():
		if not _loaded_peers.has(int(key)) and not is_ai(int(key)):
			return false
	return true


## A computer player, played by the host.
func is_ai(peer_id: int) -> bool:
	return bool((players.get(peer_id, {}) as Dictionary).get("ai", false))


func ai_count() -> int:
	return players.values().filter(func(entry: Dictionary) -> bool: return bool(entry.get("ai", false))).size()


func is_eliminated(peer_id: int) -> bool:
	if not players.has(peer_id):
		return false
	return not bool(players[peer_id].get("alive", true))


func living_runner_ids() -> Array[int]:
	var ids: Array[int] = []
	for key in players.keys():
		var id := int(key)
		var entry: Dictionary = players[id]
		if int(entry.get("role", RoleConfig.Role.RUNNER)) != RoleConfig.Role.RUNNER:
			continue
		if bool(entry.get("alive", true)):
			ids.append(id)
	return ids


## The Hunter himself; the Catchers on his side do not count (the Runners win when he falls).
func living_hunter_ids() -> Array[int]:
	var ids: Array[int] = []
	for key in players.keys():
		var id := int(key)
		var entry: Dictionary = players[id]
		if int(entry.get("role", RoleConfig.Role.RUNNER)) != RoleConfig.Role.HUNTER or bool(entry.get("catcher", false)):
			continue
		if bool(entry.get("alive", true)):
			ids.append(id)
	return ids


func is_catcher(peer_id: int) -> bool:
	return bool(players.get(peer_id, {}).get("catcher", false))


## The side a player started the match on: a Catcher was a Runner.
static func starting_role(entry: Dictionary) -> int:
	return RoleConfig.Role.RUNNER if bool(entry.get("catcher", false)) else int(entry.get("role", RoleConfig.Role.RUNNER))


## Seconds until a fallen player is back in the match, -1 = he stays out.
func seconds_until_return(peer_id: int) -> float:
	var at := float(players.get(peer_id, {}).get("returns_at", -1.0))
	return maxf(at - match_elapsed, 0.0) if at >= 0.0 else -1.0


## Host.
func _tick_returns() -> void:
	if not multiplayer.is_server():
		return
	for peer_id: int in players.keys():
		if seconds_until_return(peer_id) == 0.0:
			_server_return(peer_id)


## Host. A caught Runner changes sides for good; a fallen Catcher just gets up again.
func _server_return(peer_id: int) -> void:
	var entry: Dictionary = players[peer_id]
	entry.returns_at = -1.0
	entry.alive = true
	if not bool(entry.get("catcher", false)):
		entry.catcher = true
		entry.role = RoleConfig.Role.HUNTER
		entry.crystals = _starting_crystals(RoleConfig.Role.HUNTER)
		entry.minerals = _starting_minerals(RoleConfig.Role.HUNTER)
		entry.skills = HunterSkills.default_loadout()
		entry.research = {}
		GameLog.info("MATCH", "peer %d is a Catcher now" % peer_id)
	_sync_players.rpc(players)
	player_returned.emit(peer_id)


## Host marks a player defeated by `by` (-1 = not a player). The match ends when every Runner is
## down or the Hunter falls; until then a caught Runner comes back as a Catcher (MatchConfig.infection).
func eliminate_player(peer_id: int, by := -1) -> void:
	if not multiplayer.is_server():
		return
	if phase != Phase.RUNNER_PREPARATION and phase != Phase.HUNTER_ACTIVE:
		return
	if not players.has(peer_id) or is_eliminated(peer_id):
		return
	var entry: Dictionary = players[peer_id]
	entry.alive = false
	players[peer_id] = entry
	if int(entry.role) == RoleConfig.Role.RUNNER:
		match_stats.add(peer_id, MatchStats.Stat.SURVIVED, match_elapsed)
		for hunter_id: int in ([by] if players.has(by) else living_hunter_ids()):
			match_stats.add(hunter_id, MatchStats.Stat.CAUGHT)
	if config.infection and phase == Phase.HUNTER_ACTIVE and not sandbox_mode and not living_hunter_ids().is_empty() \
			and not living_runner_ids().is_empty():
		entry.returns_at = match_elapsed + (config.catcher_return_seconds if is_catcher(peer_id) else config.infection_seconds)
	GameLog.info("MATCH", "peer %d eliminated (%s)" % [peer_id, role_label(int(entry.role))])
	_sync_players.rpc(players)
	player_eliminated.emit(peer_id)
	_check_match_end()


func _check_match_end() -> void:
	if not multiplayer.is_server() or sandbox_mode:
		## The sandbox never ends on its own: a fallen character just stays down until Restart.
		return
	if phase != Phase.HUNTER_ACTIVE and phase != Phase.RUNNER_PREPARATION:
		return
	if living_runner_ids().is_empty():
		_finish_match.rpc("hunter", _final_stats())
	elif living_hunter_ids().is_empty():
		_finish_match.rpc("runner", _final_stats())


@rpc("authority", "call_local", "reliable")
func _finish_match(winner_team: String, stats := {}) -> void:
	last_result = _result_for(local_peer_id(), winner_team)
	last_result.stats = stats
	result_left = config.result_screen_seconds
	_set_phase(Phase.ENDED)
	GameLog.info("MATCH", "match finished — %s team wins" % winner_team)
	match_finished.emit(winner_team)


## Counts the win for the local player's skins. A match without a human opponent counts for nothing.
## Host. The survivors get their time now.
func _final_stats() -> Dictionary:
	for id: int in players:
		if not is_eliminated(id) and not is_catcher(id):
			match_stats.add(id, MatchStats.Stat.SURVIVED, match_elapsed)
	return match_stats.values


## The host may start the next match with the same players and sides from the result screen.
func can_rematch() -> bool:
	if phase != Phase.ENDED or (NetworkManager.is_online() and not is_host()):
		return false
	var roles := players.values().map(func(entry: Dictionary) -> int: return int(entry.role))
	return roles.has(RoleConfig.Role.HUNTER) and roles.has(RoleConfig.Role.RUNNER)


func rematch() -> void:
	if not can_rematch():
		return
	if NetworkManager.dedicated_server and not multiplayer.is_server():
		_request_rematch.rpc_id(1)
	else:
		_server_rematch()


@rpc("any_peer", "reliable")
func _request_rematch() -> void:
	if multiplayer.is_server() and sender_id(multiplayer) == session_host_id:
		_server_rematch()


func _server_rematch() -> void:
	if not multiplayer.is_server() or phase != Phase.ENDED or _find_assigned_hunter(players) < 0:
		return
	for id: int in players:
		players[id].alive = true
		players[id].research = {}
	GameLog.info("MATCH", "rematch")
	if NetworkManager.is_online():
		_begin_preparation.rpc(players, _preparation_seconds)
	else:
		_apply_preparation(players, _preparation_seconds)
	SceneTransitionManager.restart(SceneTransitionManager.GAME)


func _result_for(peer_id: int, winner_team: String) -> Dictionary:
	var entry: Dictionary = players.get(peer_id, {})
	var role := int(entry.get("role", RoleConfig.Role.RUNNER))
	var look := skin_of(peer_id, role)
	var won := not entry.is_empty() and winner_team == ("hunter" if role == RoleConfig.Role.HUNTER else "runner")
	var opponents := players.values().any(func(other: Dictionary) -> bool:
		return starting_role(other) != role and not bool(other.get("ai", false)))
	## A Catcher wins along with the Hunter, but being caught must not pay off.
	var counts := won and opponents and not sandbox_mode and not is_catcher(peer_id)
	return {
		"winner": winner_team,
		"playing": not entry.is_empty(),
		"won": won,
		"role": role,
		"look": look,
		"counted": counts,
		"goal": SettingsManager.progress.next_goal(role, look),
		"unlocked": SettingsManager.add_win(role, look) if counts else SkinProgress.NONE,
	}


func sender_id(mp: MultiplayerAPI) -> int:
	## Peer that sent the current RPC. Also returns the right id when the host
	## calls an RPC on itself.
	var id := mp.get_remote_sender_id()
	return id if id != 0 else _own_peer_id(mp)


## The roster id the local player acts as: every "is this mine?" check in the HUD,
## selection, camera, construction and unit input goes through here. Outside the sandbox
## it is simply the network peer id (1 when there is no peer, e.g. in isolated tests).
func local_peer_id() -> int:
	return _own_peer_id(multiplayer)


func _own_peer_id(mp: MultiplayerAPI) -> int:
	if sandbox_mode and players.has(sandbox_active_peer):
		return sandbox_active_peer
	if mp != null and mp.has_multiplayer_peer():
		return mp.get_unique_id()
	return 1


func is_sandbox_character(peer_id: int) -> bool:
	return sandbox_mode and (peer_id == SANDBOX_RUNNER_ID or peer_id == SANDBOX_HUNTER_ID)


## Sandbox only: switch which character the local player controls.
func set_sandbox_active(peer_id: int) -> void:
	if not sandbox_mode or not players.has(peer_id) or peer_id == sandbox_active_peer:
		return
	sandbox_active_peer = peer_id
	## Drop the Seek reveal / aiming if the player leaves the casting Hunter.
	SeekPresentation.cancel_aiming()
	if SeekPresentation.active and SeekPresentation.caster_peer_id != peer_id:
		SeekPresentation.end_active()
	GameLog.info("SANDBOX", "now playing %s" % role_label(int(players[peer_id].get("role", ANY_ROLE))))
	sandbox_character_changed.emit(peer_id)


## --- Hunter skill loadout (WP-32, docs/progression_rework.README.md §3) -----------------
## Three basic skills on Q / W / E and one ultimate on R, picked during the Runner preparation
## (HunterLoadoutPanel). Stored in the roster entry ("skills") so it exists before the Hunter
## spawns; the Hunter unit copies it in _ready.

## Pool skill ids in slots Q / W / E / R for `peer_id` (the default loadout when unset).
func hunter_loadout(peer_id: int) -> PackedInt32Array:
	var entry: Dictionary = players.get(peer_id, {})
	return HunterSkills.sanitize_loadout(entry.get("skills", null))


## A Hunter may change the loadout during the Runner preparation; the sandbox Hunter any time.
func can_change_loadout(peer_id: int) -> bool:
	if not players.has(peer_id):
		return false
	if int(players[peer_id].get("role", ANY_ROLE)) != RoleConfig.Role.HUNTER:
		return false
	return phase == Phase.RUNNER_PREPARATION or sandbox_mode


## Local player picks `loadout` (host checks it).
func request_hunter_loadout(loadout: PackedInt32Array) -> void:
	if not multiplayer.is_server():
		_request_hunter_loadout.rpc_id(1, loadout)
		return
	_apply_hunter_loadout(local_peer_id(), loadout)


@rpc("any_peer", "reliable")
func _request_hunter_loadout(loadout: PackedInt32Array) -> void:
	if not multiplayer.is_server():
		return
	_apply_hunter_loadout(sender_id(multiplayer), loadout)


## Host-only. False (nothing changes) for an invalid loadout or outside the allowed window.
func _apply_hunter_loadout(peer_id: int, loadout: PackedInt32Array) -> bool:
	if not HunterSkills.is_valid_loadout(loadout) or not can_change_loadout(peer_id):
		return false
	var entry: Dictionary = players[peer_id]
	entry["skills"] = PackedInt32Array(loadout)
	players[peer_id] = entry
	## Sandbox: the Hunter is already on the map and takes the new skills right away.
	for node in get_tree().get_nodes_in_group("units"):
		if node.has_method("server_apply_loadout") and int(node.get("peer_id")) == peer_id:
			node.call("server_apply_loadout", loadout)
	_flush_players()
	return true


func note_unit_spawned(role: int) -> void:
	if role == RoleConfig.Role.HUNTER:
		hunter_spawned = true
		if phase != Phase.HUNTER_ACTIVE:
			hunter_spawned_during_preparation = true
			GameLog.info("MATCH", "hunter spawned during preparation")
		else:
			GameLog.info("MATCH", "hunter spawned after preparation")
	else:
		runner_spawn_count += 1
		GameLog.info("MATCH", "runner spawn count is now %d" % runner_spawn_count)


# --- Lobby ---------------------------------------------------------------------------

func _on_hosting_started() -> void:
	_reset_state()
	if NetworkManager.dedicated_server:
		GameLog.info("MATCH", "dedicated WebSocket server started")
	else:
		players[1] = _new_player(local_player_name, ANY_ROLE)
		_set_session_host(1)
		GameLog.info("MATCH", "host registered as %s" % local_player_name)
	players_changed.emit()
	_maybe_auto_start()


func _on_joined_server() -> void:
	GameLog.info("MATCH", "joined, registering as %s" % local_player_name)
	_register.rpc_id(1, local_player_name, ANY_ROLE, SettingsManager.skins)


func _preferred_role() -> int:
	if LaunchOptions.bot_role == "hunter":
		return RoleConfig.Role.HUNTER
	if LaunchOptions.bot_role == "runner":
		return RoleConfig.Role.RUNNER
	return local_preferred_role


## Updates the local preference. If this peer is already hosting the lobby, the roster is updated too.
func set_preferred_role(role: int) -> void:
	local_preferred_role = role
	var local_id := multiplayer.get_unique_id()
	if not is_host() or phase != Phase.LOBBY or not players.has(local_id):
		return
	var entry: Dictionary = players[local_id]
	entry.preferred_role = role
	players[local_id] = entry
	_sync_players.rpc(players)


@rpc("any_peer", "reliable")
func _register(player_name: String, _requested_role: int, skins := PackedInt32Array()) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if phase != Phase.LOBBY:
		GameLog.info("MATCH", "rejected peer %d because the match has already started" % id)
		multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	if players.size() >= NetworkManager.MAX_PLAYERS:
		GameLog.info("MATCH", "rejected peer %d because the lobby is full" % id)
		multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	var clean := player_name.strip_edges().left(24)
	if clean.is_empty():
		clean = "Player %d" % id
	elif clean == "Player":
		clean = "Player %d" % id
	players[id] = _new_player(clean, ANY_ROLE)
	players[id].skins = _normalize_skins(skins)
	if session_host_id == 0:
		_set_session_host(id)
	if _test_bot_processes.has(clean):
		_test_bot_processes.erase(clean)
	GameLog.info("MATCH", "registered peer %d as %s" % [id, clean])
	_sync_players.rpc(players)
	_sync_map.rpc_id(id, String(MapCatalog.current))
	_sync_test_bot_access.rpc_id(id, LaunchOptions.server_mode)
	_maybe_auto_start()


func can_choose_map() -> bool:
	return is_host() and phase == Phase.LOBBY


## The lobby host picks the map of the next match (a MapCatalog id).
func choose_map(id: StringName) -> void:
	if not can_choose_map():
		return
	if multiplayer.is_server():
		_apply_map(id)
	else:
		_request_map.rpc_id(1, String(id))


@rpc("any_peer", "reliable")
func _request_map(id: String) -> void:
	if multiplayer.is_server() and sender_id(multiplayer) == session_host_id:
		_apply_map(id)


func _apply_map(id: StringName) -> void:
	if phase != Phase.LOBBY or not MapCatalog.has(id):
		return
	if NetworkManager.is_online():
		_sync_map.rpc(String(id))
	else:
		_sync_map(String(id))


@rpc("authority", "call_local", "reliable")
func _sync_map(id: String) -> void:
	GameLog.info("MATCH", "map: %s" % id)
	MapCatalog.current = StringName(id)
	map_changed.emit()


func _set_session_host(peer_id: int) -> void:
	session_host_id = peer_id
	if NetworkManager.is_online() and multiplayer.is_server():
		_sync_session_host.rpc(peer_id, NetworkManager.dedicated_server)


@rpc("authority", "call_local", "reliable")
func _sync_session_host(peer_id: int, is_dedicated_server: bool) -> void:
	session_host_id = peer_id
	NetworkManager.dedicated_server = is_dedicated_server
	players_changed.emit()


@rpc("authority", "reliable")
func _sync_test_bot_access(enabled: bool) -> void:
	test_bots_enabled = enabled
	players_changed.emit()


func request_test_bot(role: String) -> void:
	if not NetworkManager.dedicated_server or multiplayer.is_server():
		return
	_request_add_test_bot.rpc_id(1, role)


@rpc("any_peer", "reliable")
func _request_add_test_bot(role: String) -> void:
	if not multiplayer.is_server():
		return
	var requester_id := sender_id(multiplayer)
	_prune_test_bot_processes()
	var error_message := test_bot_request_error(
		role,
		requester_id,
		session_host_id,
		phase,
		players.size(),
		_test_bot_processes.size(),
		LaunchOptions.server_mode,
		NetworkManager.MAX_PLAYERS
	)
	if not error_message.is_empty():
		GameLog.info("BOT", "rejected test bot request from peer %d: %s" % [requester_id, error_message])
		_test_bot_request_result.rpc_id(requester_id, false, error_message)
		return

	var role_name := "Hunter" if role == "hunter" else "Runner"
	var bot_name := "Test %s %d" % [role_name, _next_test_bot_number]
	var args := PackedStringArray(["--headless"])
	if OS.has_feature("editor"):
		args.append("--path")
		args.append(ProjectSettings.globalize_path("res://"))
	args.append("--")
	args.append("--bot=%s" % role)
	args.append("--bot-name=%s" % bot_name)
	var pid := OS.create_process(OS.get_executable_path(), args)
	if pid <= 0:
		var message := "Could not start %s. Check the game server executable." % bot_name
		GameLog.info("BOT", message)
		_test_bot_request_result.rpc_id(requester_id, false, message)
		return
	_test_bot_processes[bot_name] = pid
	_next_test_bot_number += 1
	GameLog.info("BOT", "started %s as a %s (pid %d)" % [bot_name, role_name, pid])
	_test_bot_request_result.rpc_id(requester_id, true, "Started %s." % bot_name)


@rpc("authority", "reliable")
func _test_bot_request_result(success: bool, message: String) -> void:
	test_bot_request_completed.emit(success, message)


func _prune_test_bot_processes() -> void:
	for bot_name in _test_bot_processes.keys():
		if not OS.is_process_running(int(_test_bot_processes[bot_name])):
			_test_bot_processes.erase(bot_name)


static func test_bot_request_error(
	role: String,
	requester_id: int,
	host_id: int,
	current_phase: int,
	player_count: int,
	pending_bot_count: int,
	enabled: bool,
	max_players: int
) -> String:
	if not enabled:
		return "Test bots are disabled on this server."
	if requester_id != host_id:
		return "Only the lobby host can add test bots."
	if current_phase != Phase.LOBBY:
		return "Test bots can only be added in the lobby."
	if role != "runner" and role != "hunter":
		return "Unknown bot role."
	if player_count + pending_bot_count >= max_players:
		return "The lobby is full."
	return ""


@rpc("authority", "call_local", "reliable")
func _sync_players(raw_players: Dictionary) -> void:
	## A full roster just went out / came in, so nothing is left pending.
	_clear_players_dirty()
	players = _normalize_players(raw_players)
	resolved_hunter_id = _find_assigned_hunter(players)
	players_changed.emit()


static func _find_assigned_hunter(roster: Dictionary) -> int:
	for key in roster.keys():
		var id := int(key)
		if starting_role(roster[id]) == RoleConfig.Role.HUNTER:
			return id
	return -1


func _maybe_auto_start() -> void:
	var needed := LaunchOptions.auto_start_players
	if needed <= 0 or not multiplayer.is_server() or phase != Phase.LOBBY:
		return
	if players.size() >= needed and players.size() >= required_players():
		GameLog.info("MATCH", "lobby is full (%d players); opening role selection" % players.size())
		_advance_to_selection()


## --- Computer players --------------------------------------------------------------------
## They fill a lobby or make up a practice match. The host runs their units (Unit._is_bot).

## The session host adds one in the lobby. Which side it plays is decided with the roles.
func add_ai_player() -> void:
	if multiplayer.is_server():
		_server_add_ai_player()
	else:
		_request_add_ai_player.rpc_id(1)


func remove_ai_player() -> void:
	if multiplayer.is_server():
		_server_remove_ai_player()
	else:
		_request_remove_ai_player.rpc_id(1)


@rpc("any_peer", "reliable")
func _request_add_ai_player() -> void:
	if multiplayer.is_server() and sender_id(multiplayer) == session_host_id:
		_server_add_ai_player()


@rpc("any_peer", "reliable")
func _request_remove_ai_player() -> void:
	if multiplayer.is_server() and sender_id(multiplayer) == session_host_id:
		_server_remove_ai_player()


func _server_add_ai_player() -> void:
	if phase != Phase.LOBBY or players.size() >= NetworkManager.MAX_PLAYERS:
		return
	_put_ai_player()
	_broadcast_players()


func _server_remove_ai_player() -> void:
	if phase != Phase.LOBBY:
		return
	for id: int in range(AI_PLAYER_ID + NetworkManager.MAX_PLAYERS, AI_PLAYER_ID - 1, -1):
		if is_ai(id):
			players.erase(id)
			_broadcast_players()
			return


## Returns the id of the new entry.
func _put_ai_player() -> int:
	var number := 0
	while players.has(AI_PLAYER_ID + number):
		number += 1
	var entry := _new_player(AI_NAMES[number % AI_NAMES.size()], ANY_ROLE)
	entry.ai = true
	## Light skins only, so nobody wonders how a bot earned a dark one.
	var look := (number + 1) % SkinProgress.MODELS
	entry.skins = PackedInt32Array([look, look])
	players[AI_PLAYER_ID + number] = entry
	return AI_PLAYER_ID + number


## Offline match of the local player against computer players: `role` is the player's side,
## `runners` how many Runners there are in total. `easy`: twice the preparation for a Runner,
## half of it for the bots of a Hunter.
func start_practice(role: int, runners: int, easy := false) -> void:
	_reset_state()
	session_host_id = 1
	players[1] = _new_player(local_player_name, role)
	var share := 1.0
	if easy:
		share = 0.5 if role == RoleConfig.Role.HUNTER else 2.0
	runners = clampi(runners, 1, NetworkManager.MAX_PLAYERS - 1)
	var bots := runners if role == RoleConfig.Role.HUNTER else runners - 1
	for i in bots:
		_put_ai_player()
	resolved_hunter_id = 1
	if role != RoleConfig.Role.HUNTER:
		resolved_hunter_id = _put_ai_player()
	for id: int in players:
		players[id].role = RoleConfig.Role.HUNTER if id == resolved_hunter_id else RoleConfig.Role.RUNNER
	_apply_preparation(players, head_start_duration * share)
	GameLog.info("MATCH", "practice started as %s with %d Runner(s)" % [role_label(role), runners])


func _human_ids() -> Array[int]:
	var ids: Array[int] = []
	for id: int in players:
		if not is_ai(id):
			ids.append(id)
	return ids


func _on_peer_left(peer_id: int) -> void:
	if not multiplayer.is_server() or not players.has(peer_id):
		return
	players.erase(peer_id)
	_loaded_peers.erase(peer_id)
	if _human_ids().is_empty():
		## Computer players do not keep a server busy.
		players.clear()
	if session_host_id == peer_id:
		var remaining_ids := _human_ids()
		remaining_ids.sort()
		_set_session_host(remaining_ids[0] if not remaining_ids.is_empty() else 0)
	GameLog.info("MATCH", "removed peer %d from the roster" % peer_id)
	_sync_players.rpc(players)
	player_removed.emit(peer_id)
	_check_all_loaded()
	if is_session_abandoned(phase, players.size()):
		GameLog.info("MATCH", "every player left during %s; returning to the lobby" % _phase_name(phase))
		reset_match()
	else:
		## The Hunter or the last Runner left: there is nobody to play against any more.
		_check_match_end()


## A server whose last player left outside the lobby can never be joined again
## (registration requires LOBBY), so it must return to the lobby on its own.
static func is_session_abandoned(current_phase: int, player_count: int) -> bool:
	return player_count == 0 and current_phase != Phase.LOBBY


func _on_disconnected() -> void:
	_reset_state()
	players_changed.emit()
	SceneTransitionManager.transition("", SceneTransitionManager.LOBBY)


# --- Match flow ----------------------------------------------------------------------

func continue_to_selection() -> void:
	if NetworkManager.dedicated_server and not multiplayer.is_server():
		if can_continue_to_selection():
			_request_continue_to_selection.rpc_id(1)
		return
	if not can_continue_to_selection():
		return
	_advance_to_selection()


func _advance_to_selection() -> void:
	if not multiplayer.is_server() or phase != Phase.LOBBY or players.size() < required_players():
		return
	if NetworkManager.is_online():
		_enter_selection.rpc()
	else:
		_enter_selection()
	SceneTransitionManager.transition(SceneTransitionManager.LOBBY, SceneTransitionManager.ROLE_SELECTION)


@rpc("any_peer", "reliable")
func _request_continue_to_selection() -> void:
	if not multiplayer.is_server() or sender_id(multiplayer) != session_host_id:
		return
	_advance_to_selection()


@rpc("authority", "call_local", "reliable")
func _enter_selection() -> void:
	resolved_hunter_id = -1
	_set_phase(Phase.ROLE_SELECTION)
	GameLog.info("MATCH", "role selection opened")


func request_side(role: int) -> void:
	request_side_for(multiplayer.get_unique_id(), role)


func request_side_for(peer_id: int, role: int) -> void:
	if phase != Phase.ROLE_SELECTION:
		return
	var own_id := multiplayer.get_unique_id()
	var test_player := not NetworkManager.is_online() and peer_id >= TEST_PLAYER_ID
	if peer_id != own_id and not test_player:
		return
	if not test_player and not multiplayer.is_server():
		_request_side.rpc_id(1, role)
		return
	_apply_side(peer_id, role)


@rpc("any_peer", "reliable")
func _request_side(role: int) -> void:
	if not multiplayer.is_server() or phase != Phase.ROLE_SELECTION:
		return
	_apply_side(GameManager.sender_id(multiplayer), role)


func _apply_side(peer_id: int, role: int) -> void:
	if not players.has(peer_id):
		return
	if role != RoleConfig.Role.HUNTER and role != RoleConfig.Role.RUNNER:
		return
	for key in players.keys():
		var assigned_entry: Dictionary = players[key]
		assigned_entry.role = RoleConfig.Role.RUNNER
		players[key] = assigned_entry
	var entry: Dictionary = players[peer_id]
	entry.preferred_role = role
	players[peer_id] = entry
	resolved_hunter_id = -1
	GameLog.info("MATCH", "peer %d requested %s" % [peer_id, role_label(role)])
	if NetworkManager.is_online():
		_sync_players.rpc(players)
	else:
		players_changed.emit()
	_maybe_auto_resolve()


## The look `peer_id` wears in `role`, 0 without a choice.
func skin_of(peer_id: int, role: int) -> int:
	var entry: Dictionary = players.get(peer_id, {})
	return _normalize_skins(entry.get("skins", null))[clampi(role, 0, 1)]


## The local player's choice: remembered on this computer and, before the match starts (in the
## sandbox at any time), put into the roster. A locked skin can only be tried on in the sandbox.
func set_skin(role: int, index: int) -> void:
	if index < 0 or index >= SPRITE_COUNT:
		return
	var unlocked := SettingsManager.progress.is_unlocked(role, index)
	if not unlocked and not sandbox_mode:
		return
	if unlocked:
		SettingsManager.set_skin(role, index)
	if sandbox_mode:
		## Both characters belong to the local player.
		for id: int in players:
			_apply_skin(id, role, index)
		return
	set_skin_for(multiplayer.get_unique_id(), role, index)


func set_skin_for(peer_id: int, role: int, index: int) -> void:
	if not _skins_open() or index < 0 or index >= SPRITE_COUNT:
		return
	var test_player := not NetworkManager.is_online() and peer_id >= TEST_PLAYER_ID
	if peer_id != multiplayer.get_unique_id() and not test_player:
		return
	if not test_player and not multiplayer.is_server():
		_request_skin.rpc_id(1, role, index)
		return
	_apply_skin(peer_id, role, index)


func _skins_open() -> bool:
	return phase == Phase.LOBBY or phase == Phase.ROLE_SELECTION


@rpc("any_peer", "reliable")
func _request_skin(role: int, index: int) -> void:
	if multiplayer.is_server() and _skins_open():
		_apply_skin(GameManager.sender_id(multiplayer), role, index)


func _apply_skin(peer_id: int, role: int, index: int) -> void:
	if not players.has(peer_id) or role < 0 or role > 1 or index < 0 or index >= SPRITE_COUNT:
		return
	var entry: Dictionary = players[peer_id]
	var skins := _normalize_skins(entry.get("skins", null))
	skins[role] = index
	entry["skins"] = skins
	players[peer_id] = entry
	if NetworkManager.is_online():
		_sync_players.rpc(players)
	else:
		players_changed.emit()


func add_test_player() -> void:
	if NetworkManager.is_online():
		return
	var id := _next_test_player_id
	_next_test_player_id += 1
	players[id] = _new_player("Tester %d" % (id - TEST_PLAYER_ID + 1), ANY_ROLE)
	players_changed.emit()


func resolve_roles() -> void:
	if NetworkManager.dedicated_server and not multiplayer.is_server():
		if is_host() and phase == Phase.ROLE_SELECTION:
			_request_resolve_roles.rpc_id(1)
		return
	if NetworkManager.is_online() and not multiplayer.is_server():
		return
	_resolve_roles_authoritatively()


func _resolve_roles_authoritatively() -> void:
	if not multiplayer.is_server() or phase != Phase.ROLE_SELECTION or players.is_empty():
		return
	_assign_roles()
	if NetworkManager.is_online():
		_sync_players.rpc(players)
	else:
		players_changed.emit()


@rpc("any_peer", "reliable")
func _request_resolve_roles() -> void:
	if not multiplayer.is_server() or sender_id(multiplayer) != session_host_id:
		return
	_resolve_roles_authoritatively()


func start_game_from_selection() -> void:
	if NetworkManager.dedicated_server and not multiplayer.is_server():
		if is_host() and phase == Phase.ROLE_SELECTION:
			_request_start_game.rpc_id(1)
		return
	if phase != Phase.ROLE_SELECTION:
		return
	if NetworkManager.is_online() and not multiplayer.is_server():
		return
	_start_game_authoritatively()


func _start_game_authoritatively() -> void:
	if not multiplayer.is_server() or phase != Phase.ROLE_SELECTION:
		return
	_drop_test_players()
	if players.is_empty():
		return
	_assign_roles()
	if NetworkManager.is_online():
		_begin_preparation.rpc(players, head_start_duration)
	else:
		_apply_preparation(players, head_start_duration)
	SceneTransitionManager.transition(SceneTransitionManager.ROLE_SELECTION, SceneTransitionManager.GAME)


@rpc("any_peer", "reliable")
func _request_start_game() -> void:
	if not multiplayer.is_server() or sender_id(multiplayer) != session_host_id:
		return
	_start_game_authoritatively()


func _maybe_auto_resolve() -> void:
	if LaunchOptions.auto_start_players <= 0 or not multiplayer.is_server() or phase != Phase.ROLE_SELECTION:
		return
	for key in players.keys():
		var preference := int(players[key].preferred_role)
		if is_ai(int(key)):
			continue
		if preference != RoleConfig.Role.HUNTER and preference != RoleConfig.Role.RUNNER:
			return
	GameLog.info("MATCH", "every player has chosen a side")
	start_game_from_selection()


func _drop_test_players() -> void:
	if NetworkManager.is_online():
		return
	for key in players.keys():
		if int(key) >= TEST_PLAYER_ID:
			players.erase(int(key))
	if resolved_hunter_id >= TEST_PLAYER_ID:
		resolved_hunter_id = -1


func _assign_roles(rng: RandomNumberGenerator = null) -> void:
	var hunter_id := resolved_hunter_id
	if not players.has(hunter_id) \
	or int(players[hunter_id].get("role", RoleConfig.Role.RUNNER)) != RoleConfig.Role.HUNTER:
		hunter_id = choose_hunter_id(players, rng)
	resolved_hunter_id = hunter_id
	for key in players.keys():
		var id := int(key)
		var entry: Dictionary = players[id]
		entry.role = RoleConfig.Role.HUNTER if id == hunter_id else RoleConfig.Role.RUNNER
		entry.alive = true
		players[id] = entry
		GameLog.info("MATCH", "peer %d %s -> %s" % [id, entry.name, role_label(int(entry.role))])


static func choose_hunter_id(roster: Dictionary, rng: RandomNumberGenerator = null) -> int:
	var requested: Array[int] = []
	var everyone: Array[int] = []
	var computers: Array[int] = []
	for key in roster.keys():
		var id := int(key)
		everyone.append(id)
		if bool(roster[id].get("ai", false)):
			computers.append(id)
		if int(roster[id].preferred_role) == RoleConfig.Role.HUNTER:
			requested.append(id)
	## Nobody wants to be the Hunter: a computer player takes it if there is one.
	var pool: Array[int] = requested
	if pool.is_empty():
		pool = everyone if computers.is_empty() else computers
	if pool.is_empty():
		return -1
	var roll := randi() if rng == null else rng.randi()
	var chosen: int = pool[roll % pool.size()]
	GameLog.info("MATCH", "hunter candidates %s; chose peer %d" % [pool, chosen])
	return chosen


func _apply_preparation(raw_players: Dictionary, duration: float) -> void:
	players = _normalize_players(raw_players)
	for key in players.keys():
		var entry: Dictionary = players[key]
		entry.role = starting_role(entry) ## A rematch: the Catchers are Runners again.
		entry.catcher = false
		entry.returns_at = -1.0
		entry["crystals"] = _starting_crystals(int(entry.get("role", RoleConfig.Role.RUNNER)))
		entry["minerals"] = _starting_minerals(int(entry.get("role", RoleConfig.Role.RUNNER)))
		players[key] = entry
	resolved_hunter_id = _find_assigned_hunter(players)
	time_left = duration
	_preparation_seconds = duration
	match_stats.clear()
	match_elapsed = 0.0
	_loaded_peers.clear()
	_announced_loaded = false
	runner_spawn_count = 0
	hunter_spawned = false
	hunter_spawned_during_preparation = false
	players_at_hunter_phase.clear()
	_clear_players_dirty()
	_set_phase(Phase.RUNNER_PREPARATION)
	players_changed.emit()
	GameLog.info("MATCH", "runner preparation started (%.1f s)" % duration)


@rpc("authority", "call_local", "reliable")
func _begin_preparation(raw_players: Dictionary, duration: float) -> void:
	_apply_preparation(raw_players, duration)


func request_skip_preparation() -> void:
	if multiplayer.is_server():
		_request_skip_preparation()
	else:
		_request_skip_preparation.rpc_id(1)


@rpc("any_peer", "reliable")
func _request_skip_preparation() -> void:
	if not multiplayer.is_server() or GameManager.sender_id(multiplayer) != session_host_id:
		return
	if phase != Phase.RUNNER_PREPARATION:
		return
	GameLog.info("MATCH", "host skipped runner preparation")
	time_left = 0.0
	_enter_hunter_phase()


func _enter_hunter_phase() -> void:
	if not multiplayer.is_server() or phase != Phase.RUNNER_PREPARATION:
		return
	GameLog.info("MATCH", "runner preparation ended")
	_apply_phase.rpc(Phase.HUNTER_ACTIVE)


@rpc("authority", "call_local", "reliable")
func _apply_phase(new_phase: int) -> void:
	if new_phase == Phase.HUNTER_ACTIVE:
		time_left = 0.0
	_set_phase(new_phase)


## Each peer calls this once its match scene is ready. The host waits until every
## roster peer has reported, then the match scene spawns units.
@rpc("any_peer", "reliable")
func report_scene_ready() -> void:
	if not multiplayer.is_server():
		return
	var id := GameManager.sender_id(multiplayer)
	if not players.has(id):
		GameLog.info("MATCH", "ignoring scene-ready from unknown peer %d" % id)
		return
	_loaded_peers[id] = true
	GameLog.info("MATCH", "peer %d scene ready (%d/%d)" % [id, _loaded_peers.size(), players.size()])
	_check_all_loaded()


func _check_all_loaded() -> void:
	if phase == Phase.LOBBY or phase == Phase.ROLE_SELECTION or phase == Phase.ENDED or _announced_loaded:
		return
	if not everyone_loaded():
		return
	_announced_loaded = true
	GameLog.info("MATCH", "all players have loaded the match")
	all_players_loaded.emit()


func reset_match() -> void:
	if NetworkManager.dedicated_server and not multiplayer.is_server():
		if is_host():
			_request_reset_match.rpc_id(1)
		return
	if NetworkManager.is_online() and multiplayer != null and not multiplayer.is_server():
		return
	## Reset state first, then defer the scene change so units stop processing
	## before MultiplayerAPI / tree teardown (avoids null multiplayer.is_server crashes).
	if NetworkManager.is_online() and multiplayer != null:
		_reset_to_lobby.rpc()
	else:
		_reset_to_lobby_local()
	SceneTransitionManager.call_deferred("force_open", SceneTransitionManager.LOBBY)


@rpc("any_peer", "reliable")
func _request_reset_match() -> void:
	if not multiplayer.is_server() or sender_id(multiplayer) != session_host_id:
		return
	reset_match()


@rpc("authority", "call_local", "reliable")
func _reset_to_lobby() -> void:
	_reset_to_lobby_local()


func _reset_to_lobby_local() -> void:
	if sandbox_mode:
		## The sandbox roster is synthetic: leaving it must not leave two phantom players behind.
		players.clear()
		sandbox_mode = false
		sandbox_active_peer = SANDBOX_RUNNER_ID
		sandbox_scenario = SandboxScenarios.default_id()
	if not NetworkManager.is_online() and ai_count() > 0:
		## A practice match leaves nobody behind in the start menu either.
		players.clear()
	for key in players.keys():
		var entry: Dictionary = players[key]
		entry.alive = true
		entry.role = RoleConfig.Role.RUNNER
		entry.preferred_role = ANY_ROLE
		entry.catcher = false
		entry.returns_at = -1.0
		players[key] = entry
	resolved_hunter_id = -1
	time_left = 0.0
	match_elapsed = 0.0
	_loaded_peers.clear()
	_announced_loaded = false
	runner_spawn_count = 0
	hunter_spawned = false
	hunter_spawned_during_preparation = false
	_set_phase(Phase.LOBBY)
	players_changed.emit()
	GameLog.info("MATCH", "match reset to the lobby")


# --- Helpers -------------------------------------------------------------------------

func _new_player(player_name: String, preferred_role: int) -> Dictionary:
	return {
		"name": player_name,
		"preferred_role": preferred_role,
		"role": RoleConfig.Role.RUNNER,
		"skins": SettingsManager.skins.duplicate(),
		"alive": true,
		"ai": false,
		"catcher": false,
		"returns_at": -1.0,
		"crystals": _starting_crystals(RoleConfig.Role.RUNNER),
		"minerals": _starting_minerals(RoleConfig.Role.RUNNER),
		"skills": HunterSkills.default_loadout(),
		"research": {},
	}


func _normalize_players(raw_players: Dictionary) -> Dictionary:
	var normalized := {}
	for key in raw_players.keys():
		var id := int(key)
		var entry: Dictionary = raw_players[key]
		normalized[id] = {
			"name": str(entry.get("name", "Player %d" % id)),
			"preferred_role": int(entry.get("preferred_role", ANY_ROLE)),
			"role": int(entry.get("role", RoleConfig.Role.RUNNER)),
			"skins": _normalize_skins(entry.get("skins", null)),
			"alive": bool(entry.get("alive", true)),
			"ai": bool(entry.get("ai", false)),
			"catcher": bool(entry.get("catcher", false)),
			"returns_at": float(entry.get("returns_at", -1.0)),
			"crystals": float(entry.get("crystals", _starting_crystals(int(entry.get("role", RoleConfig.Role.RUNNER))))),
			"minerals": float(entry.get("minerals", 0.0)),
			"skills": HunterSkills.sanitize_loadout(entry.get("skills", null)),
			"research": _normalize_research(entry.get("research", {})),
		}
	return normalized


## One valid look per role, whatever arrived.
static func _normalize_skins(raw: Variant) -> PackedInt32Array:
	var skins := PackedInt32Array([0, 0])
	if raw is PackedInt32Array or raw is Array:
		for role in mini(raw.size(), skins.size()):
			skins[role] = clampi(int(raw[role]), 0, SPRITE_COUNT - 1)
	return skins


## Research levels arrive as a Dictionary over RPC; keep only string ids and int levels.
static func _normalize_research(raw: Variant) -> Dictionary:
	var result := {}
	if raw is Dictionary:
		for key in (raw as Dictionary).keys():
			var level := int((raw as Dictionary)[key])
			if level > 0:
				result[str(key)] = level
	return result


## Crystals a player of `role` (RoleConfig.Role) starts a match with (balance/rules/economy.tres).
func _starting_crystals(role: int) -> float:
	return economy_config.starting_crystals_for(role) if economy_config != null else 0.0


func _starting_minerals(role: int) -> float:
	return economy_config.runner_starting_minerals if economy_config != null and role != RoleConfig.Role.HUNTER else 0.0


## --- Economy (docs/economy.README.md) -------------------------------------------------

func crystals_for(peer_id: int) -> float:
	if not players.has(peer_id):
		return 0.0
	return float(players[peer_id].get("crystals", 0.0))


## Host-only. Returns false (and spends nothing) when the player cannot afford `amount`.
func try_spend_crystals(peer_id: int, amount: float) -> bool:
	return try_spend(peer_id, amount, 0.0)


func minerals_for(peer_id: int) -> float:
	if not players.has(peer_id):
		return 0.0
	return float(players[peer_id].get("minerals", 0.0))


## Host-only. Pays both currencies in one step, or nothing at all when either falls short.
func try_spend(peer_id: int, crystals: float, minerals: float) -> bool:
	if not multiplayer.is_server() or crystals < 0.0 or minerals < 0.0 or not players.has(peer_id):
		return false
	if crystals == 0.0 and minerals == 0.0:
		return true
	if crystals_for(peer_id) < crystals or minerals_for(peer_id) < minerals:
		return false
	var entry: Dictionary = players[peer_id]
	entry["crystals"] = crystals_for(peer_id) - crystals
	entry["minerals"] = minerals_for(peer_id) - minerals
	players[peer_id] = entry
	## Spending is replicated immediately so the build UI never shows stale affordability.
	_flush_players()
	return true


## `earned`: false for money that comes back (refunds).
func grant_crystals(peer_id: int, amount: float, earned := true) -> void:
	if not multiplayer.is_server() or amount <= 0.0 or not players.has(peer_id):
		return
	var entry: Dictionary = players[peer_id]
	entry["crystals"] = float(entry.get("crystals", 0.0)) + amount
	if earned:
		match_stats.add(peer_id, MatchStats.Stat.EARNED, amount)
	players[peer_id] = entry
	_mark_players_dirty()


func grant_minerals(peer_id: int, amount: float) -> void:
	if not multiplayer.is_server() or amount <= 0.0 or not players.has(peer_id):
		return
	var entry: Dictionary = players[peer_id]
	entry["minerals"] = minerals_for(peer_id) + amount
	players[peer_id] = entry
	_mark_players_dirty()


## --- Research (WP-27, docs/research.README.md) -------------------------------------

## Research level `peer_id` has reached in `research_id` (0 = not researched).
func research_level(peer_id: int, research_id: String) -> int:
	if not players.has(peer_id):
		return 0
	return ResearchCatalog.level_in(players[peer_id], research_id)


## Every research level of `peer_id` ({id -> level}); a copy, safe to keep.
func research_levels(peer_id: int) -> Dictionary:
	if not players.has(peer_id):
		return {}
	var research: Variant = players[peer_id].get("research", {})
	return (research as Dictionary).duplicate() if research is Dictionary else {}


## Host-only. Records a finished research level and replicates it at once. Research belongs to
## the player, not to the Research Center, so it survives the center's destruction.
func set_research_level(peer_id: int, research_id: String, level: int) -> void:
	if not multiplayer.is_server() or not players.has(peer_id):
		return
	var entry: Dictionary = players[peer_id]
	var research: Dictionary = (entry.get("research", {}) as Dictionary).duplicate()
	research[research_id] = maxi(level, 0)
	entry["research"] = research
	players[peer_id] = entry
	_flush_players()
	research_changed.emit(peer_id, research_id, level)


## Host-only. Turns damage the Hunter actually applied into Crystal income. The
## damage -> Crystal rate lives here, not at the combat call site (docs/economy.README.md §3.1).
## Returns the Crystals granted (0 when nothing was paid), for the Hunter's income popup.
func award_damage_crystals(peer_id: int, applied_damage: float) -> float:
	if not multiplayer.is_server() or applied_damage <= 0.0 or not players.has(peer_id):
		return 0.0
	var rate := economy_config.hunter_crystals_per_damage if economy_config != null else 0.0
	if rate <= 0.0:
		return 0.0
	var amount := applied_damage * rate * _income_share(peer_id)
	grant_crystals(peer_id, amount)
	return amount


## What a Catcher earns of the Hunter's income.
func _income_share(peer_id: int) -> float:
	return economy_config.catcher_income_share if is_catcher(peer_id) else 1.0


## Host-only. Structure bounty (WP-32 H-22, docs/economy.README.md §3.2): the Hunter `peer_id`
## destroyed (or forced the owner to demolish) a structure the owner had put `invested`
## Crystals into; he gets structure_bounty_for(invested). The payout is announced once to
## that Hunter's machine (bounty_paid -> resource bar pop). Returns the Crystals paid.
func award_structure_bounty(peer_id: int, invested: float, structure_name := "") -> float:
	if not multiplayer.is_server() or invested <= 0.0 or not players.has(peer_id):
		return 0.0
	var amount := structure_bounty_for(invested) * _income_share(peer_id)
	if amount <= 0.0:
		return 0.0
	grant_crystals(peer_id, amount)
	## Spent / earned big sums replicate at once, like try_spend_crystals.
	_flush_players()
	GameLog.info("ECONOMY", "peer %d bounty %d for %s (invested %d)" % [
		peer_id, int(amount), structure_name, int(invested)
	])
	match bounty_route(peer_id):
		"local":
			bounty_paid.emit(peer_id, amount)
		"rpc":
			_rpc_bounty_paid.rpc_id(peer_id, amount)
	return amount


## Bounty for destroying a structure with `invested` Crystals in it:
## round(hunter_structure_bounty_base + hunter_structure_bounty_share x invested), 0 for nothing.
func structure_bounty_for(invested: float) -> float:
	if invested <= 0.0 or economy_config == null:
		return 0.0
	return roundf(
		economy_config.hunter_structure_bounty_base
		+ invested * economy_config.hunter_structure_bounty_share
	)


## Where a bounty announcement for `peer_id` goes: "local" (this machine plays that Hunter:
## host, offline, sandbox), "rpc" (a connected remote peer), "none" (e.g. a disconnected peer).
func bounty_route(peer_id: int) -> String:
	if peer_id == local_peer_id():
		return "local"
	if multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer_id):
		return "rpc"
	return "none"


@rpc("authority", "reliable")
func _rpc_bounty_paid(amount: float) -> void:
	bounty_paid.emit(local_peer_id(), amount)


# --- Roster replication throttle ------------------------------------------------------
#
# Income arrives in a steady trickle (every mine pays out on its mine_interval, the
# Hunter earns on every hit). A full roster RPC per grant would be a storm, so
# grants only raise a dirty flag and _process coalesces them into one reliable
# _sync_players at most every PLAYERS_SYNC_INTERVAL seconds.

func _mark_players_dirty() -> void:
	_players_dirty = true


func _tick_players_sync(delta: float) -> void:
	if not _players_dirty:
		return
	_players_sync_timer += delta
	if _players_sync_timer >= PLAYERS_SYNC_INTERVAL:
		_flush_players()


## Sends the roster now and drops any pending dirty state.
func _flush_players() -> void:
	_clear_players_dirty()
	_broadcast_players()


func _flush_players_if_dirty() -> void:
	if _players_dirty:
		_flush_players()


## Called when the roster has just been replicated or replaced by some other path.
func _clear_players_dirty() -> void:
	_players_dirty = false
	_players_sync_timer = 0.0


func _broadcast_players() -> void:
	if NetworkManager.is_online():
		_sync_players.rpc(players)
	else:
		players_changed.emit()


func _set_phase(new_phase: int) -> void:
	## Make sure the phase change never lands on clients ahead of pending Crystal income.
	_flush_players_if_dirty()
	phase = new_phase as Phase
	if new_phase == Phase.HUNTER_ACTIVE and players_at_hunter_phase.is_empty():
		players_at_hunter_phase = _roster()
	var label := _phase_name(phase)
	if phases_seen.is_empty() or phases_seen[phases_seen.size() - 1] != label:
		phases_seen.append(label)
		GameLog.info("MATCH", "phase -> %s" % label)
	phase_changed.emit(phase)


func _roster() -> Array:
	var listed: Array = []
	for key in players.keys():
		var id := int(key)
		var entry: Dictionary = players[id]
		listed.append({
			"id": id,
			"name": str(entry.get("name", "")),
			"role": role_label(int(entry.get("role", ANY_ROLE))),
		})
	return listed


func _phase_name(value: int) -> String:
	match value:
		Phase.LOBBY:
			return "LOBBY"
		Phase.ROLE_SELECTION:
			return "ROLE_SELECTION"
		Phase.RUNNER_PREPARATION:
			return "RUNNER_PREPARATION"
		Phase.HUNTER_ACTIVE:
			return "HUNTER_ACTIVE"
		Phase.ENDED:
			return "ENDED"
		_:
			return "UNKNOWN"


func _reset_state() -> void:
	phase = Phase.LOBBY
	sandbox_mode = false
	sandbox_active_peer = SANDBOX_RUNNER_ID
	sandbox_scenario = SandboxScenarios.default_id()
	players.clear()
	_clear_players_dirty()
	session_host_id = 0
	_loaded_peers.clear()
	_announced_loaded = false
	time_left = 0.0
	match_elapsed = 0.0
	runner_spawn_count = 0
	hunter_spawned = false
	hunter_spawned_during_preparation = false
	phases_seen.clear()
	players_at_hunter_phase.clear()
	resolved_hunter_id = -1
	_set_phase(Phase.LOBBY)


func prepare_lobby_test() -> void:
	_reset_state()
	session_host_id = 1


func prepare_selection_test() -> void:
	_reset_state()
	session_host_id = 1
	players[1] = _new_player(local_player_name, ANY_ROLE)
	_set_phase(Phase.ROLE_SELECTION)
	players_changed.emit()


func prepare_game_test() -> void:
	_reset_state()
	session_host_id = 1
	var role := RoleConfig.Role.RUNNER
	if LaunchOptions.test_role == "hunter":
		role = RoleConfig.Role.HUNTER
	var entry := _new_player(local_player_name, role)
	entry.role = role
	entry.crystals = _starting_crystals(role)
	players[1] = entry
	resolved_hunter_id = 1 if role == RoleConfig.Role.HUNTER else -1
	time_left = head_start_duration
	match_elapsed = 0.0
	_set_phase(Phase.RUNNER_PREPARATION)
	players_changed.emit()


## Start-menu sandbox: one Runner (peer 1, the local player) and one Hunter (peer 1000) share
## the match scene, and sandbox_active_peer says which of the two the local player is currently
## playing. `scenario_id` (SandboxScenarios) decides phase, head start, Crystals and which
## character starts active; an empty id keeps the scenario of the previous prepare, so
## restart_sandbox() stays on the same scenario. Everything else — economy, combat, build rules
## — is the normal match code.
func prepare_sandbox(scenario_id := "") -> void:
	var scenario := SandboxScenarios.sanitize(
		scenario_id if not scenario_id.is_empty() else sandbox_scenario
	)
	_reset_state()
	sandbox_mode = true
	sandbox_scenario = scenario
	sandbox_active_peer = SANDBOX_RUNNER_ID \
		if SandboxScenarios.active_role(scenario) == RoleConfig.Role.RUNNER else SANDBOX_HUNTER_ID
	session_host_id = SANDBOX_RUNNER_ID
	var runner_crystals := SandboxScenarios.crystals_for(scenario, _starting_crystals(RoleConfig.Role.RUNNER))
	var hunter_crystals := SandboxScenarios.crystals_for(scenario, _starting_crystals(RoleConfig.Role.HUNTER))
	var runner := _new_player(local_player_name, RoleConfig.Role.RUNNER)
	runner.role = RoleConfig.Role.RUNNER
	runner.crystals = runner_crystals
	runner.minerals = SandboxScenarios.minerals_for(scenario, _starting_minerals(RoleConfig.Role.RUNNER))
	players[SANDBOX_RUNNER_ID] = runner
	var hunter := _new_player("Sandbox Hunter", RoleConfig.Role.HUNTER)
	hunter.role = RoleConfig.Role.HUNTER
	hunter.crystals = hunter_crystals
	players[SANDBOX_HUNTER_ID] = hunter
	resolved_hunter_id = SANDBOX_HUNTER_ID
	## The match scene reports only the character the local player is playing (sender_id()
	## resolves to sandbox_active_peer); the other one has no scene of its own. Which one that
	## is depends on the scenario (hunter_dummy starts on the Hunter).
	var unplayed := SANDBOX_HUNTER_ID if sandbox_active_peer == SANDBOX_RUNNER_ID else SANDBOX_RUNNER_ID
	_loaded_peers[unplayed] = true
	time_left = SandboxScenarios.head_start_for(scenario, head_start_duration)
	match_elapsed = 0.0
	_set_phase(Phase.RUNNER_PREPARATION if SandboxScenarios.prepares(scenario) else Phase.HUNTER_ACTIVE)
	players_changed.emit()
	GameLog.info("SANDBOX", "sandbox prepared — scenario '%s' (Runner %d: %d Crystals, Hunter %d: %d Crystals)" % [
		scenario, SANDBOX_RUNNER_ID, int(runner_crystals), SANDBOX_HUNTER_ID, int(hunter_crystals)
	])


## Fresh sandbox in the same match scene: both characters respawn, buildings are gone.
## An empty `scenario_id` stays on the current scenario; a known id switches to it.
func restart_sandbox(scenario_id := "") -> void:
	prepare_sandbox(scenario_id)
	get_tree().call_deferred("reload_current_scene")


## Back to the start menu.
func exit_sandbox() -> void:
	reset_match()

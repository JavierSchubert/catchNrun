extends Node
## Command-line options, parsed once at startup. Pass them after `--`:
##   godot --path . -- --sandbox
##   godot --headless --path . -- --bot=hunter --bot-name=Hunter
## Without options the game starts normally. Used by the sandbox and the test harness.

var sandbox_enabled := false ## Debug panel: debug builds, --sandbox, or web builds. Never headless or bots.
var player_name := "" ## --player-name=NAME. Empty keeps the default name.
var server_mode := false ## --server: run the game-owned WebSocket server without a player UI.
var host_on_start := false ## --host: host a local game immediately.
var auto_start_players := 0 ## --auto-start=N: the host starts the match once N players are in the lobby.
var head_start := -1.0 ## --head-start=SECONDS: overrides the Runner preparation time when >= 0.
var host_lifetime := 0.0 ## --host-lifetime=SECONDS: the host quits after this long (0 = never).
var bot_role := "" ## --bot=runner|hunter: run as a bot client. Empty = normal player.
var bot_name := "Bot" ## --bot-name=NAME
var bot_lifetime := 0.0 ## --bot-lifetime=SECONDS: the bot leaves after this long (0 = never).
var report_path := "" ## --report=PATH: write a JSON report of what this process observed.
var open_scene := "" ## --scene=lobby|selection|game|sandbox. Opens that screen directly.
var test_role := "runner" ## --test-role=runner|hunter. Role used by --scene=game.
## --sandbox-scenario=ID: the SandboxScenarios id --scene=sandbox opens with. Empty = default.
var sandbox_scenario := ""
## --map=ID: the MapCatalog map a host, server or sandbox starts with (sets MapCatalog.current).


func _ready() -> void:
	var options := _parse(OS.get_cmdline_user_args())
	player_name = str(options.get("player-name", ""))
	server_mode = options.has("server")
	host_on_start = options.has("host")
	auto_start_players = int(options.get("auto-start", 0))
	head_start = float(options.get("head-start", -1.0))
	host_lifetime = float(options.get("host-lifetime", 0.0))
	bot_role = str(options.get("bot", ""))
	bot_name = str(options.get("bot-name", "Bot"))
	bot_lifetime = float(options.get("bot-lifetime", 0.0))
	report_path = str(options.get("report", ""))
	open_scene = str(options.get("scene", ""))
	test_role = str(options.get("test-role", "runner"))
	sandbox_scenario = str(options.get("sandbox-scenario", ""))
	if not sandbox_scenario.is_empty() and not SandboxScenarios.has(sandbox_scenario):
		push_error("Unknown --sandbox-scenario '%s' (use %s)." % [
			sandbox_scenario, ", ".join(SandboxScenarios.ids())
		])
		sandbox_scenario = ""
	if options.has("map"):
		var map := StringName(str(options["map"]))
		if MapCatalog.has(map):
			MapCatalog.current = map
		else:
			push_error("Unknown --map '%s' (use %s)." % [map, ", ".join(MapCatalog.ids())])
	if not bot_role.is_empty() and bot_role not in ["runner", "hunter"]:
		push_error("Unknown --bot role '%s' (use runner or hunter)." % bot_role)
		bot_role = ""
	if test_role not in ["runner", "hunter"]:
		push_error("Unknown --test-role '%s' (use runner or hunter)." % test_role)
		test_role = "runner"
	var headless := DisplayServer.get_name() == "headless"
	sandbox_enabled = _should_enable_sandbox(
		OS.is_debug_build(),
		options.has("sandbox"),
		OS.has_feature("web"),
		not bot_role.is_empty(),
		headless
	)


static func _should_enable_sandbox(
	debug_build: bool,
	sandbox_option: bool,
	web_build: bool,
	is_bot: bool,
	headless: bool
) -> bool:
	return (debug_build or sandbox_option or web_build) and not is_bot and not headless


static func _parse(args: PackedStringArray) -> Dictionary:
	var result := {}
	for arg in args:
		var parts := arg.trim_prefix("--").split("=", true, 1)
		## "--flag=value" -> String value, bare "--flag" -> true (mixed types on purpose).
		if parts.size() > 1:
			result[parts[0]] = parts[1]
		else:
			result[parts[0]] = true
	return result

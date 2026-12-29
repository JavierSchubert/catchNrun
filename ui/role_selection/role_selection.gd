extends Control
## Role selection: the left half of the screen is the Runners, the right half the Hunter (RoleSide).
## A click on a half puts the local player there. Below are only the host's controls.

@export var button_style: StyleBoxFlat
@export var button_hover_style: StyleBoxFlat

@onready var _result: Label = %Result
@onready var _sides: HBoxContainer = %Sides
@onready var _waiting: Label = %Waiting
@onready var _actions: HBoxContainer = %Actions

var _runner_side: RoleSide
var _hunter_side: RoleSide
var _start_button: Button
var _resolve_button: Button
var _rebuild_queued := false


func _ready() -> void:
	_runner_side = _add_side(RoleConfig.Role.RUNNER)
	_hunter_side = _add_side(RoleConfig.Role.HUNTER)
	if not NetworkManager.is_online():
		_add_button(_actions, "Add test player", func() -> void: GameManager.add_test_player())
	_resolve_button = _add_button(_actions, "Resolve vote", func() -> void: GameManager.resolve_roles())
	_start_button = _add_button(_actions, "Start game", func() -> void: GameManager.start_game_from_selection())

	SettingsMenu.attach(self)
	SoundManager.ensure_music()

	GameManager.players_changed.connect(_queue_rebuild)
	GameManager.phase_changed.connect(func(_phase: GameManager.Phase) -> void: _queue_rebuild())
	_vote_for_automated_peer()
	_queue_rebuild()


func _add_side(role: RoleConfig.Role) -> RoleSide:
	var side := RoleSide.new()
	side.setup(role)
	_sides.add_child(side)
	side.pressed.connect(func() -> void:
		SoundManager.play_ui()
		GameManager.request_side(role)
	)
	side.skins_wanted.connect(func() -> void:
		SoundManager.play_ui()
		SkinScreen.open_over(self, role)
	)
	side.swap_wanted.connect(func(peer_id: int) -> void:
		SoundManager.play_ui()
		GameManager.request_side_for(peer_id, RoleConfig.Role.HUNTER if role == RoleConfig.Role.RUNNER else RoleConfig.Role.RUNNER)
	)
	return side


func _queue_rebuild() -> void:
	if not is_inside_tree() or _rebuild_queued:
		return
	_rebuild_queued = true
	call_deferred("_rebuild")


func _add_button(parent: Node, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 40)
	if button_style != null:
		button.add_theme_stylebox_override("normal", button_style)
		button.add_theme_stylebox_override("pressed", button_style)
	if button_hover_style != null:
		button.add_theme_stylebox_override("hover", button_hover_style)
	button.pressed.connect(func() -> void:
		SoundManager.play_ui()
		callback.call()
	)
	parent.add_child(button)
	return button


func _vote_for_automated_peer() -> void:
	if LaunchOptions.bot_role == "hunter":
		GameManager.request_side(RoleConfig.Role.HUNTER)
	elif LaunchOptions.bot_role == "runner":
		GameManager.request_side(RoleConfig.Role.RUNNER)
	elif LaunchOptions.auto_start_players > 0 and multiplayer.is_server():
		GameManager.request_side(RoleConfig.Role.RUNNER)


func _rebuild() -> void:
	_rebuild_queued = false
	if not is_inside_tree():
		return
	var own_id := multiplayer.get_unique_id()
	var own_role := GameManager.ANY_ROLE
	var waiting := PackedStringArray()
	_runner_side.clear_players()
	_hunter_side.clear_players()
	for key in GameManager.players.keys():
		var id := int(key)
		var entry: Dictionary = GameManager.players[id]
		var shown_role := int(entry.get("preferred_role", GameManager.ANY_ROLE))
		if GameManager.resolved_hunter_id >= 0:
			shown_role = int(entry.get("role", RoleConfig.Role.RUNNER))
		if id == own_id:
			own_role = shown_role
		var player_name := str(entry.get("name", "Player")) + (" (you)" if id == own_id else "")
		if shown_role == GameManager.ANY_ROLE and GameManager.is_ai(id):
			## A computer player takes what is left.
			shown_role = RoleConfig.Role.RUNNER
		if shown_role == GameManager.ANY_ROLE:
			waiting.append(player_name)
			continue
		var side := _hunter_side if shown_role == RoleConfig.Role.HUNTER else _runner_side
		var movable := not NetworkManager.is_online() and id >= GameManager.TEST_PLAYER_ID and not GameManager.is_ai(id)
		side.add_player(id, player_name, GameManager.skin_of(id, shown_role), movable)
	for side: RoleSide in [_runner_side, _hunter_side]:
		side.show_state(GameManager.skin_of(own_id, side.role), own_role == side.role,
			own_role != GameManager.ANY_ROLE and own_role != side.role)
	_waiting.text = "Still choosing: %s" % ", ".join(waiting) if not waiting.is_empty() else "Everybody has chosen a side."
	if GameManager.resolved_hunter_id >= 0 and GameManager.players.has(GameManager.resolved_hunter_id):
		var hunter: Dictionary = GameManager.players[GameManager.resolved_hunter_id]
		_result.text = "%s is the Hunter, everyone else is a Runner." % str(hunter.get("name", "Player"))
	else:
		_result.text = "There is one Hunter. If several want to be it, the draw decides." \
			+ (" If nobody does, a bot takes it." if GameManager.ai_count() > 0 else "")
	var can_control := not NetworkManager.is_online() or GameManager.is_host()
	_resolve_button.visible = can_control
	_start_button.visible = can_control


## Names of the players who have not chosen yet (tests).
func waiting_text() -> String:
	return _waiting.text

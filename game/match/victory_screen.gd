class_name VictoryScreen
extends Control
## End of a match (docs/ui_audio.README.md): who won, the winners as large figures, what the win
## did for the player's skins and the way back to the lobby. The host's button takes everybody
## along; online that happens by itself after MatchConfig.result_screen_seconds.

const LAYER := 90
const LAYER_NAME := "VictoryLayer"
const APPEAR_SECONDS := 0.6
const WIN_COLOR := Color(0.98, 0.84, 0.4)
const LOSS_COLOR := Color(0.72, 0.76, 0.82)

var _return_button: Button
var _countdown: Label


## `result`: GameManager.last_result.
static func open_over(host: Node, result: Dictionary) -> VictoryScreen:
	var layer := CanvasLayer.new()
	layer.name = LAYER_NAME
	layer.layer = LAYER
	host.add_child(layer)
	var screen := VictoryScreen.new()
	screen.name = "VictoryScreen"
	layer.add_child(screen)
	screen._build(result)
	return screen


func _build(result: Dictionary) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var winner := RoleConfig.Role.HUNTER if str(result.winner) == "hunter" else RoleConfig.Role.RUNNER
	var color := SkinScreen.HUNTER_ACCENT if winner == RoleConfig.Role.HUNTER else SkinScreen.RUNNER_ACCENT

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.025, 0.04, 0.82)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var glow := TextureRect.new()
	glow.texture = RoleSide._glow_texture(color, false)
	(glow.texture as GradientTexture2D).fill_from = Vector2(0.5, 0.42)
	(glow.texture as GradientTexture2D).fill_to = Vector2(1.0, 0.42)
	glow.modulate.a = 0.75
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(glow)
	_add_figures(winner)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 6)
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 34)
	add_child(column)
	column.add_child(_text("Title", "THE HUNTER WINS" if winner == RoleConfig.Role.HUNTER else "THE RUNNERS WIN", 60, color.lightened(0.25)))
	if bool(result.playing):
		var won := bool(result.won)
		column.add_child(_text("Outcome", "Victory" if won else "Defeat", 30, WIN_COLOR if won else LOSS_COLOR))
	var space := Control.new()
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(space)
	column.add_child(_text("Winners", _winner_names(winner), 24, Color(0.95, 0.96, 0.98)))
	column.add_child(_text("Time", "Match time %s" % GameManager.match_elapsed_clock(), 17, LOSS_COLOR))
	if bool(result.counted):
		_add_progress(column, result)

	var can_return := not NetworkManager.is_online() or GameManager.is_host()
	_return_button = Button.new()
	_return_button.name = "ReturnToLobby"
	_return_button.text = "Back to the lobby" if can_return else "Leave the match"
	_return_button.focus_mode = Control.FOCUS_NONE
	_return_button.custom_minimum_size = Vector2(260.0, 50.0)
	_return_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_return_button.add_theme_font_size_override("font_size", 20)
	SkinScreen._style_button(_return_button, WIN_COLOR)
	_return_button.pressed.connect(func() -> void:
		SoundManager.play_ui()
		_return_button.disabled = true
		if can_return:
			GameManager.reset_match()
		else:
			NetworkManager.leave()
	)
	column.add_child(_return_button)
	_countdown = _text("Countdown", "", 15, LOSS_COLOR)
	column.add_child(_countdown)
	_process(0.0)

	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, APPEAR_SECONDS)


func _process(_delta: float) -> void:
	if _countdown == null:
		return
	_countdown.visible = NetworkManager.is_online()
	_countdown.text = "Everybody returns to the lobby in %d s" % ceili(GameManager.result_left)


## Up to three winners side by side, the local player in the middle.
func _add_figures(winner: int) -> void:
	var ids: Array[int] = []
	for id: int in GameManager.players:
		if int(GameManager.players[id].get("role", RoleConfig.Role.RUNNER)) == winner:
			ids.append(id)
	var own := GameManager.local_peer_id()
	if ids.has(own):
		ids.erase(own)
		ids.push_front(own)
	var places := [0.5, 0.24, 0.76]
	for i in range(mini(ids.size(), places.size()) - 1, -1, -1):
		var stage := ModelStage.new()
		var half := 0.24 if i == 0 else 0.17
		stage.anchor_left = places[i] - half
		stage.anchor_right = places[i] + half
		stage.anchor_top = 0.15 if i == 0 else 0.24
		stage.anchor_bottom = 0.8 if i == 0 else 0.76
		stage.yaw = [0.25, 0.6, -0.4][i]
		stage.zoom = 1.1
		stage.blend(Vector4(0.12, 0.05, 0.12, 0.3))
		add_child(stage)
		stage.show_unit(winner, GameManager.skin_of(ids[i], winner))
		if i > 0:
			stage.set_shade(0.65)


func _winner_names(winner: int) -> String:
	var names := PackedStringArray()
	for entry: Dictionary in GameManager.players.values():
		if int(entry.get("role", RoleConfig.Role.RUNNER)) == winner:
			names.append(str(entry.get("name", "Player")))
	return ", ".join(names)


## The skin this win unlocked or counted for.
func _add_progress(column: VBoxContainer, result: Dictionary) -> void:
	var goal := int(result.goal)
	if goal == SkinProgress.NONE:
		return
	var role := int(result.role)
	var skin := "Level %d: %s" % [SkinProgress.level_of(goal), ModelPictures.skin_name(goal, role)]
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	column.add_child(row)
	var picture := TextureRect.new()
	picture.texture = ModelPictures.portrait(goal, role)
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = Vector2(64.0, 64.0)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(picture)
	var unlocked := int(result.unlocked) != SkinProgress.NONE
	if not unlocked:
		picture.modulate = Color(0.45, 0.47, 0.52)
	var text := _text("SkinProgress", "New skin unlocked!\n%s" % skin if unlocked else "%s\n%s" % [
		skin, SettingsManager.progress.hint(role, goal)], 18, WIN_COLOR if unlocked else LOSS_COLOR)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(text)


static func _text(node_name: String, text: String, font_size: int, color: Color) -> Label:
	var label := RoleSide._label(text, font_size, color, HORIZONTAL_ALIGNMENT_CENTER)
	label.name = node_name
	return label

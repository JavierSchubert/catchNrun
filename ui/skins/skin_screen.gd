class_name SkinScreen
extends Control
## Full-screen skin selection (docs/ui_audio.README.md, Skins): one tab per role, a switch between
## the light and the dark skins, five levels as large cards and the figure turning in 3D. Locked
## skins say what to do for them (SkinProgress); clicking one only shows it. Opened from the start menu, the role
## selection and the sandbox controls; the choice is remembered on this computer
## (SettingsManager.skins) and goes into the roster through GameManager.set_skin.

## Above the god-mode panel (100), like the scenario picker.
const LAYER := 120
const LAYER_NAME := "SkinScreenLayer"
const ACCENT := Color(0.95, 0.82, 0.35)
const RUNNER_ACCENT := Color(0.31, 0.85, 0.95)
const HUNTER_ACCENT := Color(0.95, 0.3, 0.3)
const DARK_ACCENT := Color(0.86, 0.33, 0.4)
const CARD_SIZE := Vector2(150.0, 178.0)
const STAGE_SIZE := Vector2(340.0, 380.0)
const TURN_SPEED := 0.6

var role := RoleConfig.Role.RUNNER

var _tabs := {}
var _cards: Array[Button] = []
var _card_box: HFlowContainer
var _name_label: Label
var _hint_label: Label
var _stage: ModelStage
var _versions: Array[Button] = []
## The cards show the dark skins.
var _dark := false
## A locked skin the player looks at; NONE = the worn one is shown.
var _preview := SkinProgress.NONE


## Opens the screen on a layer of its own under `host`; it frees itself when it is closed.
static func open_over(host: Node, start_role := RoleConfig.Role.RUNNER) -> SkinScreen:
	var layer := CanvasLayer.new()
	layer.name = LAYER_NAME
	layer.layer = LAYER
	host.add_child(layer)
	var screen := SkinScreen.new()
	screen.role = start_role
	screen.tree_exiting.connect(layer.queue_free, CONNECT_ONE_SHOT)
	layer.add_child(screen)
	return screen


func _ready() -> void:
	name = "SkinScreen"
	## The god-mode panel steps aside while a screen of this group is open.
	add_to_group(SandboxScenarioPicker.GROUP)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.65)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(Color(0.07, 0.08, 0.1, 0.98), Color(ACCENT, 0.7), 14, 18.0))
	centre.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)

	var title := _label("Choose your skins", 26, ACCENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)

	var tabs := HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs.add_theme_constant_override("separation", 10)
	column.add_child(tabs)
	for tab_role: RoleConfig.Role in [RoleConfig.Role.RUNNER, RoleConfig.Role.HUNTER]:
		var tab := Button.new()
		tab.name = "%sTab" % _role_name(tab_role)
		tab.text = _role_name(tab_role)
		tab.toggle_mode = true
		tab.focus_mode = Control.FOCUS_NONE
		tab.custom_minimum_size = Vector2(170.0, 40.0)
		tab.pressed.connect(func() -> void:
			SoundManager.play_ui()
			show_role(tab_role)
		)
		_style_button(tab, HUNTER_ACCENT if tab_role == RoleConfig.Role.HUNTER else RUNNER_ACCENT)
		tabs.add_child(tab)
		_tabs[tab_role] = tab

	var versions := HBoxContainer.new()
	versions.alignment = BoxContainer.ALIGNMENT_CENTER
	versions.add_theme_constant_override("separation", 0)
	column.add_child(versions)
	for dark: bool in [false, true]:
		var version := Button.new()
		version.name = "DarkSkins" if dark else "LightSkins"
		version.text = "Dark skins" if dark else "Light skins"
		version.toggle_mode = true
		version.focus_mode = Control.FOCUS_NONE
		version.custom_minimum_size = Vector2(140.0, 34.0)
		version.pressed.connect(func() -> void:
			SoundManager.play_ui()
			show_version(dark)
		)
		_style_button(version, DARK_ACCENT if dark else ACCENT)
		versions.add_child(version)
		_versions.append(version)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	column.add_child(body)
	body.add_child(_build_stage())
	_card_box = HFlowContainer.new()
	_card_box.custom_minimum_size = Vector2(CARD_SIZE.x * 3.0 + 24.0, 0.0)
	_card_box.add_theme_constant_override("h_separation", 12)
	_card_box.add_theme_constant_override("v_separation", 12)
	_card_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	body.add_child(_card_box)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(footer)
	var done := Button.new()
	done.name = "Done"
	done.text = "Done"
	done.focus_mode = Control.FOCUS_NONE
	done.custom_minimum_size = Vector2(150.0, 40.0)
	_style_button(done, ACCENT)
	done.pressed.connect(close)
	footer.add_child(done)

	show_role(role)


func close() -> void:
	SoundManager.play_ui()
	queue_free()


func show_role(p_role: RoleConfig.Role) -> void:
	role = p_role
	_dark = SkinProgress.is_dark(worn())
	_preview = SkinProgress.NONE
	for tab_role: int in _tabs:
		(_tabs[tab_role] as Button).set_pressed_no_signal(tab_role == role)
	_fill_cards()


func show_version(dark: bool) -> void:
	_dark = dark
	_preview = SkinProgress.NONE
	_fill_cards()


func _fill_cards() -> void:
	for i in _versions.size():
		_versions[i].set_pressed_no_signal((i == 1) == _dark)
	for card_button in _cards:
		card_button.queue_free()
	_cards.clear()
	for model in SkinProgress.MODELS:
		_cards.append(_build_card(SkinProgress.look_of(model, _dark)))
		_card_box.add_child(_cards[model])
	_refresh()


## Puts the look on. In the sandbox also a locked one, just to try it; elsewhere it is only shown.
func choose(look: int) -> void:
	SoundManager.play_ui()
	GameManager.set_skin(role, look)
	_preview = SkinProgress.NONE if worn() == look else look
	_refresh()


## Card of a level (0-4) in the version that is open.
func card(model: int) -> Button:
	return _cards[model]


## In the sandbox the figure can wear a skin that is not unlocked and so not remembered.
func worn() -> int:
	if GameManager.sandbox_mode:
		return GameManager.skin_of(GameManager.SANDBOX_HUNTER_ID if role == RoleConfig.Role.HUNTER else GameManager.SANDBOX_RUNNER_ID, role)
	return SettingsManager.skin_for(role)


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()


func _refresh() -> void:
	var chosen := worn()
	var shown := _preview if _preview != SkinProgress.NONE else chosen
	for index in _cards.size():
		var look := SkinProgress.look_of(index, _dark)
		var on := look == chosen
		var border := _accent() if on else (Color(0.75, 0.78, 0.82) if look == shown else Color(0.3, 0.35, 0.4))
		var style := _box(Color(0.11, 0.13, 0.16) if not on else _accent().darkened(0.75), border, 10, 8.0, 3 if on else 1)
		var hover := style.duplicate() as StyleBoxFlat
		hover.border_color = _accent()
		_cards[index].add_theme_stylebox_override("normal", style)
		_cards[index].add_theme_stylebox_override("hover", hover)
		_cards[index].add_theme_stylebox_override("pressed", hover)
	var unlocked := SettingsManager.progress.is_unlocked(role, shown)
	_name_label.text = "Level %d: %s" % [SkinProgress.level_of(shown), ModelPictures.skin_name(shown, role)]
	_name_label.add_theme_color_override("font_color", _accent())
	_hint_label.text = "Unlocked" if unlocked else SettingsManager.progress.hint(role, shown)
	if GameManager.sandbox_mode and not unlocked:
		_hint_label.text = "Sandbox try-on. " + _hint_label.text
	_stage.show_unit(role, shown)


func _build_card(index: int) -> Button:
	var progress := SettingsManager.progress
	var unlocked := progress.is_unlocked(role, index)
	var button := Button.new()
	button.name = "Skin%d" % SkinProgress.level_of(index)
	button.tooltip_text = progress.hint(role, index)
	button.custom_minimum_size = CARD_SIZE
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(choose.bind(index))
	var picture := TextureRect.new()
	picture.texture = ModelPictures.portrait(index, role)
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	picture.offset_bottom = -32.0
	if not unlocked:
		picture.modulate = Color(0.32, 0.34, 0.4)
	button.add_child(picture)
	if not unlocked:
		button.add_child(_build_lock(index))
	var caption := _label("%d  %s" % [SkinProgress.level_of(index), ModelPictures.skin_name(SkinProgress.model_of(index), role)], 16,
		Color(0.92, 0.94, 0.97) if unlocked else Color(0.6, 0.63, 0.68))
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	caption.offset_top = -32.0
	caption.offset_bottom = -6.0
	button.add_child(caption)
	return button


## Wins so far, across the darkened picture.
func _build_lock(look: int) -> Control:
	var progress := SettingsManager.progress
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
	box.offset_bottom = -32.0
	var text := _label("Locked", 17, Color(0.95, 0.96, 0.98))
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(text)
	if SkinProgress.is_dark(look) and not progress.dark_open(role):
		return box
	var wins := _label("%d / %d wins" % [progress.wins_for(role, look), progress.wins_needed(look)], 15, _accent())
	wins.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(wins)
	return box


## The turning figure with its name and what is missing for it.
func _build_stage() -> Control:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", _box(Color(0.04, 0.045, 0.06), Color(0.3, 0.35, 0.4), 10, 6.0, 1))
	var column := VBoxContainer.new()
	frame.add_child(column)
	_stage = ModelStage.new()
	_stage.custom_minimum_size = STAGE_SIZE
	_stage.turn_speed = TURN_SPEED
	column.add_child(_stage)
	_name_label = _label("", 20, ACCENT)
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_name_label)
	_hint_label = _label("", 15, Color(0.75, 0.79, 0.84))
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_hint_label)
	return frame


func _accent() -> Color:
	return HUNTER_ACCENT if role == RoleConfig.Role.HUNTER else RUNNER_ACCENT


static func _style_button(button: Button, accent: Color) -> void:
	button.add_theme_stylebox_override("normal", _box(Color(0.11, 0.13, 0.16), Color(accent, 0.45), 8, 6.0, 1))
	button.add_theme_stylebox_override("hover", _box(Color(0.15, 0.17, 0.21), accent, 8, 6.0, 1))
	for state in ["pressed", "hover_pressed"]:
		button.add_theme_stylebox_override(state, _box(accent.darkened(0.7), accent, 8, 6.0))


static func _role_name(p_role: int) -> String:
	return "Hunter" if p_role == RoleConfig.Role.HUNTER else "Runner"


static func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


static func _box(fill: Color, border: Color, corner: int, margin: float, width := 2) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(corner)
	style.set_content_margin_all(margin)
	return style

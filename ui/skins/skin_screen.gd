class_name SkinScreen
extends Control
## Full-screen skin selection (docs/ui_audio.README.md, Skins): one tab per role, the five looks
## as large cards and the chosen model turning in 3D. Opened from the start menu, the role
## selection and the sandbox controls; the choice is remembered on this computer
## (SettingsManager.skins) and goes into the roster through GameManager.set_skin.

## Above the god-mode panel (100), like the scenario picker.
const LAYER := 120
const LAYER_NAME := "SkinScreenLayer"
const ACCENT := Color(0.95, 0.82, 0.35)
const RUNNER_ACCENT := Color(0.31, 0.85, 0.95)
const HUNTER_ACCENT := Color(0.95, 0.3, 0.3)
const CARD_SIZE := Vector2(150.0, 178.0)
const STAGE_SIZE := Vector2(340.0, 380.0)
const TURN_SPEED := 0.6

var role := RoleConfig.Role.RUNNER

var _tabs := {}
var _cards: Array[Button] = []
var _card_box: HFlowContainer
var _name_label: Label
var _stage: SubViewport
var _camera: Camera3D
var _model: ModelView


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
	for tab_role: int in _tabs:
		(_tabs[tab_role] as Button).set_pressed_no_signal(tab_role == role)
	for card in _cards:
		card.queue_free()
	_cards.clear()
	for index in GameManager.SPRITE_COUNT:
		_cards.append(_build_card(index))
		_card_box.add_child(_cards[index])
	_refresh()


func choose(index: int) -> void:
	SoundManager.play_ui()
	GameManager.set_skin(role, index)
	_refresh()


func card(index: int) -> Button:
	return _cards[index]


func _process(delta: float) -> void:
	if _model != null:
		_model.rotation.y += TURN_SPEED * delta


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()


func _refresh() -> void:
	var chosen := SettingsManager.skin_for(role)
	for index in _cards.size():
		var on := index == chosen
		var border := _accent() if on else Color(0.3, 0.35, 0.4)
		var style := _box(Color(0.11, 0.13, 0.16) if not on else _accent().darkened(0.75), border, 10, 8.0, 3 if on else 1)
		var hover := style.duplicate() as StyleBoxFlat
		hover.border_color = _accent()
		_cards[index].add_theme_stylebox_override("normal", style)
		_cards[index].add_theme_stylebox_override("hover", hover)
		_cards[index].add_theme_stylebox_override("pressed", hover)
	_name_label.text = "%s: %s" % [_role_name(role), ModelPictures.skin_name(chosen, role)]
	_name_label.add_theme_color_override("font_color", _accent())
	_show_model(chosen)


func _build_card(index: int) -> Button:
	var button := Button.new()
	button.name = "Skin%d" % (index + 1)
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
	button.add_child(picture)
	var caption := _label(ModelPictures.skin_name(index, role), 16, Color(0.92, 0.94, 0.97))
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	caption.offset_top = -32.0
	caption.offset_bottom = -6.0
	button.add_child(caption)
	return button


## The turning model. Without a screen (tests, servers) only its frame.
func _build_stage() -> Control:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", _box(Color(0.04, 0.045, 0.06), Color(0.3, 0.35, 0.4), 10, 6.0, 1))
	var column := VBoxContainer.new()
	frame.add_child(column)
	var container := SubViewportContainer.new()
	container.custom_minimum_size = STAGE_SIZE
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(container)
	_name_label = _label("", 20, ACCENT)
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_name_label)
	if DisplayServer.get_name() == "headless":
		return frame
	_stage = SubViewport.new()
	_stage.own_world_3d = true
	_stage.transparent_bg = true
	_stage.msaa_3d = Viewport.MSAA_4X
	container.add_child(_stage)
	MatchView3D.add_light(_stage)
	for world: WorldEnvironment in _stage.find_children("*", "WorldEnvironment", true, false):
		world.environment.background_mode = Environment.BG_CLEAR_COLOR
		world.environment.ambient_light_energy = 1.15
	_camera = Camera3D.new()
	_camera.fov = 24.0
	_stage.add_child(_camera)
	return frame


func _show_model(index: int) -> void:
	if _stage == null:
		return
	var names := UnitModel.HUNTERS if role == RoleConfig.Role.HUNTER else UnitModel.RUNNERS
	if _model != null and _model.model == names[index]:
		return
	var turn := _model.rotation.y if _model != null else 0.4
	if _model != null:
		_model.free()
	_model = ModelView.create(names[index])
	_model.rotation.y = turn
	_stage.add_child(_model)
	_model.play(&"idle")
	var box := _model.box()
	var middle := box.get_center() * Vector3(0.0, 1.0, 0.0)
	var reach := maxf(box.size.y, Vector2(box.size.x, box.size.z).length()) * 1.12
	var distance := reach * 0.5 / tan(deg_to_rad(_camera.fov * 0.5))
	_camera.position = middle + Vector3(0.0, 0.28, 1.0).normalized() * distance
	_camera.look_at(middle)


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

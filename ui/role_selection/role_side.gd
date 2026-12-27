class_name RoleSide
extends Button
## One half of the role selection: the whole area is the button that puts the local player on this
## side. The figure stands at the outer edge of the screen and melts into the panel; heading,
## players and the skin button are on the inner side.

signal skins_wanted
## Offline test players only: put `peer_id` on the other side.
signal swap_wanted(peer_id: int)

const RUNNER_ACCENT := Color(0.31, 0.85, 0.95)
const HUNTER_ACCENT := Color(0.98, 0.33, 0.3)
const TEXT_WIDTH := 290.0
const TAGLINES := {
	RoleConfig.Role.RUNNER: "Build a base, mine crystals\nand hold out together.",
	RoleConfig.Role.HUNTER: "Alone against all: break\ntheir walls and catch everyone.",
}

var role := RoleConfig.Role.RUNNER
var stage: ModelStage

var _selected := false
var _inside := false
var _call: Label
var _names: VBoxContainer
var _glow: TextureRect


func setup(p_role: RoleConfig.Role) -> void:
	role = p_role
	var hunter := role == RoleConfig.Role.HUNTER
	name = "HunterSide" if hunter else "RunnerSide"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	focus_mode = Control.FOCUS_NONE
	clip_contents = true
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(_set_inside.bind(true))
	mouse_exited.connect(_set_inside.bind(false))

	_glow = TextureRect.new()
	_glow.texture = _glow_texture(accent(), hunter)
	_glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 3)
	add_child(_glow)

	stage = ModelStage.new()
	stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	stage.anchor_left = 0.2 if hunter else 0.0
	stage.anchor_right = 1.0 if hunter else 0.8
	stage.yaw = -0.5 if hunter else 0.5
	stage.zoom = 1.45 if hunter else 1.1
	stage.look_height = 0.6 if hunter else 0.5
	stage.blend(Vector4(0.5 if hunter else 0.08, 0.12, 0.08 if hunter else 0.5, 0.4))
	add_child(stage)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 8)
	column.set_anchors_preset(Control.PRESET_LEFT_WIDE if hunter else Control.PRESET_RIGHT_WIDE)
	column.offset_left = 26.0 if hunter else -26.0 - TEXT_WIDTH
	column.offset_right = 26.0 + TEXT_WIDTH if hunter else -26.0
	column.offset_top = 26.0
	column.offset_bottom = -24.0
	add_child(column)
	var side := HORIZONTAL_ALIGNMENT_LEFT if hunter else HORIZONTAL_ALIGNMENT_RIGHT
	column.add_child(_label("HUNTER" if hunter else "RUNNERS", 46, accent().lightened(0.25), side))
	column.add_child(_label(TAGLINES[role], 17, Color(0.82, 0.85, 0.9), side))
	_call = _label("", 18, accent(), side)
	column.add_child(_call)
	_names = VBoxContainer.new()
	_names.name = "Names"
	_names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_names.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_names.add_theme_constant_override("separation", 6)
	column.add_child(_names)
	var skins := Button.new()
	skins.name = "Skins"
	skins.text = "Change skin"
	skins.focus_mode = Control.FOCUS_NONE
	skins.custom_minimum_size = Vector2(170.0, 40.0)
	skins.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if hunter else Control.SIZE_SHRINK_END
	SkinScreen._style_button(skins, accent())
	skins.pressed.connect(skins_wanted.emit)
	column.add_child(skins)
	_refresh()


func accent() -> Color:
	return HUNTER_ACCENT if role == RoleConfig.Role.HUNTER else RUNNER_ACCENT


## `look`: the local player's skin for this side. `other_chosen`: the player stands on the other side.
func show_state(look: int, selected: bool, other_chosen: bool) -> void:
	_selected = selected
	stage.show_unit(role, look)
	stage.set_shade(0.4 if other_chosen else 1.0)
	_refresh()


func clear_players() -> void:
	for row in _names.get_children():
		row.free()


func add_player(peer_id: int, player_name: String, look: int, movable: bool) -> void:
	var hunter := role == RoleConfig.Role.HUNTER
	var row := HBoxContainer.new()
	row.name = "Player_%d" % peer_id
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_BEGIN if hunter else BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 8)
	var picture := TextureRect.new()
	picture.texture = ModelPictures.portrait(look, role)
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = Vector2(42.0, 42.0)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var text := _label(player_name, 19, Color(0.95, 0.96, 0.98), HORIZONTAL_ALIGNMENT_LEFT)
	text.name = "PlayerName"
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var width := text.get_theme_default_font().get_string_size(player_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x + 8.0
	text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	text.custom_minimum_size.x = minf(width, 170.0 if movable else 230.0)
	var parts: Array[Control] = [picture, text]
	if movable:
		var swap := Button.new()
		swap.name = "Swap"
		swap.text = "Swap"
		swap.focus_mode = Control.FOCUS_NONE
		SkinScreen._style_button(swap, accent())
		swap.pressed.connect(swap_wanted.emit.bind(peer_id))
		parts.append(swap)
	if not hunter:
		parts.reverse()
	for part in parts:
		row.add_child(part)
	_names.add_child(row)


func player_names() -> PackedStringArray:
	var result := PackedStringArray()
	for row in _names.get_children():
		result.append((row.get_node("PlayerName") as Label).text)
	return result


func _set_inside(inside: bool) -> void:
	_inside = inside
	_refresh()


func _refresh() -> void:
	_call.text = "You play here" if _selected else "Click to join"
	_glow.modulate.a = 1.0 if _selected else (0.8 if _inside else 0.5)
	var border := accent() if _selected else Color(accent(), 0.7 if _inside else 0.25)
	var style := SkinScreen._box(Color(0.045, 0.055, 0.075), border, 16, 0.0, 3)
	for state in ["normal", "hover", "pressed"]:
		add_theme_stylebox_override(state, style)


## Light behind the figure that runs out towards the middle of the screen.
static func _glow_texture(color: Color, from_right: bool) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	gradient.colors = PackedColorArray([Color(color.darkened(0.35), 0.75), Color(color.darkened(0.6), 0.4), Color(color, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.65 if from_right else 0.35, 0.55)
	texture.fill_to = Vector2(0.65 if from_right else 0.35, 0.55) + Vector2(-0.65 if from_right else 0.65, 0.0)
	texture.width = 256
	texture.height = 256
	return texture


static func _label(text: String, font_size: int, color: Color, side: HorizontalAlignment) -> Label:
	var label := SkinScreen._label(text, font_size, color)
	label.horizontal_alignment = side
	label.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.85))
	label.add_theme_constant_override("outline_size", 6)
	return label

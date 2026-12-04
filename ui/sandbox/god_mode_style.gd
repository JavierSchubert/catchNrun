class_name GodModeStyle
extends RefCounted
## The look of the god-mode panel (docs/ui_audio.README.md §6): one palette, one Theme for
## everything inside the panel, and the line icons.
##
## Icons are the SVG files in ICON_DIR: scenes show them as they are, icon() recolours one and
## rasterises it (Image.load_svg_from_string) at the size it is used — crisp at every size,
## every icon the same stroke weight. Cached per (name, colour, size).

# --- Palette -------------------------------------------------------------------------------

const BG := Color("16191ef7")
const BORDER := Color("2c313a")
const CARD := Color("1b1f25")
const CARD_BORDER := Color("262b33")
const ROW_LINE := Color("22262d")
const INPUT := Color("14171b")
const BUTTON := Color("232831")
const BUTTON_HOVER := Color("2b313c")
const BUTTON_BORDER := Color("323843")
const PRIMARY := Color("2b4a6e")
const PRIMARY_HOVER := Color("33598a")
const PRIMARY_BORDER := Color("3c6694")
const TAB_ON := Color("203650")
const TAB_ON_TEXT := Color("e6f1ff")
const TEXT := Color("e6e8eb")
const MUTED := Color("9aa3ae")
const HINT := Color("8a93a0")
const AMBER := Color("f0a63a")
const AMBER_BG := Color("3a2a12")
const GREEN := Color("7fd18b")
const FIELD_ICON := Color("9fb0c4")
const FOCUS := Color("5aa9ff")

## Category accents (header icons).
const RED := Color("ff8a6b")
const PINK := Color("ff6b8a")
const VIOLET := Color("c79bff")
const SKY := Color("8cc4ff")
const MINT := Color("6ee0c0")
const GOLD := Color("ffd166")
const LIME := Color("9fe870")

# --- Icons ---------------------------------------------------------------------------------

## The line icons are the SVG files in ICON_DIR (white 2 px strokes on a 24×24 grid; their path
## data and the script that renders them: ICON_DIR/render_icons.py). icon() recolours one.
const ICON_DIR := "res://assets/sprites/icons/god_mode"
## The stroke every icon file is drawn with; icon() replaces it with the colour asked for.
const ICON_STROKE := "stroke=\"#ffffff\""

## Field-name keyword -> icon. First match wins, so specific keys come before general ones
## ("crystals_per_damage" is economy, not damage; "hp_regen" is regen, not hp).
const FIELD_ICON_KEYS := [
	["crystal", "crystal"],
	["cost", "crystal"],
	["bounty", "crystal"],
	["price", "crystal"],
	["income", "crystal"],
	["refund", "crystal"],
	["mine_output", "crystal"],
	["crit", "star"],
	["lifesteal", "drop"],
	["regen", "plus"],
	["heal", "plus"],
	["attack_speed", "zap"],
	["attack_interval", "zap"],
	["speed", "speed"],
	["vision", "eye"],
	["acquisition", "eye"],
	## Before "range": "ranged_damage" is damage.
	["damage", "sword"],
	["range", "target"],
	["radius", "body"],
	["defense", "shield"],
	["armor", "shield"],
	["shield", "shield"],
	["health", "heart"],
	["hp", "heart"],
	["growth", "trend"],
	["multiplier", "trend"],
	["seconds", "clock"],
	["build", "clock"],
	["interval", "clock"],
	["delay", "clock"],
	["duration", "clock"],
	["cooldown", "clock"],
	["level", "level"],
]

## Category id (SandboxBalanceLayout.CATEGORIES) -> [icon, colour].
const CATEGORY_LOOK := {
	"health": ["heart", PINK],
	"combat": ["sword", RED],
	"movement": ["speed", MINT],
	"defense": ["shield", GOLD],
	"healing": ["plus", MINT],
	"growth": ["trend", LIME],
	"economy": ["crystal", VIOLET],
	"cost": ["crystal", VIOLET],
	"build": ["clock", SKY],
	"general": ["grid", MUTED],
}

static var _icon_cache: Dictionary = {}
static var _svg_cache: Dictionary = {}
static var _theme: Theme = null
static var _bold: FontVariation = null


## Line icon `name` in `color`, `px` pixels. TextureRects (icon_rect) get it rasterised at
## 2× for a crisp downscale; Buttons, LineEdits and Trees draw an icon at its own size, so
## they take `oversample` 1 — or cap it, as the theme does for Button (icon_max_width).
## Null when ICON_DIR has no `name`.svg.
static func icon(name: String, color := TEXT, px := 16, oversample := 2.0) -> Texture2D:
	var key := "%s|%s|%d|%.1f" % [name, color.to_html(), px, oversample]
	if _icon_cache.has(key):
		return _icon_cache[key] as Texture2D
	var source := icon_svg(name)
	if source.is_empty():
		return null
	var svg := source.replace(ICON_STROKE, "stroke=\"#%s\"" % color.to_html(false))
	var image := Image.new()
	if image.load_svg_from_string(svg, px * oversample / 24.0) != OK:
		return null
	var texture := ImageTexture.create_from_image(image)
	_icon_cache[key] = texture
	return texture


## Swaps the icon files a scene shows (DPITextures from ICON_DIR, tinted with modulate) for
## icon() textures in the same colour, so a panel laid out in a scene draws its icons exactly
## like one built in code: TextureRects at their minimum size (2× oversampled), Buttons at
## 15 px (tint: the node's icon_normal_color override, else white).
static func use_runtime_icons(root: Node) -> void:
	for node in root.find_children("*", "TextureRect", true, false):
		var rect := node as TextureRect
		var name := _icon_file_name(rect.texture)
		if name.is_empty():
			continue
		var tint := rect.modulate * rect.self_modulate
		rect.texture = icon(name, tint, int(rect.custom_minimum_size.x))
		rect.modulate = Color.WHITE
		rect.self_modulate = Color.WHITE
	for node in root.find_children("*", "Button", true, false):
		var button := node as Button
		var name := _icon_file_name(button.icon)
		if name.is_empty():
			continue
		var tint := Color.WHITE
		if button.has_theme_color_override("icon_normal_color"):
			tint = button.get_theme_color("icon_normal_color")
			button.remove_theme_color_override("icon_normal_color")
			button.remove_theme_color_override("icon_hover_color")
		button.icon = icon(name, tint, 15)


## "sword" for res://.../god_mode/sword.svg; "" for any other texture.
static func _icon_file_name(texture: Texture2D) -> String:
	if texture == null or not texture.resource_path.begins_with(ICON_DIR + "/"):
		return ""
	return texture.resource_path.get_file().get_basename()


## The SVG text of icon `name` ("" when there is none), read once. The files are imported as
## DPITexture (importer "svg"), which keeps the SVG source — so this works in exported builds
## too, where the raw .svg file is not shipped.
static func icon_svg(name: String) -> String:
	if _svg_cache.has(name):
		return str(_svg_cache[name])
	var path := "%s/%s.svg" % [ICON_DIR, name]
	var texture := load(path) as DPITexture if ResourceLoader.exists(path) else null
	var text := texture.get_source() if texture != null else ""
	_svg_cache[name] = text
	return text


## Icon name for a balance field, from its name (FIELD_ICON_KEYS). "" when nothing fits.
static func field_icon_name(field_name: String) -> String:
	var lower := field_name.to_lower()
	var tokens := lower.split("_")
	for pair in FIELD_ICON_KEYS:
		var key := str(pair[0])
		## "hp" as a word only: "shop", "graphics" are not health.
		var hit := tokens.has(key) if key == "hp" else lower.contains(key)
		if hit:
			return str(pair[1])
	return ""


## [icon, colour] of a category (SandboxBalanceLayout.categories_of entry).
static func category_look(category: Dictionary) -> Array:
	var id := str(category.get("id", ""))
	if CATEGORY_LOOK.has(id):
		return CATEGORY_LOOK[id]
	## A per-level table: its field's icon, coloured like the matching category.
	var name := field_icon_name(id)
	for look in CATEGORY_LOOK.values():
		if str(look[0]) == name:
			return look
	return ["trend", LIME]


# --- Boxes ---------------------------------------------------------------------------------

static func box(bg: Color, border := Color(0, 0, 0, 0), radius := 6, pad_x := 8.0, pad_y := 4.0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(1 if border.a > 0.0 else 0)
	style.set_corner_radius_all(radius)
	style.content_margin_left = pad_x
	style.content_margin_right = pad_x
	style.content_margin_top = pad_y
	style.content_margin_bottom = pad_y
	style.anti_aliasing = true
	return style


static func panel_box() -> StyleBoxFlat:
	var style := box(BG, BORDER, 10, 12.0, 10.0)
	style.shadow_color = Color(0, 0, 0, 0.45)
	style.shadow_size = 12
	return style


static func card_box() -> StyleBoxFlat:
	return box(CARD, CARD_BORDER, 8, 10.0, 4.0)


static func input_box(changed := false) -> StyleBoxFlat:
	return box(INPUT, AMBER if changed else BORDER, 6, 8.0, 4.0)


static func pill_box(bg: Color, border := Color(0, 0, 0, 0)) -> StyleBoxFlat:
	return box(bg, border, 999, 8.0, 1.0)


## A thin line above a row (the separators between field rows).
static func row_line_box() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0)
	style.border_color = ROW_LINE
	style.border_width_top = 1
	style.content_margin_top = 4
	style.content_margin_bottom = 3
	return style


## The default font, emboldened (titles, category headers, tabs). No base_font: a
## FontVariation without one uses the theme's default font, and it saves into a .tres
## without embedding a whole font.
static func bold_font() -> Font:
	if _bold == null:
		_bold = FontVariation.new()
		_bold.variation_embolden = 0.6
	return _bold


# --- Buttons -------------------------------------------------------------------------------

## Secondary button (Heal, Destroy, Reset ...): the theme default.
static func secondary(button: Button) -> Button:
	return button


## Primary button (Save to .tres, Apply & Restart).
static func primary(button: Button) -> Button:
	button.add_theme_stylebox_override("normal", box(PRIMARY, PRIMARY_BORDER, 6, 10.0, 5.0))
	button.add_theme_stylebox_override("hover", box(PRIMARY_HOVER, PRIMARY_BORDER, 6, 10.0, 5.0))
	button.add_theme_stylebox_override("pressed", box(PRIMARY_HOVER, FOCUS, 6, 10.0, 5.0))
	button.add_theme_color_override("font_color", TAB_ON_TEXT)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	return button


## Tab button: transparent, selected = blue pill.
static func tab(button: Button) -> Button:
	var off := box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 7, 6.0, 6.0)
	var on := box(TAB_ON, PRIMARY_BORDER, 7, 6.0, 6.0)
	button.add_theme_stylebox_override("normal", off)
	button.add_theme_stylebox_override("hover", box(Color(1, 1, 1, 0.04), Color(0, 0, 0, 0), 7, 6.0, 6.0))
	button.add_theme_stylebox_override("pressed", on)
	button.add_theme_stylebox_override("hover_pressed", on)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_color_override("font_color", MUTED)
	button.add_theme_color_override("font_hover_color", TEXT)
	button.add_theme_color_override("font_pressed_color", TAB_ON_TEXT)
	button.add_theme_color_override("font_hover_pressed_color", TAB_ON_TEXT)
	button.add_theme_color_override("icon_normal_color", MUTED)
	button.add_theme_color_override("icon_pressed_color", TAB_ON_TEXT)
	button.add_theme_color_override("icon_hover_pressed_color", TAB_ON_TEXT)
	button.add_theme_font_override("font", bold_font())
	button.add_theme_constant_override("icon_max_width", 15)
	return button


## Small pill label ("Free play", "1 changed").
static func chip(text: String, fg: Color, bg: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 11)
	label.add_theme_color_override("font_color", fg)
	label.add_theme_stylebox_override("normal", pill_box(bg))
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return label


static func icon_rect(texture: Texture2D, px := 16) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = texture
	rect.custom_minimum_size = Vector2(px, px)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


# --- Theme ---------------------------------------------------------------------------------

## The theme file the panel scene (game/sandbox/god_mode_panel.tscn) and the game use. Edit it
## in the Godot Inspector; build_theme() regenerates it from this file's palette.
const THEME_PATH := "res://ui/sandbox/god_mode_theme.tres"


## Theme for everything inside the god-mode panel: buttons, fields, check boxes, lists.
## The saved THEME_PATH when there is one, else built from code.
static func theme() -> Theme:
	if _theme != null:
		return _theme
	if ResourceLoader.exists(THEME_PATH):
		_theme = load(THEME_PATH) as Theme
	if _theme == null:
		_theme = build_theme()
	return _theme


## Builds the theme from the palette. Run save_theme() to write it to THEME_PATH (this
## overwrites edits made in the Inspector).
##
## Besides the defaults per control type it holds the type variations the panel scene uses
## (theme_type_variation): GodModePanel, GodModeCard, GodModeTabStrip, GodModeTab,
## GodModePrimary, GodModeToggle, GodModeFoldHeader, GodModeTitle, GodModeFoldTitle,
## GodModeChip, GodModeBadge, GodModeHint.
static func build_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 13
	t.set_color("font_color", "Label", TEXT)

	var normal := box(BUTTON, BUTTON_BORDER, 6, 10.0, 5.0)
	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", box(BUTTON_HOVER, BUTTON_BORDER, 6, 10.0, 5.0))
	t.set_stylebox("pressed", "Button", box(TAB_ON, PRIMARY_BORDER, 6, 10.0, 5.0))
	t.set_stylebox("hover_pressed", "Button", box(TAB_ON, PRIMARY_BORDER, 6, 10.0, 5.0))
	t.set_stylebox("disabled", "Button", box(Color(BUTTON, 0.5), Color(BUTTON_BORDER, 0.5), 6, 10.0, 5.0))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", TAB_ON_TEXT)
	t.set_color("font_hover_pressed_color", "Button", TAB_ON_TEXT)
	t.set_color("font_disabled_color", "Button", Color(MUTED, 0.5))
	t.set_constant("h_separation", "Button", 6)
	## Icons are rasterised at 2× (icon()); a button draws them at 15 px.
	t.set_constant("icon_max_width", "Button", 15)

	## Check boxes: an outlined square, checked = blue square with a white tick.
	var unchecked := _svg(
		"<rect x=\"3\" y=\"3\" width=\"18\" height=\"18\" rx=\"4\" fill=\"#14171b\" stroke=\"#%s\" stroke-width=\"2\"/>"
		% Color("4a525e").to_html(false), 16)
	var checked := _svg(
		("<rect x=\"2\" y=\"2\" width=\"20\" height=\"20\" rx=\"4\" fill=\"#%s\"/>"
		+ "<path d=\"M7 12.5l3.2 3.2L17 9\" fill=\"none\" stroke=\"#ffffff\" stroke-width=\"2.4\" "
		+ "stroke-linecap=\"round\" stroke-linejoin=\"round\"/>") % FOCUS.darkened(0.15).to_html(false), 16)
	t.set_icon("unchecked", "CheckBox", unchecked)
	t.set_icon("checked", "CheckBox", checked)
	t.set_icon("unchecked_disabled", "CheckBox", unchecked)
	t.set_icon("checked_disabled", "CheckBox", checked)
	t.set_constant("h_separation", "CheckBox", 8)
	for type in ["CheckBox", "CheckButton"]:
		var empty := StyleBoxEmpty.new()
		for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			t.set_stylebox(state, type, empty)
		t.set_color("font_color", type, Color("b7c0cb"))
		t.set_color("font_hover_color", type, TEXT)
		t.set_color("font_pressed_color", type, TEXT)
		t.set_color("font_hover_pressed_color", type, TEXT)

	t.set_stylebox("normal", "LineEdit", box(Color("0f1114"), BORDER, 6, 10.0, 6.0))
	t.set_stylebox("focus", "LineEdit", box(Color(0, 0, 0, 0), FOCUS, 6, 10.0, 6.0))
	t.set_stylebox("read_only", "LineEdit", box(INPUT, BORDER, 6, 10.0, 6.0))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", HINT)
	t.set_color("caret_color", "LineEdit", TEXT)
	t.set_color("selection_color", "LineEdit", Color(FOCUS, 0.35))

	t.set_stylebox("panel", "Tree", StyleBoxEmpty.new())
	t.set_stylebox("focus", "Tree", StyleBoxEmpty.new())
	t.set_stylebox("selected", "Tree", box(TAB_ON, Color(0, 0, 0, 0), 5))
	t.set_stylebox("selected_focus", "Tree", box(TAB_ON, Color(0, 0, 0, 0), 5))
	t.set_stylebox("hover", "Tree", box(Color(1, 1, 1, 0.04), Color(0, 0, 0, 0), 5))
	t.set_stylebox("cursor", "Tree", StyleBoxEmpty.new())
	t.set_stylebox("cursor_unfocused", "Tree", StyleBoxEmpty.new())
	t.set_color("font_color", "Tree", Color("c9d1db"))
	t.set_color("font_selected_color", "Tree", TAB_ON_TEXT)
	t.set_color("guide_color", "Tree", Color(0, 0, 0, 0))
	t.set_color("relationship_line_color", "Tree", Color(0, 0, 0, 0))
	t.set_constant("draw_guides", "Tree", 0)
	t.set_constant("draw_relationship_lines", "Tree", 0)
	t.set_constant("v_separation", "Tree", 6)
	t.set_constant("icon_max_width", "Tree", 14)

	var line := StyleBoxLine.new()
	line.color = Color("252a32")
	line.thickness = 1
	t.set_stylebox("separator", "HSeparator", line)
	t.set_constant("separation", "HSeparator", 9)

	t.set_stylebox("panel", "TooltipPanel", box(Color("0f1114"), BORDER, 6, 8.0, 5.0))
	t.set_color("font_color", "TooltipLabel", TEXT)

	# --- Type variations for the scene ---
	_variation(t, "GodModePanel", "PanelContainer")
	t.set_stylebox("panel", "GodModePanel", panel_box())
	_variation(t, "GodModeCard", "PanelContainer")
	var card := card_box()
	card.content_margin_bottom = 10.0
	t.set_stylebox("panel", "GodModeCard", card)
	_variation(t, "GodModeTabStrip", "PanelContainer")
	t.set_stylebox("panel", "GodModeTabStrip", box(Color("101215"), CARD_BORDER, 9, 3.0, 3.0))

	_variation(t, "GodModeTab", "Button")
	var tab_on := box(TAB_ON, PRIMARY_BORDER, 7, 6.0, 6.0)
	t.set_stylebox("normal", "GodModeTab", box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 7, 6.0, 6.0))
	t.set_stylebox("hover", "GodModeTab", box(Color(1, 1, 1, 0.04), Color(0, 0, 0, 0), 7, 6.0, 6.0))
	t.set_stylebox("pressed", "GodModeTab", tab_on)
	t.set_stylebox("hover_pressed", "GodModeTab", tab_on)
	t.set_stylebox("focus", "GodModeTab", StyleBoxEmpty.new())
	t.set_color("font_color", "GodModeTab", MUTED)
	t.set_color("font_hover_color", "GodModeTab", TEXT)
	t.set_color("font_pressed_color", "GodModeTab", TAB_ON_TEXT)
	t.set_color("font_hover_pressed_color", "GodModeTab", TAB_ON_TEXT)
	t.set_color("icon_normal_color", "GodModeTab", MUTED)
	t.set_color("icon_hover_color", "GodModeTab", TEXT)
	t.set_color("icon_pressed_color", "GodModeTab", TAB_ON_TEXT)
	t.set_color("icon_hover_pressed_color", "GodModeTab", TAB_ON_TEXT)
	t.set_font("font", "GodModeTab", bold_font())
	t.set_font_size("font_size", "GodModeTab", 13)

	_variation(t, "GodModePrimary", "Button")
	t.set_stylebox("normal", "GodModePrimary", box(PRIMARY, PRIMARY_BORDER, 6, 10.0, 5.0))
	t.set_stylebox("hover", "GodModePrimary", box(PRIMARY_HOVER, PRIMARY_BORDER, 6, 10.0, 5.0))
	t.set_stylebox("pressed", "GodModePrimary", box(PRIMARY_HOVER, FOCUS, 6, 10.0, 5.0))
	t.set_color("font_color", "GodModePrimary", TAB_ON_TEXT)
	t.set_color("font_hover_color", "GodModePrimary", Color.WHITE)

	_variation(t, "GodModeToggle", "Button")
	t.set_font_size("font_size", "GodModeToggle", 12)
	t.set_color("font_color", "GodModeToggle", HINT)
	t.set_color("icon_normal_color", "GodModeToggle", HINT)
	t.set_constant("icon_max_width", "GodModeToggle", 12)

	_variation(t, "GodModeFoldHeader", "Button")
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		t.set_stylebox(state, "GodModeFoldHeader", StyleBoxEmpty.new())

	_variation(t, "GodModeTitle", "Label")
	t.set_font("font", "GodModeTitle", bold_font())
	t.set_font_size("font_size", "GodModeTitle", 14)
	_variation(t, "GodModeFoldTitle", "Label")
	t.set_font("font", "GodModeFoldTitle", bold_font())
	t.set_font_size("font_size", "GodModeFoldTitle", 13)
	_variation(t, "GodModeChip", "Label")
	t.set_font_size("font_size", "GodModeChip", 11)
	t.set_color("font_color", "GodModeChip", MUTED)
	t.set_stylebox("normal", "GodModeChip", pill_box(BUTTON))
	_variation(t, "GodModeBadge", "Label")
	t.set_font_size("font_size", "GodModeBadge", 11)
	t.set_color("font_color", "GodModeBadge", AMBER)
	t.set_stylebox("normal", "GodModeBadge", pill_box(AMBER_BG))
	_variation(t, "GodModeHint", "Label")
	t.set_font_size("font_size", "GodModeHint", 12)
	t.set_color("font_color", "GodModeHint", HINT)
	return t


static func _variation(t: Theme, name: String, base: String) -> void:
	t.set_type_variation(name, base)


## Writes build_theme() to THEME_PATH (overwrites Inspector edits). Call from a tool script.
static func save_theme() -> Error:
	return ResourceSaver.save(build_theme(), THEME_PATH)


## A 24×24 SVG body drawn at `px` (1×: check boxes draw their icon at its own size).
static func _svg(inner: String, px: int) -> Texture2D:
	var image := Image.new()
	var svg := "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"24\" height=\"24\" viewBox=\"0 0 24 24\">%s</svg>" % inner
	if image.load_svg_from_string(svg, px / 24.0) != OK:
		return null
	return ImageTexture.create_from_image(image)

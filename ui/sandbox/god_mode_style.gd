class_name GodModeStyle
extends RefCounted
## The look of the god-mode panel (docs/ui_audio.README.md §6): one palette, one Theme for
## everything inside the panel, and the line icons.
##
## Icons are drawn from SVG path data at runtime (Image.load_svg_from_string) in the colour
## they are used in — no image files, so an icon is one line here and every icon shares the
## same stroke weight. Cached per (name, colour, size).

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

## 24×24 stroke paths (round caps / joins, stroke 2).
const ICONS := {
	"sword": "M14.5 17.5 3 6V3h3l11.5 11.5 M13 19l6-6 M16 16l4 4 M19 21l2-2",
	"heart": "M19 14c1.5-1.5 3-3.2 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.8 0-3 .5-4.5 2-1.5-1.5-2.7-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4 3 5.5l7 7Z",
	"shield": "M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z",
	"crystal": "M6 3h12l4 6-10 12L2 9z M2 9h20 M12 21 8 9l4-6 4 6-4 12",
	"clock": "M12 22a10 10 0 1 0 0-20 10 10 0 0 0 0 20z M12 6v6l4 2",
	"zap": "M13 2 3 14h9l-1 8 10-12h-9l1-8z",
	"speed": "M4 12h13 M13 6l6 6-6 6 M4 7h5 M4 17h5",
	"target": "M12 22a10 10 0 1 0 0-20 10 10 0 0 0 0 20z M12 18a6 6 0 1 0 0-12 6 6 0 0 0 0 12z M12 14a2 2 0 1 0 0-4 2 2 0 0 0 0 4z",
	"star": "M12 2l3.1 6.3 6.9 1-5 4.9 1.2 6.8L12 17.8 5.8 21l1.2-6.8-5-4.9 6.9-1z",
	"plus": "M12 5v14 M5 12h14",
	"minus": "M5 12h14",
	"trend": "M22 7 13.5 15.5 8.5 10.5 2 17 M16 7h6v6",
	"eye": "M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12z M12 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6z",
	"drop": "M12 2.7l5.7 5.6a8 8 0 1 1-11.3 0z",
	"body": "M12 12a4 4 0 1 0 0-8 4 4 0 0 0 0 8z M4 21a8 8 0 0 1 16 0",
	"tower": "M5 21h14 M7 21V9h10v12 M6 9V4h3v2h2V4h2v2h2V4h3v5 M10 21v-4h4v4",
	"wall": "M3 5h18v14H3z M3 12h18 M9 5v7 M15 12v7",
	"flask": "M9 3h6 M10 3v6L4 20h16L14 9V3",
	"users": "M9 11a4 4 0 1 0 0-8 4 4 0 0 0 0 8z M2 21a7 7 0 0 1 14 0 M17 4a4 4 0 0 1 0 7 M22 21a7 7 0 0 0-4-6.3",
	"bot": "M12 8V4H8 M4 8h16v12H4z M2 14h2 M20 14h2 M15 13v2 M9 13v2",
	"monitor": "M3 4h18v12H3z M8 20h8 M12 16v4",
	"pad": "M6 12h4 M8 10v4 M15 13h.01 M18 11h.01 M17.3 5H6.7a4 4 0 0 0-4 3.6L2 15a3 3 0 0 0 5.2 2.1L9 15h6l1.8 2.1A3 3 0 0 0 22 15l-.7-6.4A4 4 0 0 0 17.3 5z",
	"crosshair": "M12 22a10 10 0 1 0 0-20 10 10 0 0 0 0 20z M22 12h-4 M6 12H2 M12 6V2 M12 22v-4",
	"list": "M8 6h13 M8 12h13 M8 18h13 M3 6h.01 M3 12h.01 M3 18h.01",
	"log": "M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8z M14 2v6h6 M16 13H8 M16 17H8",
	"toggle": "M8 6h8a6 6 0 0 1 0 12H8A6 6 0 0 1 8 6z M16 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6z",
	"restart": "M3 12a9 9 0 1 0 3-6.7L3 8 M3 3v5h5",
	"exit": "M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4 M16 17l5-5-5-5 M21 12H9",
	"trash": "M3 6h18 M8 6V4h8v2 M19 6l-1 14H6L5 6",
	"level": "M7 11l5-5 5 5 M7 17l5-5 5 5",
	"search": "M11 19a8 8 0 1 0 0-16 8 8 0 0 0 0 16z M21 21l-4.35-4.35",
	"chevron_right": "M9 18l6-6-6-6",
	"chevron_down": "M6 9l6 6 6-6",
	"grid": "M3 3h7v7H3z M14 3h7v7h-7z M14 14h7v7h-7z M3 14h7v7H3z",
}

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
static var _theme: Theme = null
static var _bold: FontVariation = null


## Line icon `name` in `color`, `px` pixels. TextureRects (icon_rect) get it rasterised at
## 2× for a crisp downscale; Buttons, LineEdits and Trees draw an icon at its own size, so
## they take `oversample` 1 — or cap it, as the theme does for Button (icon_max_width).
static func icon(name: String, color := TEXT, px := 16, oversample := 2.0) -> Texture2D:
	if not ICONS.has(name):
		return null
	var key := "%s|%s|%d|%.1f" % [name, color.to_html(), px, oversample]
	if _icon_cache.has(key):
		return _icon_cache[key] as Texture2D
	var svg := (
		"<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"24\" height=\"24\" viewBox=\"0 0 24 24\" "
		+ "fill=\"none\" stroke=\"#%s\" stroke-width=\"2\" stroke-linecap=\"round\" stroke-linejoin=\"round\">"
		+ "<path d=\"%s\"/></svg>"
	) % [color.to_html(false), str(ICONS[name])]
	var image := Image.new()
	if image.load_svg_from_string(svg, px * oversample / 24.0) != OK:
		return null
	var texture := ImageTexture.create_from_image(image)
	_icon_cache[key] = texture
	return texture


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


## The default font, emboldened (titles, category headers, tabs).
static func bold_font() -> Font:
	if _bold == null:
		_bold = FontVariation.new()
		_bold.base_font = ThemeDB.fallback_font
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

## Theme for everything inside the god-mode panel: buttons, fields, check boxes, lists.
static func theme() -> Theme:
	if _theme != null:
		return _theme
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
	_theme = t
	return t


## A 24×24 SVG body drawn at `px` (1×: check boxes draw their icon at its own size).
static func _svg(inner: String, px: int) -> Texture2D:
	var image := Image.new()
	var svg := "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"24\" height=\"24\" viewBox=\"0 0 24 24\">%s</svg>" % inner
	if image.load_svg_from_string(svg, px / 24.0) != OK:
		return null
	return ImageTexture.create_from_image(image)

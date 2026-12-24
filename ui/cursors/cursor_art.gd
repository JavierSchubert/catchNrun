class_name CursorArt
extends RefCounted
## The mouse cursor images (docs/controls.README.md §6 Cursor Feedback), drawn from SVG at runtime.
##
## Look: chunky game-cursor style - every shape gets a 2 px basalt outline and a soft drop
## shadow, filled with the game palette (steel, gold trim, crystal cyan, violet). Each cursor is
## a list of shapes in one 32 x 32 grid; the outline and shadow are generated from the same
## shapes, so a cursor is only its shapes + details + hotspot.
##
## Painted art can replace any cursor without code: drop res://assets/sprites/cursors/<id>.png
## (square, transparent, ideally 64 px or more) and it wins over the SVG; it is not fitted, so
## draw it at the CONTENT size. The hotspot stays the one below.
##
## Same size, always crisp: the shapes are measured and fitted (CONTENT) so every cursor fills
## the same box, and images are rendered from the vector source at the real pixel size of the
## screen (CursorManager passes SIZE x the device pixel ratio), never scaled up.
##
## Greyed variants ("this action, but not here", RmbIntent enabled = false) are computed from
## the normal image (desaturated, darker, translucent), so there is no second set to maintain.

## Cursor edge in pixels. 32 is the system default size and safe in every browser (larger
## custom cursors are dropped near the window edge by some browsers).
const SIZE := 32
const OVERRIDE_DIR := "res://assets/sprites/cursors"

const OUTLINE := "#15171d"
const STEEL := "#dfe6ee"
const STEEL_DARK := "#9aa6b5"
const GOLD := "#f2d159"
const CYAN := "#4fd8f2"
const VIOLET := "#8a5cf0"
const WOOD := "#7a5232"
const LEATHER := "#a0703e"
const GREEN := "#46d16a"
const GREEN_LIGHT := "#9af2b0"
const LAVA := "#ff7a1a"
const SKIN := "#f0d3ae"

## id -> {shapes: [[svg element, fill], ...], details: svg drawn on top (no outline),
##        transform: applied to shapes and details, hotspot: click point in pixels}
const DEFS := {
	"arrow": {
		"transform": "",
		"shapes": [
			['<path d="M4 3 L4 24 L9.5 19 L13.5 27.5 L17.5 25.7 L13.6 17.5 L21 17.5 Z"/>', STEEL],
		],
		"details": '<path d="M6 7.5 L6 19.5 L9.6 16.2 Z" fill="' + CYAN + '"/>'
			+ '<path d="M14.3 25.6 L16.3 24.7" stroke="' + STEEL_DARK + '" stroke-width="1.2"/>',
		"hotspot": Vector2(4, 3),
	},
	"hand": {
		"transform": "",
		"shapes": [
			['<path d="M11 16 V5.5 a2.5 2.5 0 0 1 5 0 V13.2 a2.2 2.2 0 0 1 4.3 0.4 a2.2 2.2 0 0 1 4.3 0.6 '
				+ 'V21 c0 4.4 -3 7.5 -7.7 7.5 h-1.6 c-3.3 0 -5.3 -1.6 -6.9 -4.2 L4.6 19.3 '
				+ 'a2.2 2.2 0 0 1 3.5 -2.6 Z"/>', SKIN],
			['<path d="M9.5 26.6 h11.5 v3 h-11.5 Z"/>', GOLD],
		],
		"details": '<path d="M16 13.2 V18 M20.3 13.6 V18" stroke="#c9a37f" stroke-width="1.1" stroke-linecap="round"/>',
		"hotspot": Vector2(13.5, 3),
	},
	"sword": {
		"transform": "translate(3.2 3.2) rotate(-45) scale(1.12)",
		"shapes": [
			['<path d="M0 0 L3 4 L3 19 L-3 19 L-3 4 Z"/>', STEEL],
			['<rect x="-7" y="18.5" width="14" height="3.6" rx="1.6"/>', GOLD],
			['<rect x="-1.8" y="22" width="3.6" height="5.6" rx="1"/>', WOOD],
			['<circle cx="0" cy="29.4" r="2.4"/>', CYAN],
		],
		"details": '<path d="M0 3.5 L0 17.5" stroke="' + CYAN + '" stroke-width="1.4"/>'
			+ '<path d="M-1.8 4.2 L-1.8 18" stroke="#ffffff" stroke-width="0.8" opacity="0.8"/>',
		"hotspot": Vector2(3, 3),
	},
	## The right-click sword, same size, plus a crosshair badge in the free top-right corner.
	## "base": drawing, fit and hotspot come from that cursor; "badge" is drawn on top in the
	## final 32 x 32 grid.
	"attack_move": {
		"base": "sword",
		"badge": '<circle cx="24.5" cy="8.6" r="4.6" fill="none" stroke="' + OUTLINE + '" stroke-width="3.6"/>'
			+ '<circle cx="24.5" cy="8.6" r="4.6" fill="none" stroke="' + LAVA + '" stroke-width="1.8"/>'
			+ '<path d="M24.5 4 V6.6 M24.5 10.6 V13.2 M19.9 8.6 H22.5 M26.5 8.6 H29.1" stroke="' + LAVA + '" stroke-width="1.4"/>'
			+ '<circle cx="24.5" cy="8.6" r="1.1" fill="' + LAVA + '"/>',
	},
	"wrench": {
		"transform": "translate(7.5 7.5) rotate(-45)",
		"shapes": [
			['<rect x="-2.6" y="4" width="5.2" height="19.5" rx="2.2"/>', STEEL],
			['<path d="M-2.2 -4.6 L-2.2 0.6 L2.2 0.6 L2.2 -4.6 A6.5 6.5 0 1 1 -2.2 -4.6 Z"/>', STEEL],
			['<circle cx="0" cy="23.6" r="3.9"/>', STEEL],
			['<rect x="-3.1" y="9.5" width="6.2" height="2.6" rx="1"/>', GOLD],
		],
		"details": '<circle cx="0" cy="23.6" r="1.5" fill="' + OUTLINE + '"/>'
			+ '<path d="M-1 12.5 L-1 20" stroke="' + STEEL_DARK + '" stroke-width="1.2" stroke-linecap="round"/>'
			+ '<circle cx="0" cy="3.8" r="1.1" fill="' + CYAN + '"/>',
		"hotspot": Vector2(4.5, 4.5),
	},
	"heal": {
		"transform": "",
		"shapes": [
			['<path d="M12.5 4 h7 v8.5 h8.5 v7 h-8.5 v8.5 h-7 v-8.5 h-8.5 v-7 h8.5 Z"/>', GREEN],
		],
		"details": '<path d="M14.2 5.8 h3.6 v8.4 h-3.6 Z M5.8 14.2 h8.4 v3.6 h-8.4 Z" fill="' + GREEN_LIGHT + '" opacity="0.85"/>',
		"hotspot": Vector2(16, 16),
	},
	"shop": {
		"transform": "",
		"shapes": [
			['<path d="M10 13 C5 17 5.5 27.5 16 28 C26.5 27.5 27 17 22 13 Z"/>', LEATHER],
			['<path d="M11 10.5 L8.5 5 L13 7 L16 3.8 L19 7 L23.5 5 L21 10.5 Z"/>', LEATHER],
			['<rect x="10" y="10" width="12" height="3.6" rx="1.6"/>', GOLD],
		],
		"details": '<path d="M16 16 L19.6 20.2 L16 24.8 L12.4 20.2 Z" fill="' + CYAN + '" stroke="' + OUTLINE + '" stroke-width="1.2" stroke-linejoin="round"/>'
			+ '<path d="M16 16.8 L12.9 20.2 L16 20.2 Z" fill="#ffffff" opacity="0.7"/>',
		"hotspot": Vector2(16, 16),
	},
	"research": {
		"transform": "translate(17 14) rotate(32)",
		"shapes": [
			['<path d="M-4.3 -9 V9 A4.3 4.3 0 0 0 4.3 9 V-9 Z"/>', "#cfeefa"],
			['<rect x="-6" y="-12" width="12" height="3.6" rx="1.6"/>', GOLD],
		],
		"details": '<path d="M-4.3 1 V9 A4.3 4.3 0 0 0 4.3 9 V1 Z" fill="' + VIOLET + '"/>'
			+ '<circle cx="-1.2" cy="5" r="1.2" fill="' + CYAN + '"/><circle cx="1.6" cy="8.6" r="0.9" fill="' + CYAN + '"/>'
			+ '<circle cx="0.4" cy="-2.5" r="0.9" fill="' + VIOLET + '" opacity="0.8"/>'
			+ '<path d="M-2.6 -7.5 V-1" stroke="#ffffff" stroke-width="1" stroke-linecap="round" opacity="0.8"/>',
		"hotspot": Vector2(16, 16),
	},
	"pickaxe": {
		"transform": "translate(18 13) rotate(45)",
		"shapes": [
			['<rect x="-1.8" y="-1" width="3.6" height="22.5" rx="1.4"/>', WOOD],
			['<path d="M-14 6 Q-6 -3.8 0 -3.8 Q6 -3.8 14 6 Q6 0.4 0 0.4 Q-6 0.4 -14 6 Z"/>', STEEL],
			['<rect x="-2.6" y="-4.6" width="5.2" height="5.6" rx="1.2"/>', GOLD],
		],
		"details": '<path d="M-10 2.2 Q-5 -2.4 -1 -2.6" stroke="#ffffff" stroke-width="0.9" fill="none" opacity="0.8"/>'
			+ '<circle cx="0" cy="-1.8" r="1" fill="' + CYAN + '"/>',
		"hotspot": Vector2(4, 7.5),
	},
}

## Every cursor is fitted so its longest side (outline and shadow included) is CONTENT of SIZE
## grid units, centred: all cursors look the same size and none is clipped at the edge.
const CONTENT := 28.0
## Bounding boxes are measured on a padded canvas at this many pixels per grid unit.
const MEASURE_SCALE := 4.0
const MEASURE_PAD := 16.0

static var _cache := {}
static var _fits := {}


static func ids() -> PackedStringArray:
	return PackedStringArray(DEFS.keys())


## Click point of cursor `id` in grid units (0..SIZE), after fitting. Multiply by px / SIZE
## for an image rendered at `px` (hotspot_px).
static func hotspot(id: String) -> Vector2:
	if not DEFS.has(id):
		return Vector2.ZERO
	var base := _base(id)
	var fit := _fit(base)
	return (DEFS[base]["hotspot"] as Vector2) * float(fit["scale"]) + (fit["offset"] as Vector2)


static func hotspot_px(id: String, px: int) -> Vector2:
	return (hotspot(id) * px / float(SIZE)).floor()


## The cursor whose drawing, fit and hotspot `id` uses (itself unless it has a "base").
static func _base(id: String) -> String:
	return str((DEFS[id] as Dictionary).get("base", id))


## The drawing of cursor `id` (shadow, outline, fills, details) in the 32 x 32 grid, unfitted.
static func _body(id: String) -> String:
	var def: Dictionary = DEFS[id]
	var transform := str(def["transform"])
	var group := '<g transform="%s"%s>' % [transform, "%s"]
	var all_shapes := ""
	var fills := ""
	for shape in def["shapes"]:
		all_shapes += str(shape[0])
		fills += (group % (' fill="%s"' % shape[1])) + str(shape[0]) + "</g>"
	var outline_style := ' fill="%s" stroke="%s" stroke-width="4" stroke-linejoin="round" stroke-linecap="round"'
	return (
		'<g transform="translate(1.2 1.6)" opacity="0.35">' + (group % (outline_style % ["#000000", "#000000"]))
		+ all_shapes + "</g></g>"
		+ (group % (outline_style % [OUTLINE, OUTLINE])) + all_shapes + "</g>"
		+ fills
		+ (group % "") + str(def["details"]) + "</g>"
	)


## The full, fitted SVG document of cursor `id` (SIZE x SIZE grid).
static func svg(id: String) -> String:
	var base := _base(id)
	var fit := _fit(base)
	var offset := fit["offset"] as Vector2
	return (
		'<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 32 32">'
		+ '<g transform="translate(%.3f %.3f) scale(%.4f)">' % [offset.x, offset.y, float(fit["scale"])]
		+ _body(base) + "</g>" + str((DEFS[id] as Dictionary).get("badge", "")) + "</svg>"
	)


## Scale + offset that fit the drawing's real bounding box into CONTENT, centred.
static func _fit(id: String) -> Dictionary:
	if _fits.has(id):
		return _fits[id]
	var fit := {"scale": 1.0, "offset": Vector2.ZERO}
	var span := 32.0 + 2.0 * MEASURE_PAD
	var doc := (
		'<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="%f %f %f %f">'
		% [span, span, -MEASURE_PAD, -MEASURE_PAD, span, span]
		+ _body(id) + "</svg>"
	)
	var probe := Image.new()
	if probe.load_svg_from_string(doc, MEASURE_SCALE) == OK:
		var used := probe.get_used_rect()
		if used.size.x > 0 and used.size.y > 0:
			var box := Rect2(Vector2(used.position) / MEASURE_SCALE - Vector2.ONE * MEASURE_PAD,
				Vector2(used.size) / MEASURE_SCALE)
			var scale := CONTENT / maxf(box.size.x, box.size.y)
			var centre := Vector2(SIZE, SIZE) * 0.5
			fit = {"scale": scale, "offset": centre - (box.position + box.size * 0.5) * scale}
	_fits[id] = fit
	return fit


## The cursor image at `px` x `px` pixels (SIZE at 100 %, more on HiDPI screens), rendered from
## the vector source at that size, so it stays crisp; `enabled` false = the greyed variant.
static func image(id: String, enabled := true, px := SIZE) -> Image:
	var key := "%s|%s|%d" % [id, enabled, px]
	if _cache.has(key):
		return _cache[key] as Image
	var result := _override(id, px)
	if result == null:
		result = Image.new()
		if not DEFS.has(id) or result.load_svg_from_string(svg(id), px / float(SIZE)) != OK:
			return null
	if result.get_format() != Image.FORMAT_RGBA8:
		result.convert(Image.FORMAT_RGBA8)
	if not enabled:
		result = greyed(result)
	_cache[key] = result
	return result


## Desaturated, darker and slightly translucent copy: the action exists, but not here.
static func greyed(source: Image) -> Image:
	var out := source.duplicate() as Image
	for y in out.get_height():
		for x in out.get_width():
			var c := out.get_pixel(x, y)
			if c.a <= 0.0:
				continue
			var v := (c.r * 0.3 + c.g * 0.59 + c.b * 0.11) * 0.75 + 0.08
			out.set_pixel(x, y, Color(v, v, v, c.a * 0.85))
	return out


static func _override(id: String, px: int) -> Image:
	var path := "%s/%s.png" % [OVERRIDE_DIR, id]
	if not ResourceLoader.exists(path):
		return null
	var texture := load(path) as Texture2D
	if texture == null:
		return null
	var image := texture.get_image()
	if image == null:
		return null
	if image.is_compressed():
		image.decompress()
	if image.get_width() != px or image.get_height() != px:
		image.resize(px, px, Image.INTERPOLATE_LANCZOS)
	return image

extends Node
## Context mouse cursor (docs/controls.README.md §6 Cursor Feedback). Autoload `CursorManager`.
##
## The cursor shows what a right-click would do right now (RmbIntent): sword on an enemy the
## selected unit can attack, wrench on an own damaged structure, green cross for a Heal Tower
## focus, coin pouch on the shop, test tube on an own Research Center, sword + crosshair while
## attack-move is armed (A). The action exists but not here (full structure, shop out of reach,
## focus out of range) -> the same symbol greyed. Everything else, and every hover over the HUD,
## is the normal arrow; a Control that asks for the pointing hand gets the styled hand.
##
## Purely local: no network traffic, each player evaluates only their own mouse. The decision
## is re-evaluated at most every EVAL_INTERVAL seconds (or when the mouse moved), and the OS
## cursor image is only swapped when the cursor kind changes.
##
## Crisp on every screen: images are rendered at SIZE x the screen's pixel ratio. Desktop builds
## hand them to Input.set_custom_mouse_cursor. In the browser Godot would write a plain
## `url(png)` cursor, which the browser scales up (blurry) whenever devicePixelRatio > 1
## (Windows scaling 125 / 150 %, Retina, browser zoom). There a small JS layer (WEB_SHIM) keeps
## Godot's own cursor keywords ("default" = arrow, "pointer" = hand) and swaps them for our
## cursor as `image-set(url(png) <ratio>x)`, the image the screen really needs.

const EVAL_INTERVAL := 0.05
## How often the pixel ratio is re-read (window moved to another screen, browser zoom).
const RATIO_INTERVAL := 1.0

## Installed once in the page. Godot sets canvas.style.cursor to a CSS keyword on every shape
## change; a MutationObserver replaces "default" / "pointer" with our cursor in the same task
## (no flicker). Each cursor is a list of CSS values, best last: the browser ignores values it
## does not support, so the last supported one wins (url fallback, -webkit-image-set, image-set).
const WEB_SHIM := """
(function () {
	if (window.__pbCursor) { return true; }
	var canvas = document.getElementById('canvas') || document.querySelector('canvas');
	if (!canvas) { return false; }
	var pb = window.__pbCursor = { canvas: canvas, css: {}, applied: '', keyword: 'default' };
	pb.apply = function () {
		var list = pb.css[pb.keyword];
		if (!list) { return; }
		for (var i = 0; i < list.length; i++) { canvas.style.cursor = list[i]; }
		pb.applied = canvas.style.cursor;
	};
	pb.set = function (keyword, list) {
		pb.css[keyword] = list;
		if (pb.keyword === keyword) { pb.apply(); }
	};
	new MutationObserver(function () {
		var value = canvas.style.cursor;
		if (value === pb.applied) { return; }
		pb.keyword = value || 'default';
		pb.apply();
	}).observe(canvas, { attributes: true, attributeFilter: ['style'] });
	return true;
})()
"""

## RmbIntent.Kind -> cursor id in CursorArt.
const KIND_CURSOR := {
	RmbIntent.Kind.MOVE: "arrow",
	RmbIntent.Kind.ATTACK: "sword",
	RmbIntent.Kind.ATTACK_MOVE: "attack_move",
	RmbIntent.Kind.REPAIR: "wrench",
	RmbIntent.Kind.HEAL: "heal",
	RmbIntent.Kind.SHOP: "shop",
	RmbIntent.Kind.RESEARCH: "research",
	RmbIntent.Kind.MINE: "pickaxe",
}

## "<cursor id>|<enabled>" currently on the arrow shape; "" before the first apply.
var current := ""
## Screen pixels per cursor pixel (1.0 = 100 %).
var ratio := 1.0
var _enabled := false
var _web := false
var _wait := 0.0
var _ratio_wait := 0.0
var _last_mouse := Vector2.INF


func _ready() -> void:
	_enabled = DisplayServer.get_name() != "headless" and LaunchOptions.bot_role.is_empty()
	set_process(_enabled)
	if not _enabled:
		return
	_web = OS.has_feature("web") and bool(JavaScriptBridge.eval(WEB_SHIM, true))
	ratio = _read_ratio()
	_apply_hand()
	show_cursor("arrow", true)


func _process(delta: float) -> void:
	_ratio_wait -= delta
	if _ratio_wait <= 0.0:
		_ratio_wait = RATIO_INTERVAL
		var now := _read_ratio()
		if not is_equal_approx(now, ratio):
			ratio = now
			_apply_hand()
			var shown := current
			current = ""
			show_cursor(shown.get_slice("|", 0), shown.get_slice("|", 1) == "true")
	_wait -= delta
	var mouse := get_viewport().get_mouse_position()
	if _wait > 0.0 and mouse == _last_mouse:
		return
	_wait = EVAL_INTERVAL
	_last_mouse = mouse
	var intent := intent_now(get_tree())
	show_cursor(cursor_for(intent), bool(intent.get("enabled", true)))


## Cursor id for an intent (unknown kinds fall back to the arrow).
static func cursor_for(intent: Dictionary) -> String:
	return str(KIND_CURSOR.get(int(intent.get("kind", RmbIntent.Kind.MOVE)), "arrow"))


## The right-click intent under the mouse for the local player right now.
static func intent_now(tree: SceneTree) -> Dictionary:
	var manager := SelectionQueries.manager(tree)
	if manager == null:
		return RmbIntent.move()
	var viewport := manager.get_viewport()
	if viewport.gui_get_hovered_control() != null:
		return RmbIntent.move()
	if SeekPresentation.aiming:
		return RmbIntent.move()
	return RmbIntent.under_mouse(manager.get_viewport(), WorldView.mouse(manager),
		func(at: Vector2) -> Dictionary: return intent_at(tree, manager, at))


## The right-click intent at `world_pos` for the selection of `manager` (no HUD check):
## build placement armed -> MOVE; attack-move armed -> ATTACK_MOVE; own Heal Tower(s) selected
## -> BuildingPanel.rmb_intent_at; own controllable unit selected -> Unit.rmb_intent_at.
static func intent_at(tree: SceneTree, manager: SelectionManager, world_pos: Vector2) -> Dictionary:
	var building_ui := tree.get_first_node_in_group("building_ui")
	if building_ui != null and building_ui.has_method("is_armed") and bool(building_ui.call("is_armed")):
		return RmbIntent.move()
	if manager.attack_move_armed and manager._can_arm_attack_move():
		return RmbIntent.make(RmbIntent.Kind.ATTACK_MOVE)
	var selected := manager.selected
	if selected is Building:
		if building_ui != null and building_ui.has_method("rmb_intent_at"):
			return building_ui.call("rmb_intent_at", world_pos)
		return RmbIntent.move()
	if selected is Unit and manager.is_controllable_selected():
		return (selected as Unit).rmb_intent_at(world_pos, SelectionManager.is_chain_modifier_held())
	return RmbIntent.move()


## Puts cursor `id` (greyed when not `enabled`) on the arrow shape, only when it changed.
func show_cursor(id: String, enabled: bool) -> void:
	var key := "%s|%s" % [id, enabled]
	if key == current:
		return
	current = key
	if _enabled:
		_set_shape_image(id, enabled, Input.CURSOR_ARROW)


## Pixel size of the cursor images for the current screen (SIZE at 100 %).
func pixel_size() -> int:
	return clampi(roundi(CursorArt.SIZE * ratio), CursorArt.SIZE, 128)


## The CSS values for cursor `id` in the browser, best last (see WEB_SHIM): a plain url at
## SIZE as fallback, then the image for this screen's ratio as image-set. Hotspots are CSS px.
static func web_css(id: String, enabled: bool, px: int) -> PackedStringArray:
	var hotspot := CursorArt.hotspot(id).floor()
	var at := "%d %d, default" % [hotspot.x, hotspot.y]
	var base := _data_url(CursorArt.image(id, enabled, CursorArt.SIZE))
	var sharp := _data_url(CursorArt.image(id, enabled, px))
	var density := "%sx" % String.num(float(px) / CursorArt.SIZE, 3).trim_suffix(".0")
	return PackedStringArray([
		'url("%s") %s' % [base, at],
		'-webkit-image-set(url("%s") %s) %s' % [sharp, density, at],
		'image-set(url("%s") %s) %s' % [sharp, density, at],
	])


static func _data_url(image: Image) -> String:
	return "data:image/png;base64," + Marshalls.raw_to_base64(image.save_png_to_buffer())


func _apply_hand() -> void:
	_set_shape_image("hand", true, Input.CURSOR_POINTING_HAND)


func _set_shape_image(id: String, enabled: bool, shape: Input.CursorShape) -> void:
	var px := pixel_size()
	if _web:
		var keyword := "pointer" if shape == Input.CURSOR_POINTING_HAND else "default"
		JavaScriptBridge.eval("window.__pbCursor.set(%s, %s)" % [
			JSON.stringify(keyword), JSON.stringify(Array(web_css(id, enabled, px)))
		])
		return
	var image := CursorArt.image(id, enabled, px)
	if image == null:
		return
	Input.set_custom_mouse_cursor(image, shape, CursorArt.hotspot_px(id, px))


func _read_ratio() -> float:
	if _web:
		return maxf(float(JavaScriptBridge.eval("window.devicePixelRatio || 1", true)), 1.0)
	return maxf(DisplayServer.screen_get_scale(), 1.0)

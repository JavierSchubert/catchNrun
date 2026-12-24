extends Node
## Context cursors (docs/controls.README.md §6): every cursor image rasterises at
## CursorArt.SIZE with its hotspot on the drawn shape, the greyed variant is grey, every
## RmbIntent kind has a cursor, and the OS cursor is only swapped when the kind changes.
##   godot --headless --path . res://tests/hud/cursor_test.tscn

var _failures: PackedStringArray = PackedStringArray()


func _ready() -> void:
	_test_every_cursor_rasterises()
	_test_same_size_never_clipped()
	_test_crisp_at_screen_resolution()
	_test_web_css()
	_test_attack_move_is_the_same_sword()
	_test_greyed_variant()
	_test_every_kind_has_a_cursor()
	_test_swaps_only_on_change()
	_test_no_selection_is_the_arrow()
	if _failures.is_empty():
		print("PASS: cursor")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _test_every_cursor_rasterises() -> void:
	for id in CursorArt.ids():
		var image := CursorArt.image(id)
		if not _check(image != null, "%s rasterises" % id):
			continue
		_check(image.get_width() == CursorArt.SIZE and image.get_height() == CursorArt.SIZE,
			"%s is %d px" % [id, CursorArt.SIZE])
		var used := image.get_used_rect()
		_check(used.size.x >= CursorArt.SIZE / 2 and used.size.y >= CursorArt.SIZE / 2,
			"%s fills the cursor (used %s)" % [id, used])
		var hotspot := CursorArt.hotspot(id)
		_check(Rect2(Vector2.ZERO, Vector2(CursorArt.SIZE, CursorArt.SIZE)).has_point(hotspot),
			"%s hotspot lies inside the image" % id)
		## The click point must sit on the drawn shape (within 3 px), or clicks miss their target.
		_check(_opaque_near(image, hotspot, 3), "%s hotspot %s is on the drawn shape" % [id, hotspot])


## All cursors fill the same box (longest side CursorArt.CONTENT) and none touches the edge
## (a clipped sword / wrench was the bug).
func _test_same_size_never_clipped() -> void:
	var sides: Array[int] = []
	for id in CursorArt.ids():
		var used := CursorArt.image(id).get_used_rect()
		var side := maxi(used.size.x, used.size.y)
		sides.append(side)
		_check(absf(side - CursorArt.CONTENT) <= 1.5, "%s is %d px (target %d)" % [id, side, CursorArt.CONTENT])
		_check(used.position.x >= 1 and used.position.y >= 1 and used.end.x <= CursorArt.SIZE - 1
			and used.end.y <= CursorArt.SIZE - 1, "%s is not clipped (used %s)" % [id, used])
	_check(sides.max() - sides.min() <= 2, "every cursor has the same size (%s)" % [sides])


## The A-click sword is the right-click sword (same pixels, same hotspot) plus a crosshair
## badge; it used to be a separate, smaller sword.
func _test_attack_move_is_the_same_sword() -> void:
	var sword := CursorArt.image("sword")
	var attack_move := CursorArt.image("attack_move")
	_check(CursorArt.hotspot("attack_move") == CursorArt.hotspot("sword"), "both click with the sword tip")
	var same := 0
	var sword_px := 0
	var badge_px := 0
	for y in sword.get_height():
		for x in sword.get_width():
			var s := sword.get_pixel(x, y)
			var a := attack_move.get_pixel(x, y)
			if s.a > 0.9:
				sword_px += 1
				if s.is_equal_approx(a):
					same += 1
			elif a.a > 0.9 and a.r > 0.8 and a.g < 0.6:
				badge_px += 1
	_check(same >= sword_px * 0.85, "the attack-move sword is the same sword (%d / %d px equal)" % [same, sword_px])
	_check(badge_px >= 15, "attack-move adds a red crosshair (%d px)" % badge_px)


## HiDPI: rendered from the vector source at the screen's pixel size, not scaled up.
func _test_crisp_at_screen_resolution() -> void:
	for id in CursorArt.ids():
		var big := CursorArt.image(id, true, 64)
		_check(big.get_width() == 64 and big.get_height() == 64, "%s renders at 64 px for a 2x screen" % id)
		var used := big.get_used_rect()
		_check(absf(maxi(used.size.x, used.size.y) - CursorArt.CONTENT * 2.0) <= 3.0,
			"%s keeps its size at 2x (%s)" % [id, used])
		_check(_opaque_near(big, CursorArt.hotspot_px(id, 64), 5), "%s hotspot scales with the image" % id)
	## A crisp render has hard edges: many fully opaque pixels next to fully transparent ones.
	var upscaled := CursorArt.image("sword").duplicate() as Image
	upscaled.resize(64, 64, Image.INTERPOLATE_BILINEAR)
	_check(_soft_pixels(CursorArt.image("sword", true, 64)) < _soft_pixels(upscaled),
		"a native 64 px render is sharper than a 32 px image scaled up")


## Browser: a plain url fallback, then image-set with the screen ratio; hotspot in CSS px.
func _test_web_css() -> void:
	var css := CursorManager.web_css("sword", true, 64)
	_check(css.size() == 3, "three CSS candidates, best last")
	_check(css[0].begins_with('url("data:image/png;base64,'), "fallback is a plain url")
	_check(css[2].begins_with("image-set(") and css[2].contains(" 2x)"), "the 2x screen gets image-set 2x (%s)" % css[2].right(30))
	_check(css[1].begins_with("-webkit-image-set("), "Safari gets -webkit-image-set")
	var hotspot := CursorArt.hotspot("sword").floor()
	_check(css[2].ends_with("%d %d, default" % [hotspot.x, hotspot.y]), "the hotspot is in CSS pixels")
	_check(CursorManager.web_css("sword", true, 40)[2].contains(" 1.25x)"), "125 %% scaling gets 1.25x")


func _soft_pixels(image: Image) -> int:
	var count := 0
	for y in image.get_height():
		for x in image.get_width():
			var a := image.get_pixel(x, y).a
			if a > 0.1 and a < 0.9:
				count += 1
	return count


func _test_greyed_variant() -> void:
	var normal := CursorArt.image("sword")
	var grey := CursorArt.image("sword", false)
	_check(normal != grey, "the greyed sword is its own image")
	var colored := 0
	for y in grey.get_height():
		for x in grey.get_width():
			var c := grey.get_pixel(x, y)
			if c.a > 0.1 and (absf(c.r - c.g) > 0.02 or absf(c.g - c.b) > 0.02):
				colored += 1
			_check(c.a <= normal.get_pixel(x, y).a + 0.01, "greyed is never more opaque")
	_check(colored == 0, "the greyed variant has no colour (%d coloured px)" % colored)
	_check(CursorArt.image("sword", false) == grey, "images are cached")


func _test_every_kind_has_a_cursor() -> void:
	for kind in RmbIntent.Kind.values():
		var id := CursorManager.cursor_for(RmbIntent.make(kind))
		_check(CursorArt.DEFS.has(id), "kind %s has a cursor image (%s)" % [RmbIntent.Kind.keys()[kind], id])
	_check(CursorManager.cursor_for(RmbIntent.move()) == "arrow", "a move is the normal arrow")
	_check(CursorManager.cursor_for(RmbIntent.make(RmbIntent.Kind.HEAL)) == "heal", "heal is the green cross")
	_check(CursorManager.cursor_for(RmbIntent.make(RmbIntent.Kind.MINE)) == "pickaxe", "mining is the pickaxe")
	_check(CursorManager.cursor_for({}) == "arrow", "an empty intent falls back to the arrow")


func _test_swaps_only_on_change() -> void:
	CursorManager.current = ""
	CursorManager.show_cursor("wrench", true)
	_check(CursorManager.current == "wrench|true", "showing a cursor records it")
	CursorManager.show_cursor("wrench", false)
	_check(CursorManager.current == "wrench|false", "the greyed variant is a different cursor")
	CursorManager.show_cursor("arrow", true)


func _test_no_selection_is_the_arrow() -> void:
	## This scene has no SelectionManager: menus, lobby and tests always get the arrow.
	_check(CursorManager.intent_now(get_tree())["kind"] == RmbIntent.Kind.MOVE,
		"without a match selection the cursor is the arrow")
	_check(not CursorManager.is_processing(), "headless runs never evaluate the cursor")


func _opaque_near(image: Image, point: Vector2, radius: int) -> bool:
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var x := int(point.x) + dx
			var y := int(point.y) + dy
			if x >= 0 and y >= 0 and x < image.get_width() and y < image.get_height() \
					and image.get_pixel(x, y).a > 0.5:
				return true
	return false


func _check(condition: bool, message: String) -> bool:
	if not condition:
		_failures.append(message)
	return condition

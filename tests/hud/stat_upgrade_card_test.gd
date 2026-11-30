extends Node
## WP-22: StatUpgradeCard renders "+X", "(X – Y)", cost/level footer and never a rarity name;
## the level-up and shop panels instance it.
##   godot --headless --path . res://tests/hud/stat_upgrade_card_test.tscn

const CardScript := preload("res://ui/hud/widgets/stat_upgrade_card.gd")
const CARD_SCENE := preload("res://ui/hud/widgets/stat_upgrade_card.tscn")
const UPGRADE_PANEL_SCENE := preload("res://ui/hud/hunter_upgrade_panel.tscn")
const SHOP_PANEL_SCENE := preload("res://ui/hud/item_shop_panel/item_shop_panel.tscn")

var _failures: PackedStringArray = PackedStringArray()


func _ready() -> void:
	_test_flat_card()
	_test_percent_card()
	_test_shop_footer()
	_test_placeholder()
	await _test_upgrade_panel_uses_cards()
	_test_shop_panel_loads()
	if _failures.is_empty():
		print("PASS: stat upgrade card")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _test_flat_card() -> void:
	var card := _card()
	card.set_accent(HunterUpgradeProgression.rarity_color(HunterUpgradeProgression.Rarity.LEGENDARY), true)
	card.set_value_range(Vector2(7.0, 17.5))
	card.set_stat(StatBlock.Stat.DEFENSE, 12.0, false)
	_eq(_label(card, "NameLabel").text, "Defense", "card shows the stat name")
	_eq(_label(card, "BonusLabel").text, "+12", "card shows the big +X bonus")
	_eq(_label(card, "RangeLabel").text, "(7 – 17.5)", "card shows the (min – max) range")
	_check(_label(card, "RangeLabel").visible, "range line is visible when a range is set")
	_check(not (card.get_node("%Footer") as Control).visible, "no footer without cost or level")
	_check((card.get_node("%Icon") as TextureRect).texture != null, "card shows the stat icon")
	_check(card.text.is_empty(), "the Button caption stays empty (labels carry the text)")
	_check_no_rarity_text(card)
	var normal := card.get_theme_stylebox("normal") as StyleBoxFlat
	_check(normal != null, "card has a coloured normal style")
	if normal != null:
		_check(
			normal.border_color.is_equal_approx(HunterUpgradeProgression.rarity_color(3)),
			"rarity is the border colour"
		)
		_check(normal.shadow_size > 0, "legendary cards glow")
	card.queue_free()


func _test_percent_card() -> void:
	var card := _card()
	card.set_stat(StatBlock.Stat.MELEE_DAMAGE, 0.08, true)
	_eq(_label(card, "BonusLabel").text, "+8%", "percent bonus reads +8%")
	_check(not _label(card, "RangeLabel").visible, "no range line without a range")
	card.queue_free()


func _test_shop_footer() -> void:
	var card := _card()
	card.set_stat(StatBlock.Stat.DEFENSE, 4.0, false)
	card.set_cost(47.0, false)
	card.set_level(1)
	_check((card.get_node("%Footer") as Control).visible, "shop footer is visible")
	_eq(_label(card, "CostLabel").text, "47", "footer shows the scaled cost")
	_eq(_label(card, "LevelLabel").text, "Lv 1", "footer shows the item level")
	var color := _label(card, "CostLabel").get_theme_color("font_color")
	_check(color.is_equal_approx(CardScript.UNAFFORD_COLOR), "unaffordable cost is red")
	card.set_cost(47.0, true)
	color = _label(card, "CostLabel").get_theme_color("font_color")
	_check(color.is_equal_approx(CardScript.AFFORD_COLOR), "affordable cost is green")
	card.queue_free()


func _test_placeholder() -> void:
	var card := _card()
	card.set_placeholder("Rolling...")
	_eq(_label(card, "NameLabel").text, "Rolling...", "placeholder text replaces the stat lines")
	_eq(_label(card, "BonusLabel").text, "", "placeholder hides the bonus")
	card.queue_free()


func _test_upgrade_panel_uses_cards() -> void:
	var panel := UPGRADE_PANEL_SCENE.instantiate() as Control
	add_child(panel)
	_check(panel.custom_minimum_size == Vector2(548.0, 200.0),
		"the level-up popup is 548x200 (same height as the selection panel)")
	var cards: Array[CardScript] = []
	for unique in ["%ChoiceOne", "%ChoiceTwo", "%ChoiceThree"]:
		var card := panel.get_node_or_null(unique)
		_check(card is CardScript, "%s is a StatUpgradeCard" % unique)
		if card is CardScript:
			cards.append(card as CardScript)
			_check((card as CardScript).compact, "%s uses the compact card layout" % unique)
	## Worst case content: the longest stat names, the widest Legendary values and ranges.
	var worst := [
		[StatBlock.Stat.CRITICAL_DAMAGE_MULTIPLIER, 0.525, false, Vector2(0.175, 0.525)],
		[StatBlock.Stat.HEALTH_REGENERATION, 5.25, false, Vector2(1.75, 5.25)],
		[StatBlock.Stat.LIFESTEAL_AMOUNT, 10.5, false, Vector2(3.5, 10.5)],
	]
	for i in cards.size():
		cards[i].set_value_range(worst[i][3])
		cards[i].set_stat(worst[i][0], worst[i][1], worst[i][2])
	## Longest header the panel writes at runtime (hunter_upgrade_panel.gd _process).
	(panel.get_node("%Title") as Label).text = "Hunter Upgrade — Level 99"
	(panel.get_node("%Hint") as Label).text = "Luck 100% — improves rarity odds"
	## No local Hunter here: stop the panel hiding itself, and show it so it gets laid out.
	panel.set_process(false)
	panel.visible = true
	panel.size = panel.custom_minimum_size
	## Wrapping labels report their real height only after a layout pass at their width.
	await get_tree().process_frame
	await get_tree().process_frame
	## The panel root is a plain Control (it does not grow with its children): measure the
	## margin container that holds header + cards.
	var needed := (panel.get_node("Margin") as Control).get_combined_minimum_size()
	_check(
		needed.x <= 548.0 + 0.5 and needed.y <= 200.0 + 0.5,
		"header + worst-case cards fit the 548x200 popup (needs %s)" % needed
	)
	for card in cards:
		var content := card.get_node("%Content") as Control
		_check(card.size.y <= 146.0 + 0.5, "%s stays 146 px tall in the popup (is %s)" % [card.name, card.size])
		var room := card.size - Vector2(16.0, 16.0)
		var content_min := content.get_combined_minimum_size()
		_check(
			content_min.x <= room.x + 0.5 and content_min.y <= room.y + 0.5,
			"%s content fits its compact card (needs %s, has %s)" % [card.name, content_min, room]
		)
	## The shop keeps the full-size card.
	var shop_card := _card()
	_check(not shop_card.compact, "cards default to the full-size layout (Item Shop)")
	_check((shop_card.get_node("%Icon") as Control).custom_minimum_size.x >= 72.0, "full-size card keeps its large icon")
	shop_card.queue_free()
	panel.queue_free()


func _test_shop_panel_loads() -> void:
	var panel := SHOP_PANEL_SCENE.instantiate() as Control
	add_child(panel)
	_check(panel.has_method("open_shop"), "the shop panel loads with its script")
	panel.queue_free()
	## WP-23 defense tooltip lives in the selection panel; make sure it still compiles.
	var selection_script := load("res://ui/hud/selection_panel/selection_panel.gd") as GDScript
	_check(selection_script != null and selection_script.can_instantiate(), "selection panel compiles")


func _card() -> CardScript:
	var card := CARD_SCENE.instantiate() as CardScript
	add_child(card)
	return card


func _label(card: Node, unique: String) -> Label:
	return card.get_node("%" + unique) as Label


func _check_no_rarity_text(card: Node) -> void:
	for unique in ["NameLabel", "BonusLabel", "RangeLabel", "CostLabel", "LevelLabel"]:
		var text := _label(card, unique).text
		for rarity_name in HunterUpgradeProgression.rarity_names():
			if text.contains(str(rarity_name)):
				_fail("card text never shows a rarity name (%s: %s)" % [unique, text])


func _eq(actual: String, expected: String, label: String) -> void:
	if actual != expected:
		_fail("%s (got '%s', expected '%s')" % [label, actual, expected])


func _check(condition: bool, label: String) -> void:
	if not condition:
		_fail(label)


func _fail(message: String) -> void:
	_failures.append(message)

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
	_test_upgrade_panel_uses_cards()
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
	for unique in ["%ChoiceOne", "%ChoiceTwo", "%ChoiceThree"]:
		var card := panel.get_node_or_null(unique)
		_check(card is CardScript, "%s is a StatUpgradeCard" % unique)
		if card is Control:
			var min_size := (card as Control).custom_minimum_size
			_check(min_size.x >= 200.0 and min_size.y >= 260.0, "%s is at least 200x260" % unique)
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

extends Node
## God-mode value layout (src/sandbox/balance_layout.gd, docs/sandbox.README.md §4): each value
## once, where it takes effect; fields the game ignores hidden with a reason; collapsible
## categories; the views built on it.
##   godot --headless --path . res://tests/sandbox/balance_layout_test.tscn

const TOWER_PATH := "res://balance/buildings/tower.tres"
const RUNNER_PATH := "res://balance/units/runner.tres"
const HUNTER_PATH := "res://balance/units/hunter.tres"
const ECONOMY_PATH := "res://balance/rules/economy.tres"

var _failures: PackedStringArray = PackedStringArray()


func _ready() -> void:
	_test_hidden_fields()
	_test_each_stat_once()
	_test_categories()
	_test_categories_cover_every_shown_field()
	_test_helpers()
	_test_path_for_entities()
	_test_field_icons()
	await _test_views_follow_balance_changes()
	if _failures.is_empty():
		print("PASS: sandbox balance layout")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


## The traps behind "my edit did nothing": fields the game does not read are not offered.
func _test_hidden_fields() -> void:
	var tower := _hidden_names(TOWER_PATH)
	for name in ["base_hp", "hp_growth", "base_cost", "cost_growth", "max_health", "movement_speed", "melee_damage", "magic_damage", "luck"]:
		_check(tower.has(name), "tower: %s is hidden" % name)
	for name in ["ranged_damage", "attack_speed", "attack_range", "tower_damage_growth"]:
		_check(not tower.has(name), "tower: %s is shown" % name)
	var runner := _hidden_names(RUNNER_PATH)
	_check(runner.has("move_speed"), "runner: the dead move_speed is hidden")
	_check(runner.has("attack_interval"), "runner: attack_interval is hidden (base attack speed wins)")
	_check(runner.has("attack_range") and _shown_names(RUNNER_PATH).has("attack_range"),
		"runner: StatBlock attack_range hidden, RoleConfig attack_range shown")
	_check(not runner.has("max_health") and not runner.has("movement_speed"),
		"runner: base max health and movement speed are shown")
	for entry in SandboxBalanceLayout.hidden_of(TOWER_PATH):
		_check(not str(entry["reason"]).is_empty(), "tower: %s has a reason" % entry["property"])


## The complaint that started this: movement speed (and every other stat) appears once.
func _test_each_stat_once() -> void:
	for path in [TOWER_PATH, RUNNER_PATH, HUNTER_PATH]:
		var labels := {}
		for field in SandboxBalanceLayout.fields_of(path):
			if not str(field["hidden"]).is_empty():
				continue
			var label := str(field["label"]).to_lower()
			_check(not labels.has(label), "%s: '%s' is offered once" % [path.get_file(), label])
			labels[label] = true
		var speeds := 0
		for label in labels:
			if "speed" in str(label) and not "attack" in str(label) and not "projectile" in str(label):
				speeds += 1
		_check(speeds <= 1, "%s: at most one movement speed (got %d)" % [path.get_file(), speeds])


func _test_categories() -> void:
	var ids := _category_ids(TOWER_PATH)
	_check(ids.has("combat"), "tower: a Combat category")
	_check(ids.has("hp_per_level") and ids.has("cost_per_level"), "tower: HP and cost tables are categories")
	_check(ids.find("combat") < ids.find("hp_per_level"), "tower: Combat before the tables")
	var hunter := _category_ids(HUNTER_PATH)
	for id in ["health", "combat", "movement", "growth"]:
		_check(hunter.has(id), "hunter: a %s category" % id)
	for category in SandboxBalanceLayout.categories_of(HUNTER_PATH):
		if str(category["id"]) == "growth":
			var names: Array = (category["fields"] as Array).map(func(f: Dictionary) -> String: return str(f["property"]))
			_check(names.has("health_per_level"), "hunter: health per level is growth, not health")
	_check(SandboxBalanceLayout.category_of("hunter_crystals_per_damage") == "economy",
		"crystals per damage is economy, not combat")
	_check(SandboxBalanceLayout.category_of("heal_radius") == "healing", "heal radius is healing, not movement")


func _test_categories_cover_every_shown_field() -> void:
	for path in SandboxBalanceCatalog.tres_files(SandboxBalanceCatalog.ROOT):
		var shown := 0
		for field in SandboxBalanceLayout.fields_of(path):
			if str(field["hidden"]).is_empty():
				shown += 1
		var in_categories := 0
		for category in SandboxBalanceLayout.categories_of(path):
			in_categories += (category["fields"] as Array).size()
		_check(shown == in_categories, "%s: every shown field sits in one category (%d vs %d)" % [path.get_file(), shown, in_categories])


func _test_helpers() -> void:
	_check(SandboxBalanceLayout.table_summary(PackedFloat64Array([240, 325, 6500])) == "3 levels · 240 → 6.5k",
		"table summary: %s" % SandboxBalanceLayout.table_summary(PackedFloat64Array([240, 325, 6500])))
	_check(SandboxBalanceLayout.short_number(1.5) == "1.5", "short number keeps decimals")
	_check(SandboxBalanceLayout.unit_of("movement_speed") == "px/s", "movement speed in px/s")
	_check(SandboxBalanceLayout.unit_of("attack_range") == "px", "range in px")
	_check(SandboxBalanceLayout.label_of("critical_chance") == "Crit chance", "readable label")


## A building's def and a unit's RoleConfig name the file Inspect shows; a dummy has none.
func _test_path_for_entities() -> void:
	var tower := Building.new()
	tower.def = load(TOWER_PATH) as BuildingDef
	_check(SandboxInspectView.path_for(tower) == TOWER_PATH, "a Tower opens tower.tres")
	tower.free()
	var unit := Unit.new()
	unit.config = load(HUNTER_PATH) as RoleConfig
	_check(SandboxInspectView.path_for(unit) == HUNTER_PATH, "the Hunter opens hunter.tres")
	unit.free()
	var dummy := TrainingDummy.new()
	dummy.def = TrainingDummy.dummy_def()
	_check(SandboxInspectView.path_for(dummy).is_empty(), "a training dummy has no balance file")
	dummy.free()
	_check(SandboxInspectView.path_for(null).is_empty(), "nothing selected, no file")


func _test_field_icons() -> void:
	_check(GodModeStyle.field_icon_name("hunter_crystals_per_damage") == "crystal",
		"crystals_per_damage is economy (crystal icon), not damage")
	_check(GodModeStyle.field_icon_name("cost_per_level") == "crystal", "a cost shows the crystal icon")
	_check(GodModeStyle.field_icon_name("hp_per_level") == "heart", "hp_per_level shows the health icon")
	_check(GodModeStyle.field_icon_name("health_regeneration") == "plus",
		"health_regeneration shows regen, not health")
	_check(GodModeStyle.field_icon_name("shop_slots") == "", "\"shop\" is not hp; an unknown field has no icon")
	## Every name the mapping and the categories use is a drawable icon.
	for pair in GodModeStyle.FIELD_ICON_KEYS:
		_check(GodModeStyle.icon(str(pair[1])) != null, "icon \"%s\" renders" % pair[1])
	for look in GodModeStyle.CATEGORY_LOOK.values():
		_check(GodModeStyle.icon(str(look[0])) != null, "category icon \"%s\" renders" % look[0])


## A value edited in one tab (or by the Start Crystals dial) shows up in the other.
func _test_views_follow_balance_changes() -> void:
	var pane := SandboxValuesPane.new(4)
	add_child(pane)
	pane.show_file(ECONOMY_PATH)
	await get_tree().process_frame
	var sections := pane.find_children("*", "SandboxValueSection", true, false)
	_check(not sections.is_empty(), "the pane shows economy.tres as categories")
	var economy := load(ECONOMY_PATH) as EconomyConfig
	var before := economy.runner_starting_crystals
	var revision := SandboxBalanceTuner.revision()
	SandboxBalanceTuner.set_value(economy, "runner_starting_crystals", before + 123.0, ECONOMY_PATH)
	_check(SandboxBalanceTuner.revision() > revision, "a write bumps the tuner revision")
	pane.refresh()
	_check(pane.get("_seen_revision") == SandboxBalanceTuner.revision(), "an outside edit re-reads the pane")
	var changed := 0
	for section in pane.find_children("*", "SandboxValueSection", true, false):
		changed += (section as SandboxValueSection).changed_count()
	_check(changed == 1, "the edited value is counted as changed (got %d)" % changed)
	SandboxBalanceTuner.reset(economy, "runner_starting_crystals")
	_check(is_equal_approx(economy.runner_starting_crystals, before), "the test leaves economy.tres as found")
	pane.queue_free()

	var all := SandboxAllValuesView.new()
	add_child(all)
	await get_tree().process_frame
	all.open_file(HUNTER_PATH)
	_check(all.current_path() == HUNTER_PATH, "All values opens a given file")
	all.queue_free()


func _hidden_names(path: String) -> Array:
	return SandboxBalanceLayout.hidden_of(path).map(func(e: Dictionary) -> String: return str(e["property"]))


func _shown_names(path: String) -> Array:
	var names := []
	for field in SandboxBalanceLayout.fields_of(path):
		if str(field["hidden"]).is_empty():
			names.append(str(field["property"]))
	return names


func _category_ids(path: String) -> Array:
	return SandboxBalanceLayout.categories_of(path).map(func(c: Dictionary) -> String: return str(c["id"]))


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures.append(what)
		print("failed: %s" % what)

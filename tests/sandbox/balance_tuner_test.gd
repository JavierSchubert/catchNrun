extends Node
## Sandbox balance editor (docs/sandbox.README.md): what the catalog finds and what the tuner
## actually changes. The important claim under test is that editing a balance resource reaches
## gameplay, because preload() in the game and load() in the catalog return the same instance.
## Every change is rolled back, so the .tres files on disk are never touched.
##   godot --headless --path . res://tests/sandbox/balance_tuner_test.tscn

const ECONOMY_PATH := "res://balance/rules/economy.tres"
const COMBAT_PATH := "res://balance/rules/combat.tres"
const WALL_PATH := "res://balance/buildings/wall.tres"
const TOWER_PATH := "res://balance/buildings/tower.tres"
const MINE_PATH := "res://balance/buildings/crystal_mine.tres"
const HUNTER_PATH := "res://balance/units/hunter.tres"

var _failures: PackedStringArray = PackedStringArray()


func _ready() -> void:
	_test_catalog_finds_every_balance_file()
	_test_catalog_shares_the_gameplay_instances()
	_test_fields_respect_the_kind_filter()
	_test_nested_stat_blocks_are_offered()
	_test_scalar_edit_reaches_gameplay()
	_test_table_edit_reaches_gameplay()
	_test_defense_constant_cache_is_invalidated()
	_test_reset_all_restores_everything()
	_verify_nothing_left_changed()
	if _failures.is_empty():
		print("PASS: sandbox balance tuner")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _test_catalog_finds_every_balance_file() -> void:
	var files := SandboxBalanceCatalog.tres_files(SandboxBalanceCatalog.ROOT)
	_check(files.size() >= 30, "the catalog walks res://balance (found %d files)" % files.size())
	var sheets := SandboxBalanceCatalog.sheets()
	_check(sheets.size() >= files.size(),
		"every file becomes at least one sheet (%d sheets for %d files)" % [sheets.size(), files.size()])
	for path in [ECONOMY_PATH, COMBAT_PATH, WALL_PATH, TOWER_PATH, HUNTER_PATH]:
		_check(not _sheet_for_key(path).is_empty(), "%s is offered as a sheet" % path)
	## Groups come from the directory, so the editor can list sheets under a heading.
	_check(SandboxBalanceCatalog.group_of(WALL_PATH) == "Buildings", "wall.tres is grouped as Buildings")
	_check(SandboxBalanceCatalog.group_of(HUNTER_PATH) == "Units", "hunter.tres is grouped as Units")
	_check(SandboxBalanceCatalog.label_of(WALL_PATH) == "Wall", "wall.tres is labelled Wall")


## The whole live-edit idea rests on this: the resource the editor writes to is the resource
## gameplay reads. If Godot ever stopped sharing the cache, this check fails first.
func _test_catalog_shares_the_gameplay_instances() -> void:
	var economy := _resource_for(ECONOMY_PATH)
	_check(economy == GameManager.economy_config,
		"the economy sheet is the very instance GameManager reads")
	var wall := _resource_for(WALL_PATH)
	_check(wall == ConstructionManager.WALL_DEF,
		"the wall sheet is the very def ConstructionManager preloaded")
	var hunter := _resource_for(HUNTER_PATH)
	_check(hunter != null and hunter is RoleConfig, "the Hunter sheet is a RoleConfig")


## BuildingDef hides the fields of other kinds from the Inspector; the catalog reuses that
## filter, so a Crystal Mine sheet must not offer tower or heal fields.
func _test_fields_respect_the_kind_filter() -> void:
	var tower_fields := _field_names(_resource_for(TOWER_PATH))
	_check(tower_fields.has("tower_damage_growth"), "the Tower sheet offers tower_damage_growth")
	_check(not tower_fields.has("mine_interval"), "the Tower sheet hides mine_interval")
	_check(not tower_fields.has("heal_radius"), "the Tower sheet hides heal_radius")

	var mine_fields := _field_names(_resource_for(MINE_PATH))
	_check(mine_fields.has("mine_interval"), "the Crystal Mine sheet offers mine_interval")
	_check(not mine_fields.has("tower_damage_growth"), "the Crystal Mine sheet hides tower fields")

	## Shared fields appear on both, and so do the per-level tables.
	for field_name in ["base_cost", "cost_growth", "max_level", "cost_per_level"]:
		_check(tower_fields.has(field_name) and mine_fields.has(field_name),
			"every building sheet offers %s" % field_name)
	_check(_is_table_field(_resource_for(TOWER_PATH), "cost_per_level"),
		"cost_per_level is edited as a table")
	_check(not _is_table_field(_resource_for(TOWER_PATH), "base_cost"),
		"base_cost is edited as a single value")
	## Ids and names are not balance and must not be offered.
	_check(not tower_fields.has("id") and not tower_fields.has("display_name"),
		"text fields are not offered as balance")


## A StatBlock inside a RoleConfig gets a sheet of its own, so the Hunter's damage is editable.
func _test_nested_stat_blocks_are_offered() -> void:
	var sheet := _sheet_for_key("%s::base_stats" % HUNTER_PATH)
	if not _check(not sheet.is_empty(), "the Hunter's base stats are offered as their own sheet"):
		return
	var hunter := _resource_for(HUNTER_PATH) as RoleConfig
	_check(sheet["resource"] == hunter.base_stats, "the nested sheet is the Hunter's own StatBlock")
	_check(str(sheet["path"]) == HUNTER_PATH, "the nested sheet saves back into hunter.tres")
	var names := _field_names(sheet["resource"] as Resource)
	_check(names.has("melee_damage"), "the Hunter's melee damage is editable")
	_check(names.has("max_health"), "the Hunter's max health is editable")


## Editing a scalar must change what gameplay computes, not just what the editor shows.
func _test_scalar_edit_reaches_gameplay() -> void:
	var economy := _resource_for(ECONOMY_PATH) as EconomyConfig
	var before := economy.hunter_crystals_per_damage
	var wanted := before + 0.5
	_check(SandboxBalanceTuner.set_value(economy, "hunter_crystals_per_damage", wanted, ECONOMY_PATH, get_tree()),
		"the tuner writes hunter_crystals_per_damage")
	_check(is_equal_approx(GameManager.economy_config.hunter_crystals_per_damage, wanted),
		"GameManager reads the new damage-to-Crystal rate at once")
	_check(SandboxBalanceTuner.is_changed(economy, "hunter_crystals_per_damage"),
		"the field is reported as changed")
	_check(SandboxBalanceTuner.change_count() == 1, "exactly one field is listed as changed")

	## Writing the same value again is not a change.
	_check(not SandboxBalanceTuner.set_value(economy, "hunter_crystals_per_damage", wanted, ECONOMY_PATH, get_tree()),
		"writing an unchanged value does nothing")

	_check(SandboxBalanceTuner.reset(economy, "hunter_crystals_per_damage", get_tree()),
		"the tuner resets the field")
	_check(is_equal_approx(economy.hunter_crystals_per_damage, before),
		"reset restores the value from the .tres")
	_check(SandboxBalanceTuner.change_count() == 0, "nothing is listed as changed after the reset")


## A per-level table entry is what drives upgrade costs, so it gets its own path through
## the tuner — and BuildingDef.cost_for_level must see it.
func _test_table_edit_reaches_gameplay() -> void:
	var wall := _resource_for(WALL_PATH) as BuildingDef
	if not _check(wall.cost_per_level.size() > 0, "wall.tres has a cost table to edit"):
		return
	var before := wall.cost_for_level(1)
	var wanted := before + 123.0
	_check(SandboxBalanceTuner.set_table_entry(wall, "cost_per_level", 0, wanted, WALL_PATH, get_tree()),
		"the tuner writes cost_per_level[0]")
	_check(is_equal_approx(wall.cost_for_level(1), wanted),
		"a Wall now costs the new amount (%.0f, got %.0f)" % [wanted, wall.cost_for_level(1)])
	_check(is_equal_approx(ConstructionManager.WALL_DEF.cost_for_level(1), wanted),
		"construction reads the new cost through its preloaded def")

	## Out-of-range entries are refused rather than silently resizing the table.
	_check(not SandboxBalanceTuner.set_table_entry(wall, "cost_per_level", 999, 1.0, WALL_PATH, get_tree()),
		"an out-of-range table index is refused")
	_check(not SandboxBalanceTuner.set_table_entry(wall, "cost_per_level", -1, 1.0, WALL_PATH, get_tree()),
		"a negative table index is refused")

	SandboxBalanceTuner.reset(wall, "cost_per_level", get_tree())
	_check(is_equal_approx(wall.cost_for_level(1), before),
		"reset restores the whole table (%.0f, got %.0f)" % [before, wall.cost_for_level(1)])


## CombatDamage caches the defense constant in a static. Without the invalidation in
## apply_live a defense edit would silently do nothing for the rest of the session.
func _test_defense_constant_cache_is_invalidated() -> void:
	var combat := _resource_for(COMBAT_PATH)
	var before := CombatDamage.defense_constant() ## also fills the cache
	var wanted := before + 50.0
	SandboxBalanceTuner.set_value(combat, "defense_constant", wanted, COMBAT_PATH, get_tree())
	_check(is_equal_approx(CombatDamage.defense_constant(), wanted),
		"the defense constant cache picks up the edit (%.0f, got %.0f)" % [
			wanted, CombatDamage.defense_constant()
		])
	## The constant really shapes damage: raw * K / (K + defense) with the new K.
	var expected := 100.0 * wanted / (wanted + 100.0)
	_check(is_equal_approx(CombatDamage.apply_defense(100.0, 100.0), expected),
		"apply_defense uses the new constant (%.2f, got %.2f)" % [
			expected, CombatDamage.apply_defense(100.0, 100.0)
		])
	SandboxBalanceTuner.reset(combat, "defense_constant", get_tree())
	_check(is_equal_approx(CombatDamage.defense_constant(), before),
		"resetting the defense constant restores the cached value too")


## Reset all is the panic button: after it nothing may differ from the files on disk.
func _test_reset_all_restores_everything() -> void:
	var economy := _resource_for(ECONOMY_PATH) as EconomyConfig
	var wall := _resource_for(WALL_PATH) as BuildingDef
	var economy_before := economy.runner_starting_crystals
	var wall_before := wall.base_hp
	SandboxBalanceTuner.set_value(economy, "runner_starting_crystals", economy_before + 777.0, ECONOMY_PATH, get_tree())
	SandboxBalanceTuner.set_value(wall, "base_hp", wall_before + 777.0, WALL_PATH, get_tree())
	_check(SandboxBalanceTuner.change_count() == 2, "two fields are listed as changed")
	var reset_count := SandboxBalanceTuner.reset_all(get_tree())
	_check(reset_count == 2, "reset_all reports both fields (got %d)" % reset_count)
	_check(is_equal_approx(economy.runner_starting_crystals, economy_before),
		"reset_all restores the economy value")
	_check(is_equal_approx(wall.base_hp, wall_before), "reset_all restores the building value")
	_check(SandboxBalanceTuner.change_count() == 0, "reset_all leaves no change behind")


## Guards the test itself: a leftover edit here would poison every later check in this process
## and, far worse, could be written to disk by a careless Save.
func _verify_nothing_left_changed() -> void:
	_check(SandboxBalanceTuner.changes().is_empty(),
		"the test leaves the balance data exactly as it found it")


# --- Helpers ---------------------------------------------------------------------------

## The sheet with this key, or an empty Dictionary when the catalog does not offer it.
func _sheet_for_key(key: String) -> Dictionary:
	for sheet in SandboxBalanceCatalog.sheets():
		if str(sheet["key"]) == key:
			return sheet
	return {}


func _resource_for(path: String) -> Resource:
	var sheet := _sheet_for_key(path)
	return sheet["resource"] if not sheet.is_empty() else null


func _field_names(resource: Resource) -> Dictionary:
	var names := {}
	for field in SandboxBalanceCatalog.fields(resource):
		names[str(field["name"])] = true
	return names


func _is_table_field(resource: Resource, field_name: String) -> bool:
	for field in SandboxBalanceCatalog.fields(resource):
		if str(field["name"]) == field_name:
			return bool(field["table"])
	return false


func _check(condition: bool, message: String) -> bool:
	if not condition:
		_failures.append(message)
	return condition

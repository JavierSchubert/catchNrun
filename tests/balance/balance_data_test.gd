extends Node
## Checks every balance resource under res://balance/ (docs/balance.README.md):
## each file loads, is named after its id, and per-level tables have one entry per level.
##   godot --headless --path . res://tests/balance/balance_data_test.tscn

const DATA_ROOT := "res://balance"

var _failures: PackedStringArray = PackedStringArray()


func _ready() -> void:
	var files := _tres_files(DATA_ROOT)
	_check(files.size() > 0, "res://balance contains .tres files")
	for path in files:
		_check(load(path) != null, "%s loads" % path)
		## A "= null" value loads silently as empty/default, hiding a bad editor save.
		for line in FileAccess.get_file_as_string(path).split("\n"):
			_check(not line.ends_with("= null"), "%s has no null value (%s)" % [path, line.strip_edges()])
	_test_buildings()
	_test_units()
	_test_skills()
	_test_shop()
	_test_level_up()
	_test_xp_curve()
	if _failures.is_empty():
		print("PASS: balance data (%d resources)" % files.size())
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _test_buildings() -> void:
	var ids := {}
	for path in _tres_files(DATA_ROOT + "/buildings"):
		var def := load(path) as BuildingDef
		if not _check(def != null, "%s is a BuildingDef" % path):
			continue
		var label := def.id
		_check(def.id == path.get_file().get_basename(), "%s: id '%s' matches the file name" % [path, def.id])
		_check(not ids.has(def.kind), "%s: kind %d is used by one building only" % [path, def.kind])
		ids[def.kind] = true
		_check(def.max_level >= 1, "%s: max_level >= 1" % label)
		_check_table(label, "cost_per_level", def.cost_per_level, def.max_level, false)
		_check_table(label, "hp_per_level", def.hp_per_level, def.max_level, true)
		_check_table(label, "build_seconds_per_level", def.build_seconds_per_level, def.max_level, false)
		for level in range(1, def.max_level + 1):
			_check(def.cost_for_level(level) > 0.0, "%s level %d costs > 0" % [label, level])
			_check(def.hp_for_level(level) > 0.0, "%s level %d has HP > 0" % [label, level])
			_check(def.build_seconds_for_level(level) > 0.0, "%s level %d builds in > 0 s" % [label, level])
		if def.kind == BuildingDef.Kind.TOWER:
			_check(def.tower_base_stats != null, "tower carries tower_base_stats")
		_check_kind_fields(path, def)
	_check(ids.size() == BuildingDef.Kind.size(), "every BuildingDef.Kind has a balance/buildings/*.tres")


## "<Kind> only" fields: a building must leave other kinds' fields at the script default
## (they would do nothing, e.g. a shield on a mine), and the Inspector filter must hide them
## without dropping them from storage.
func _check_kind_fields(path: String, def: BuildingDef) -> void:
	var defaults := BuildingDef.new()
	var seen_own := false
	for property in def.get_property_list():
		var prop_name := str(property.name)
		var owner_kind := BuildingDef.property_kind(prop_name)
		var usage := int(property.usage)
		if owner_kind == -1 or usage & PROPERTY_USAGE_GROUP:
			continue
		var shown := usage & PROPERTY_USAGE_EDITOR != 0
		if owner_kind == def.kind:
			seen_own = true
			_check(shown, "%s: own field %s is shown in the Inspector" % [path, prop_name])
			continue
		_check(not shown, "%s: %s (%s only) is hidden in the Inspector" % [
			path, prop_name, BuildingDef.Kind.keys()[owner_kind]
		])
		_check(usage & PROPERTY_USAGE_STORAGE != 0, "%s: hidden %s is still saved" % [path, prop_name])
		_check(
			def.get(prop_name) == defaults.get(prop_name),
			"%s sets %s, which only a %s uses" % [path, prop_name, BuildingDef.Kind.keys()[owner_kind]]
		)
	_check(seen_own, "%s: has '%s only' fields" % [path, BuildingDef.Kind.keys()[def.kind]])


## An empty table is allowed (the formula is used); a filled one needs max_level entries.
func _check_table(
	label: String, field: String, table: PackedFloat64Array, max_level: int, non_decreasing: bool
) -> void:
	if table.is_empty():
		return
	_check(
		table.size() == max_level,
		"%s.%s has %d entries for max_level %d" % [label, field, table.size(), max_level]
	)
	for i in table.size():
		_check(table[i] > 0.0, "%s.%s[%d] (level %d) > 0" % [label, field, i, i + 1])
		if non_decreasing and i > 0:
			_check(
				table[i] >= table[i - 1],
				"%s.%s level %d (%s) is not below level %d (%s)" % [
					label, field, i + 1, table[i], i, table[i - 1]
				]
			)


func _test_units() -> void:
	var roles := {}
	for path in _tres_files(DATA_ROOT + "/units"):
		var config := load(path) as RoleConfig
		if not _check(config != null, "%s is a RoleConfig" % path):
			continue
		_check(
			config.display_name.to_snake_case() == path.get_file().get_basename(),
			"%s: display_name '%s' matches the file name" % [path, config.display_name]
		)
		_check(config.base_stats != null, "%s has base_stats" % path)
		roles[config.role] = true
	_check(roles.size() == RoleConfig.Role.size(), "every RoleConfig.Role has a balance/units/*.tres")


func _test_skills() -> void:
	for path in _tres_files(DATA_ROOT + "/skills"):
		var skill := load(path) as SkillDef
		if not _check(skill != null, "%s is a SkillDef" % path):
			continue
		_check(skill.id == path.get_file().get_basename(), "%s: id '%s' matches the file name" % [path, skill.id])
		_check(skill.cooldown >= 0.0 and skill.duration >= 0.0, "%s: cooldown / duration >= 0" % path)


func _test_shop() -> void:
	var catalog := load(DATA_ROOT + "/shop/hunter_shop.tres") as ShopCatalogDef
	if not _check(catalog != null, "hunter_shop.tres is a ShopCatalogDef"):
		return
	_check(not catalog.items.is_empty(), "hunter shop sells something")
	var listed := {}
	for item in catalog.items:
		if not _check(item != null, "hunter shop has no empty item slot"):
			continue
		_check(not listed.has(item.id), "shop item id '%s' is unique" % item.id)
		listed[item.id] = true
		_check(item.cost > 0.0 and item.cost_growth >= 1.0, "%s: cost > 0, cost_growth >= 1" % item.id)
		_check(item.value != 0.0, "%s grants a non-zero bonus" % item.id)
	for path in _tres_files(DATA_ROOT + "/shop/items"):
		var item := load(path) as ShopItemDef
		if not _check(item != null, "%s is a ShopItemDef" % path):
			continue
		_check(item.id == path.get_file().get_basename(), "%s: id '%s' matches the file name" % [path, item.id])
		_check(listed.has(item.id), "%s is listed in hunter_shop.tres" % path)


func _test_level_up() -> void:
	var config := HunterUpgradeProgression.CONFIG
	if not _check(config != null, "hunter_level_up.tres loads"):
		return
	_check(
		config.rarities.size() == HunterUpgradeProgression.Rarity.size(),
		"hunter_level_up has one rarity per HunterUpgradeProgression.Rarity"
	)
	_check(
		config.choice_count >= 1 and config.choice_count <= config.stat_options.size(),
		"choice_count fits the number of stat options"
	)
	var seen := {}
	for option in config.stat_options:
		_check(not seen.has(option.stat), "level-up stat %d is listed once" % option.stat)
		seen[option.stat] = true
		_check(option.min_value <= option.max_value, "level-up stat %d: min <= max" % option.stat)
	var total := 0.0
	for weight in HunterUpgradeProgression.rarity_weights(0.0):
		total += weight
	_check(total > 0.0, "rarity weights at 0 luck sum to > 0")


func _test_xp_curve() -> void:
	var curve := XpProgress.CURVE
	if not _check(curve != null, "xp_curve.tres loads"):
		return
	_check(curve.base_xp > 0.0 and curve.growth >= 1.0, "xp curve: base_xp > 0, growth >= 1")
	for i in curve.xp_per_level.size():
		_check(curve.xp_per_level[i] > 0.0, "xp_per_level[%d] > 0" % i)


static func _tres_files(dir_path: String) -> PackedStringArray:
	var found := PackedStringArray()
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return found
	for file in dir.get_files():
		if file.ends_with(".tres"):
			found.append(dir_path.path_join(file))
	for sub in dir.get_directories():
		found.append_array(_tres_files(dir_path.path_join(sub)))
	return found


func _check(condition: bool, message: String) -> bool:
	if not condition:
		_failures.append(message)
	return condition

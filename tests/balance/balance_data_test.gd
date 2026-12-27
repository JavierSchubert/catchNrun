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
	_test_hunter_skills()
	_test_xp_curve()
	_test_research()
	if _failures.is_empty():
		print("PASS: balance data (%d resources)" % files.size())
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


## WP-27 (Lastenheft §5.2): 12 research, 4 per tab, plus Mineral Mining, Crystal Extractors and Mineral Collectors in the Base tab; every file listed in the catalog, one cost /
## time / value per level, tiers 1–3, requirements that exist.
func _test_research() -> void:
	_check(ResearchCatalog.all().size() == 15, "the Research Center offers 15 research (got %d)" % ResearchCatalog.all().size())
	for tab in [ResearchDef.Tab.TOWER, ResearchDef.Tab.BASE, ResearchDef.Tab.CHARACTER]:
		var wanted := 7 if tab == ResearchDef.Tab.BASE else 4
		_check(ResearchCatalog.in_tab(tab).size() == wanted, "tab %d has %d research" % [tab, wanted])
	var listed := {}
	for def in ResearchCatalog.all():
		_check(not listed.has(def.id), "research id '%s' is unique" % def.id)
		listed[def.id] = true
		_check(def.tier >= 1 and def.tier <= 3, "%s: tier 1–3" % def.id)
		_check(def.max_level >= 1, "%s: max_level >= 1" % def.id)
		_check(not def.display_name.is_empty() and not def.description.is_empty(), "%s has a name and a description" % def.id)
		for table_name in ["cost_per_level", "seconds_per_level", "value_per_level"]:
			var table: PackedFloat64Array = def.get(table_name)
			_check(table.size() == def.max_level, "%s.%s has one entry per level" % [def.id, table_name])
		_check(def.requires.is_empty() or ResearchCatalog.get_def(def.requires) != null,
			"%s requires an existing research" % def.id)
	for path in _tres_files(DATA_ROOT + "/research"):
		var def := load(path) as ResearchDef
		if not _check(def != null, "%s is a ResearchDef" % path):
			continue
		_check(def.id == path.get_file().get_basename(), "%s: id matches the file name" % path)
		_check(listed.has(def.id), "%s is listed in ResearchCatalog.DEFS" % path)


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
		_check_upgrade_rules(label, def)
	_check(ids.size() == BuildingDef.Kind.size(), "every BuildingDef.Kind has a balance/buildings/*.tres")


## Minerals and required buildings (docs/construction.README.md §3.1): building something new is
## always possible, every requirement can be met, and nothing needs itself.
func _check_upgrade_rules(label: String, def: BuildingDef) -> void:
	_check(def.minerals_per_level.size() <= def.max_level, "%s has no Minerals entry past its last level" % label)
	_check(def.minerals_for_level(1) == 0.0, "%s costs no Minerals to build" % label)
	for level in range(2, def.max_level + 1):
		_check(def.minerals_for_level(level) >= 0.0, "%s level %d: Minerals >= 0" % [label, level])
	for line in def.upgrade_requirements:
		if not _check(line != null, "%s has no empty requirement" % label):
			continue
		_check(line.from_level >= 2 and line.from_level <= def.max_level, "%s: a requirement starts at an upgrade level" % label)
		_check(line.needs != def.kind, "%s does not require itself" % label)
		for path in _tres_files(DATA_ROOT + "/buildings"):
			var needed := load(path) as BuildingDef
			if needed.kind == line.needs:
				_check(line.needs_level <= needed.max_level, "%s: %s reaches Lv %d" % [label, needed.id, line.needs_level])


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
		for rank in range(1, skill.max_rank + 1):
			_check(
				skill.cooldown_at(rank) >= 0.0 and skill.duration_at(rank) >= 0.0,
				"%s rank %d: cooldown / duration >= 0" % [path, rank]
			)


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
		_check(item.value != 0.0, "%s grants a non-zero bonus" % item.id)
		_check(not item.display_name.is_empty(), "%s has a display name" % item.id)
		## WP-32 H-15 / H-23: several levels with one price each, positive and rising. The prices
		## themselves are tuning (sandbox / .tres), not a test contract.
		_check(item.max_level > 1, "%s has several levels" % item.id)
		_check(item.level_costs.size() == item.max_level,
			"%s has one price per level (got %s)" % [item.id, item.level_costs])
		for i in item.level_costs.size():
			_check(item.level_costs[i] > 0.0 and (i == 0 or item.level_costs[i] > item.level_costs[i - 1]),
				"%s prices are positive and rising (got %s)" % [item.id, item.level_costs])
		if item.secondary_stat >= 0:
			_check(item.secondary_value != 0.0, "%s: a second bonus is non-zero" % item.id)
	var sold := catalog.items.map(func(item: ShopItemDef) -> int: return int(item.stat))
	for stat in [StatBlock.Stat.ATTACK_SPEED, StatBlock.Stat.CRITICAL_CHANCE]:
		_check(sold.has(int(stat)), "the Hunter can buy %s" % StatIcons.display_name(stat))
	for path in _tres_files(DATA_ROOT + "/shop/items"):
		var item := load(path) as ShopItemDef
		if not _check(item != null, "%s is a ShopItemDef" % path):
			continue
		_check(item.id == path.get_file().get_basename(), "%s: id '%s' matches the file name" % [path, item.id])
		_check(listed.has(item.id), "%s is listed in hunter_shop.tres" % path)


## WP-32: the Hunter's skill pool (balance/skills/<id>.tres): 4 basic skills, 2 ultimates; a
## loadout = 3 basics on Q / W / E + 1 ultimate on R.
func _test_hunter_skills() -> void:
	_check(HunterSkills.count() == 6, "the Hunter skill pool has six skills")
	_check(HunterSkills.BASIC_POOL.size() == 4 and HunterSkills.ULTIMATE_POOL.size() == 2,
		"four basic skills and two ultimates")
	for skill_id in HunterSkills.BASIC_POOL:
		_check(not HunterSkills.def(skill_id).is_ultimate(), "%s is a basic skill" % HunterSkills.def(skill_id).id)
	for skill_id in HunterSkills.ULTIMATE_POOL:
		_check(HunterSkills.def(skill_id).is_ultimate(), "%s is an ultimate" % HunterSkills.def(skill_id).id)
	## Every loadout costs exactly one point per level: 3 basics x 5 ranks + 1 ultimate x 3.
	for skill_id in HunterSkills.BASIC_POOL:
		_check(HunterSkills.def(skill_id).max_rank == 5, "%s has 5 ranks" % HunterSkills.def(skill_id).id)
	for skill_id in HunterSkills.ULTIMATE_POOL:
		_check(HunterSkills.def(skill_id).max_rank == 3, "%s has 3 ranks" % HunterSkills.def(skill_id).id)
	var total_ranks := 0
	for skill_id in HunterSkills.default_loadout():
		total_ranks += HunterSkills.def(skill_id).max_rank
	for index in HunterSkills.count():
		var skill := HunterSkills.def(index)
		if not _check(skill != null, "Hunter skill %d loads" % index):
			continue
		_check(skill.role == RoleConfig.Role.HUNTER, "%s is a Hunter skill" % skill.id)
		_check(skill.max_rank >= 1, "%s: max_rank >= 1" % skill.id)
		for table_name in ["cooldown_per_rank", "duration_per_rank", "value_per_rank", "secondary_per_rank", "extra_per_rank"]:
			var table: PackedFloat64Array = skill.get(table_name)
			_check(
				table.is_empty() or table.size() == skill.max_rank,
				"%s.%s has one entry per rank" % [skill.id, table_name]
			)
		for rank in range(1, skill.max_rank + 1):
			_check(skill.cooldown_at(rank) > 0.0, "%s rank %d has a cooldown" % [skill.id, rank])
		if skill.is_ultimate():
			_check(skill.unlock_levels.size() == skill.max_rank, "%s: one unlock level per rank" % skill.id)
			for i in range(1, skill.unlock_levels.size()):
				_check(skill.unlock_levels[i] > skill.unlock_levels[i - 1], "%s unlock levels ascend" % skill.id)
	_check(
		total_ranks == XpProgress.max_level(),
		"a loadout's ranks need exactly one point per level (%d ranks, max level %d)" % [total_ranks, XpProgress.max_level()]
	)


func _test_xp_curve() -> void:
	var curve := XpProgress.CURVE
	if not _check(curve != null, "xp_curve.tres loads"):
		return
	_check(curve.base_xp > 0.0 and curve.growth >= 1.0, "xp curve: base_xp > 0, growth >= 1")
	_check(curve.max_level >= 2, "xp curve: max_level >= 2")
	_check(
		curve.xp_per_damage_structure >= 0.0 and curve.xp_per_damage_structure <= curve.xp_per_damage_unit,
		"farming structures never pays more XP than hunting Runners"
	)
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

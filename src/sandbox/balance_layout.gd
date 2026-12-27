class_name SandboxBalanceLayout
extends RefCounted
## How the god-mode panel shows one balance file (docs/sandbox.README.md §4): which fields it
## offers, which it hides because the game does not read them, and the collapsible categories
## it groups them into.
##
## Why hiding matters: a field the game ignores looks exactly like one it uses. Editing
## `base_hp` while `hp_per_level` is filled, or the Runner's `move_speed` while its base stats
## set `movement_speed`, changes nothing in the match — the "my edit did nothing" trap, and the
## reason the same stat appeared twice. Each value is shown once, where it takes effect; the
## hidden ones stay reachable behind "Show hidden" with the reason.
##
## Nested StatBlocks (`base_stats`, `tower_base_stats`) are merged into the file's own
## categories: a Tower's damage sits under Combat next to its damage growth, not in a sheet of
## its own. Pure data, no UI — tests/sandbox/balance_layout_test checks it.

## Category order and titles. `icon` is a field name the UI turns into an icon.
const CATEGORIES := [
	{"id": "health", "title": "Health", "icon": "max_health"},
	{"id": "combat", "title": "Combat", "icon": "melee_damage"},
	{"id": "movement", "title": "Movement & senses", "icon": "movement_speed"},
	{"id": "defense", "title": "Defense", "icon": "defense"},
	{"id": "healing", "title": "Healing", "icon": "heal"},
	{"id": "growth", "title": "Growth per level", "icon": "level"},
	{"id": "economy", "title": "Economy", "icon": "crystal"},
	{"id": "cost", "title": "Cost", "icon": "cost"},
	{"id": "build", "title": "Build time", "icon": "level"},
	{"id": "general", "title": "General", "icon": ""},
]
## Per-level tables get a category of their own, in this order (others follow by name).
const TABLE_ORDER := ["hp_per_level", "cost_per_level", "build_seconds_per_level", "mine_output_per_level"]

## Readable names where capitalize() reads badly. Everything else: property.capitalize().
const LABELS := {
	"max_health": "Max health",
	"health_regeneration": "Health regen",
	"regen_delay_after_damage": "Regen delay after hit",
	"sanctuary_regen_multiplier": "Sanctuary regen",
	"critical_chance": "Crit chance",
	"critical_damage_multiplier": "Crit damage",
	"hp_per_level": "HP per level",
	"cost_per_level": "Cost per upgrade",
	"build_seconds_per_level": "Build time per level",
	"mine_output_per_level": "Output per level",
	"base_build_seconds": "Base build time",
	"tower_damage_growth": "Damage growth / level",
	"health_per_level": "Health / level",
	"melee_damage_per_level": "Melee damage / level",
	"regen_per_level": "Regen / level",
	"tower_projectile_speed": "Projectile speed",
	"cliff_jump_speed": "Cliff jump px/s (0 = none)",
	"cliff_jump_cooldown": "Cliff jump cooldown",
	"toughness_growth": "Toughness growth / level",
}

## Formula fields a filled table replaces (BuildingDef.hp_for_level & co. read the table first).
const REPLACED_BY_TABLE := {
	"hp_per_level": ["base_hp", "hp_growth"],
	"cost_per_level": ["base_cost", "cost_growth"],
	"build_seconds_per_level": ["base_build_seconds", "build_time_growth", "max_build_seconds"],
	"mine_output_per_level": ["mine_base_output", "mine_output_growth"],
}
## StatBlock fields no gameplay code reads, in any owner.
const STAT_UNUSED := {
	"luck": "unused since WP-32 (no random level-up cards)",
	"magic_damage": "no damage code reads it",
}
## StatBlock fields a Tower does not read (Building only reads damage, attack speed / range,
## and the combat rolls; its HP comes from the HP table).
const TOWER_STAT_UNUSED := {
	"max_health": "mirror of HP level 1 — tower HP comes from the HP per level table",
	"health_regeneration": "structures do not regenerate",
	"movement_speed": "towers do not move",
	"melee_damage": "towers fire ranged damage",
	"structure_damage": "towers do not attack structures",
}


## Every offered field of the file at `path`, nested StatBlocks merged in. One entry:
##   resource  the Resource the value lives on (the file, or its nested StatBlock)
##   property  property name;  label  readable name;  type  Variant.Type;  table  bool
##   hidden    "" when shown, else why the game ignores it
static func fields_of(path: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var root: Resource = load(path)
	if root == null:
		return result
	for owner in _owners(root):
		for field in SandboxBalanceCatalog.fields(owner):
			var property := str(field["name"])
			result.append({
				"resource": owner,
				"property": property,
				"label": label_of(property),
				"type": int(field["type"]),
				"table": bool(field["table"]),
				"hidden": hidden_reason(root, owner, property),
			})
	return result


## The categories of `path` in display order, empty ones dropped. One entry:
##   id, title, icon, table (bool), fields (shown entries of fields_of)
static func categories_of(path: String) -> Array[Dictionary]:
	var by_id := {}
	var tables: Array[Dictionary] = []
	for field in fields_of(path):
		if not str(field["hidden"]).is_empty():
			continue
		if bool(field["table"]):
			var property := str(field["property"])
			tables.append({
				"id": property, "title": str(field["label"]), "icon": property,
				"table": true, "fields": [field],
			})
			continue
		var id := category_of(str(field["property"]))
		if not by_id.has(id):
			by_id[id] = []
		(by_id[id] as Array).append(field)
	tables.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _table_rank(str(a["id"])) < _table_rank(str(b["id"])))
	var result: Array[Dictionary] = []
	for category in CATEGORIES:
		var id := str(category["id"])
		## Tables sit after the single values a player tunes most, before economy and cost.
		if id == "economy":
			result.append_array(tables)
		if not by_id.has(id):
			continue
		var entry: Dictionary = category.duplicate()
		entry["table"] = false
		entry["fields"] = by_id[id]
		result.append(entry)
	return result


## Shown-but-ignored fields of `path`: [{label, property, reason}].
static func hidden_of(path: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for field in fields_of(path):
		if not str(field["hidden"]).is_empty():
			result.append({
				"label": str(field["label"]),
				"property": str(field["property"]),
				"reason": str(field["hidden"]),
			})
	return result


## Why the game ignores `property` on `owner` (the file `root` or one of its StatBlocks);
## "" when the field takes effect.
static func hidden_reason(root: Resource, owner: Resource, property: String) -> String:
	if owner is StatBlock:
		if STAT_UNUSED.has(property):
			return str(STAT_UNUSED[property])
		if root is BuildingDef and TOWER_STAT_UNUSED.has(property):
			return str(TOWER_STAT_UNUSED[property])
		if root is RoleConfig and property == "attack_range":
			return "units use the role's Attack range"
		return ""
	if root is BuildingDef:
		for table in REPLACED_BY_TABLE:
			var filled: Variant = root.get(table)
			if filled != null and filled.size() > 0 and (REPLACED_BY_TABLE[table] as Array).has(property):
				return "replaced by the %s table" % label_of(str(table))
	if root is RoleConfig:
		var stats := (root as RoleConfig).base_stats
		if stats != null and property == "move_speed":
			return "dead: Movement speed in the base stats wins"
		if stats != null and property == "attack_interval" and stats.attack_speed > 0.0:
			return "dead: Attack speed in the base stats wins"
	return ""


## Category id of a single (non-table) field, from its name. First rule that fits wins, so the
## specific ones come first ("health_per_level" is growth, "heal_radius" is healing).
static func category_of(property: String) -> String:
	var p := property.to_lower()
	var tokens := p.split("_")
	if p.ends_with("_per_level") or (p.ends_with("_growth") and p.begins_with("tower_")):
		return "growth"
	if p.begins_with("heal_"):
		return "healing"
	## Before combat: "hunter_crystals_per_damage" is income, not damage.
	if _has_any(p, ["mine_", "crystal", "bounty", "income", "refund", "reward"]):
		return "economy"
	if _has_any(p, ["shield", "defense", "armor"]):
		return "defense"
	if p.contains("regen") or p.contains("health") or tokens.has("hp"):
		return "health"
	if _has_any(p, ["damage", "crit", "lifesteal", "attack", "projectile"]):
		return "combat"
	if _has_any(p, ["speed", "cliff_jump", "vision", "acquisition", "body_radius", "range"]):
		return "movement"
	if p.contains("build"):
		return "build"
	if _has_any(p, ["cost", "price"]):
		return "cost"
	return "general"


static func label_of(property: String) -> String:
	if LABELS.has(property):
		return str(LABELS[property])
	## Sentence case, like the hand-written labels: "Lifesteal chance", not "Lifesteal Chance".
	var words := property.capitalize().split(" ")
	for index in range(1, words.size()):
		if words[index].length() > 1 and words[index] != words[index].to_upper():
			words[index] = words[index].to_lower()
	return " ".join(words)


## Short unit shown after a value: "s", "px", "px/s", "×" or "".
static func unit_of(property: String) -> String:
	var p := property.to_lower()
	if p.ends_with("_speed") and p != "attack_speed":
		return "px/s"
	if p == "attack_speed":
		return "/s"
	if _has_any(p, ["seconds", "delay", "interval", "duration"]):
		return "s"
	## "ranged_damage" is damage, not a distance.
	if _has_any(p, ["radius", "range"]) and not "damage" in p:
		return "px"
	if _has_any(p, ["growth", "multiplier"]):
		return "×"
	return ""


## One-line summary of a closed table: "12 levels · 240 → 6.5k".
static func table_summary(values: Variant) -> String:
	if values == null or values.size() == 0:
		return "empty"
	return "%d levels · %s → %s" % [values.size(), short_number(float(values[0])), short_number(float(values[values.size() - 1]))]


static func short_number(value: float) -> String:
	if absf(value) >= 1000.0:
		return ("%.2f" % (value / 1000.0)).rstrip("0").rstrip(".") + "k"
	if is_equal_approx(value, roundf(value)):
		return str(int(roundf(value)))
	return ("%.2f" % value).rstrip("0").rstrip(".")


## The file and the StatBlocks nested in it (SandboxBalanceCatalog.NESTED_FIELDS).
static func _owners(root: Resource) -> Array[Resource]:
	var owners: Array[Resource] = [root]
	for property in SandboxBalanceCatalog.NESTED_FIELDS:
		if property in root and root.get(property) is Resource:
			owners.append(root.get(property) as Resource)
	return owners


static func _has_any(text: String, keys: Array) -> bool:
	for key in keys:
		if text.contains(str(key)):
			return true
	return false


static func _table_rank(property: String) -> int:
	var index := TABLE_ORDER.find(property)
	return index if index >= 0 else TABLE_ORDER.size()

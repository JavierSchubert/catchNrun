class_name SandboxBalanceCatalog
extends RefCounted
## Discovers every tunable number under res://balance/ for the sandbox balance editor
## (docs/sandbox.README.md).
##
## Nothing is listed by hand. The catalog walks the balance directory, loads each .tres and
## reads its @export fields through get_property_list(). That has two consequences worth
## keeping:
##   * a balance field added to BuildingDef / RoleConfig / SkillDef / ... shows up in the editor
##     by itself, so the tool cannot silently fall behind the data;
##   * BuildingDef._validate_property already hides the fields of other kinds from the
##     Inspector, and since the filter runs in-game too, a Crystal Mine sheet shows no tower
##     fields here either. The filter has one owner, not two.
##
## load() returns the instance from Godot's resource cache — the very same object gameplay
## reads through preload() in ConstructionManager, HunterSkills, ShopCatalog and friends. That
## is what makes an edit here take effect without a restart (see SandboxBalanceTuner).

const ROOT := "res://balance"

## Property types offered for editing. Ids, display names and colours are not balance.
const NUMERIC_TYPES := [TYPE_FLOAT, TYPE_INT, TYPE_BOOL]
const TABLE_TYPES := [
	TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_INT32_ARRAY
]

## Sub-resource fields opened as a sheet of their own, so a StatBlock inside a RoleConfig or a
## BuildingDef is editable too. Property name -> label suffix.
const NESTED_FIELDS := {
	"base_stats": "base stats",
	"tower_base_stats": "base stats",
}

## Directory under res://balance/ -> group label shown in the editor. Unlisted directories
## fall back to their capitalized name, so a new folder still lands somewhere sensible.
const GROUP_LABELS := {
	"rules": "Rules",
	"buildings": "Buildings",
	"units": "Units",
	"skills": "Skills",
	"shop": "Shop",
	"shop/items": "Shop items",
	"research": "Research",
	"progression": "Progression",
}


## Every tunable sheet, grouped and sorted. One entry:
##   key       stable id, "<path>" or "<path>::<nested property>"
##   group     group label (see GROUP_LABELS)
##   label     sheet label inside the group
##   path      the .tres the sheet lives in (also for a nested sheet)
##   resource  the live Resource instance gameplay reads
static func sheets() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for path in tres_files(ROOT):
		var resource: Resource = load(path)
		if resource == null:
			continue
		var group := group_of(path)
		var label := label_of(path)
		result.append({
			"key": path,
			"group": group,
			"label": label,
			"path": path,
			"resource": resource,
		})
		for nested in _nested_of(resource):
			result.append({
				"key": "%s::%s" % [path, nested["property"]],
				"group": group,
				"label": "%s — %s" % [label, nested["suffix"]],
				"path": path,
				"resource": nested["resource"],
			})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _before(a, b))
	return result


## Editable fields of `resource`, in declaration order. One entry:
##   name   property name
##   label  humanized name
##   type   Variant.Type
##   table  true for a per-level / per-rank array (edited entry by entry)
static func fields(resource: Resource) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if resource == null:
		return result
	for property in resource.get_property_list():
		if not _is_editable(property):
			continue
		var type := int(property["type"])
		result.append({
			"name": str(property["name"]),
			"label": str(property["name"]).capitalize(),
			"type": type,
			"table": TABLE_TYPES.has(type),
		})
	return result


## A field is offered when it is a script variable that is stored, numeric or a numeric table,
## and still shown in the Inspector (BuildingDef hides the fields of other kinds).
static func _is_editable(property: Dictionary) -> bool:
	var usage := int(property["usage"])
	if usage & PROPERTY_USAGE_SCRIPT_VARIABLE == 0:
		return false
	if usage & PROPERTY_USAGE_STORAGE == 0:
		return false
	if usage & PROPERTY_USAGE_EDITOR == 0:
		return false
	## An enum (BuildingDef.kind, RoleConfig.role, ...) is identity, not balance: editing the
	## number would turn a Tower into a Wall.
	if int(property["hint"]) == PROPERTY_HINT_ENUM:
		return false
	var type := int(property["type"])
	return NUMERIC_TYPES.has(type) or TABLE_TYPES.has(type)


## Sub-resource sheets of `resource` (NESTED_FIELDS that actually hold a Resource).
static func _nested_of(resource: Resource) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for property_name in NESTED_FIELDS.keys():
		if not (property_name in resource):
			continue
		var value: Variant = resource.get(property_name)
		if value is Resource:
			result.append({
				"property": property_name,
				"suffix": str(NESTED_FIELDS[property_name]),
				"resource": value as Resource,
			})
	return result


## Search rule shared by the F2 editor and the god-mode Values tab: a sheet matches a
## lower-case `filter` when its label, its group or any of its field names contains it.
static func sheet_matches(sheet: Dictionary, filter: String) -> bool:
	if filter.is_empty():
		return true
	if filter in str(sheet["label"]).to_lower() or filter in str(sheet["group"]).to_lower():
		return true
	for field in fields(sheet["resource"] as Resource):
		if filter in str(field["name"]).to_lower():
			return true
	return false


## Group label for a balance file, from the directory it sits in.
static func group_of(path: String) -> String:
	var relative := path.trim_prefix(ROOT + "/").get_base_dir()
	if relative.is_empty():
		return "Balance"
	if GROUP_LABELS.has(relative):
		return str(GROUP_LABELS[relative])
	return relative.replace("/", " ").capitalize()


## Sheet label for a balance file: its file name, humanized.
static func label_of(path: String) -> String:
	return path.get_file().get_basename().capitalize()


## Every .tres under `dir_path`, recursively, sorted. Mirrors
## tests/balance/balance_data_test._tres_files so both see the same set of files.
static func tres_files(dir_path: String) -> PackedStringArray:
	var found := PackedStringArray()
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return found
	for file in dir.get_files():
		## Exported builds keep .tres as .tres; an imported remap would end in .remap.
		if file.ends_with(".tres"):
			found.append(dir_path.path_join(file))
	for sub in dir.get_directories():
		found.append_array(tres_files(dir_path.path_join(sub)))
	found.sort()
	return found


## Groups in the order GROUP_LABELS lists them, unknown ones last.
static func _before(a: Dictionary, b: Dictionary) -> bool:
	var rank_a := _group_rank(str(a["group"]))
	var rank_b := _group_rank(str(b["group"]))
	if rank_a != rank_b:
		return rank_a < rank_b
	return str(a["key"]) < str(b["key"])


static func _group_rank(group: String) -> int:
	var index := 0
	for key in GROUP_LABELS.keys():
		if str(GROUP_LABELS[key]) == group:
			return index
		index += 1
	return index

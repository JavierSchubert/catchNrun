class_name SandboxBalanceTuner
extends RefCounted
## Changes balance values at runtime for the sandbox balance editor (docs/sandbox.README.md).
##
## How a change reaches the game: every balance value is read from a Resource that gameplay
## holds through preload()/load(), and both go through the same resource cache. Writing to that
## instance therefore changes what every later read returns — the next build cost, the next
## tower shot, the next mine tick. Nothing is copied anywhere, so there is no second source of
## truth that could disagree with balance/.
##
## Two kinds of value need help beyond the write, and apply_live() does both:
##   * values baked into a living entity at spawn (a structure's max HP, a unit's stat sheet)
##     are re-seeded from the def;
##   * values cached in a static (CombatDamage's defense constant) are invalidated.
##
## Every first write of a field snapshots the value loaded from disk, so reset() / reset_all()
## restore the shipped balance exactly, and save_to_disk() is the only thing that ever touches
## a .tres file.

## Snapshot of the on-disk value of every field written so far:
##   { "<resource instance id>:<property>": {"resource": Resource, "property": String,
##     "value": Variant, "path": String} }
static var _originals: Dictionary = {}
## Bumped by every write, reset and save, so a view can tell that a value changed even when the
## number of changed fields did not (a second edit of the same field).
static var _revision := 0


## See _revision.
static func revision() -> int:
	return _revision


## Current value of `property` on `resource`.
static func value_of(resource: Resource, property: String) -> Variant:
	return resource.get(property) if resource != null else null


## Writes `value` and makes it take effect. `path` is the .tres the resource belongs to (used
## by save_to_disk and the change list). Returns false when nothing was written.
static func set_value(
	resource: Resource, property: String, value: Variant, path: String, tree: SceneTree = null
) -> bool:
	if resource == null or not (property in resource):
		return false
	var current: Variant = resource.get(property)
	if typeof(current) == typeof(value) and current == value:
		return false
	_remember(resource, property, path)
	resource.set(property, value)
	_revision += 1
	apply_live(tree)
	return true


## Writes one entry of a per-level / per-rank table (cost_per_level[2], value_per_rank[0], ...).
static func set_table_entry(
	resource: Resource,
	property: String,
	index: int,
	value: float,
	path: String,
	tree: SceneTree = null
) -> bool:
	if resource == null or not (property in resource):
		return false
	var table: Variant = resource.get(property)
	if not _is_table(table) or index < 0 or index >= table.size():
		return false
	if is_equal_approx(float(table[index]), value):
		return false
	_remember(resource, property, path)
	## Tables are value types in GDScript: edit a copy, then assign it back.
	var copy: Variant = table.duplicate()
	copy[index] = value
	resource.set(property, copy)
	_revision += 1
	apply_live(tree)
	return true


## True when `property` differs from what was loaded from disk.
static func is_changed(resource: Resource, property: String) -> bool:
	var key := _key(resource, property)
	if not _originals.has(key):
		return false
	return resource.get(property) != _originals[key]["value"]


## The on-disk value of `property` once it has been written, else null (never edited).
static func original_of(resource: Resource, property: String) -> Variant:
	var key := _key(resource, property)
	return _originals[key]["value"] if _originals.has(key) else null


## Puts `property` back to its on-disk value.
static func reset(resource: Resource, property: String, tree: SceneTree = null) -> bool:
	var key := _key(resource, property)
	if not _originals.has(key):
		return false
	resource.set(property, _originals[key]["value"])
	_originals.erase(key)
	_revision += 1
	apply_live(tree)
	return true


## Puts every edited field back to its on-disk value.
static func reset_all(tree: SceneTree = null) -> int:
	var count := 0
	for key in _originals.keys():
		var entry: Dictionary = _originals[key]
		var resource: Resource = entry["resource"]
		if resource == null:
			continue
		resource.set(str(entry["property"]), entry["value"])
		count += 1
	_originals.clear()
	_revision += 1
	apply_live(tree)
	return count


## Fields that currently differ from disk, as {"path", "property", "from", "to"} — the change
## list the editor shows and save_to_disk() writes.
static func changes() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for key in _originals.keys():
		var entry: Dictionary = _originals[key]
		var resource: Resource = entry["resource"]
		if resource == null:
			continue
		var now: Variant = resource.get(str(entry["property"]))
		if now == entry["value"]:
			continue
		result.append({
			"path": str(entry["path"]),
			"property": str(entry["property"]),
			"from": entry["value"],
			"to": now,
		})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["path"] != b["path"]:
			return a["path"] < b["path"]
		return a["property"] < b["property"]
	)
	return result


static func change_count() -> int:
	return changes().size()


## Writes every changed .tres back to disk and clears the change list. Only works where
## res:// is a real directory (editor / a build run from the project), never in an exported
## game; returns the paths written, empty when nothing could be saved.
##
## Saving is deliberately a separate, explicit step: a sandbox session is for trying numbers
## out, and most tries should not end up in the repository.
static func save_to_disk() -> PackedStringArray:
	var written := PackedStringArray()
	var paths := {}
	for change in changes():
		paths[str(change["path"])] = true
	for path in paths.keys():
		var resource: Resource = load(str(path))
		if resource == null:
			continue
		var err: Error = ResourceSaver.save(resource, str(path))
		if err != OK:
			push_error("Sandbox: could not save %s: %s" % [path, error_string(err)])
			continue
		written.append(str(path))
		GameLog.info("SANDBOX", "balance saved to %s" % path)
	if not written.is_empty():
		_originals.clear()
		_revision += 1
	return written


## Makes the current balance values visible to things that already read them once:
## invalidates static caches and re-seeds living structures and units from their def.
## Safe to call with a null tree (headless tests) — then only the caches are refreshed.
static func apply_live(tree: SceneTree) -> void:
	CombatDamage.invalidate_cache()
	if tree == null:
		return
	for node in tree.get_nodes_in_group("buildings"):
		if node.has_method("debug_refresh_from_def"):
			node.call("debug_refresh_from_def")
	for node in tree.get_nodes_in_group("units"):
		if node.has_method("debug_refresh_from_config"):
			node.call("debug_refresh_from_config")


static func _remember(resource: Resource, property: String, path: String) -> void:
	var key := _key(resource, property)
	if _originals.has(key):
		return
	var value: Variant = resource.get(property)
	_originals[key] = {
		"resource": resource,
		"property": property,
		## Tables are value types; duplicate() keeps a later edit from changing the snapshot.
		"value": value.duplicate() if _is_table(value) else value,
		"path": path,
	}


static func _key(resource: Resource, property: String) -> String:
	if resource == null:
		return ":" + property
	return "%d:%s" % [resource.get_instance_id(), property]


static func _is_table(value: Variant) -> bool:
	return SandboxBalanceCatalog.TABLE_TYPES.has(typeof(value))

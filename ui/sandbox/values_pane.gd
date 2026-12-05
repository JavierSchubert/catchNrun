class_name SandboxValuesPane
extends VBoxContainer
## The values of ONE balance file as collapsible categories (SandboxValueSection), followed by
## the fields the game ignores ("Show hidden") and a footer: where the edit is live, how many
## values differ from the .tres, Reset file, Save to .tres.
##
## Shared by the god-mode Inspect tab (narrow, follows the selection) and the All values tab
## (wide, picked from a list), so both show a value the same way and write it the same way —
## through SandboxBalanceTuner.

signal status(text: String)

const HINT_COLOR := GodModeStyle.HINT
const LIVE_COLOR := GodModeStyle.GREEN
const CHANGED_COLOR := GodModeStyle.AMBER

var _path := ""
var _filter := ""
var _columns := 4
var _show_hidden := false
## SandboxBalanceTuner.revision() the rows show; an edit made elsewhere re-reads them.
var _seen_revision := -1

var _sections_box: VBoxContainer
var _hidden_button: Button
var _hidden_box: VBoxContainer
var _live_label: Label
var _changes_label: Label


func _init(columns := 4) -> void:
	_columns = columns


func _ready() -> void:
	add_theme_constant_override("separation", 6)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sections_box = VBoxContainer.new()
	_sections_box.name = "Sections"
	_sections_box.add_theme_constant_override("separation", 6)
	add_child(_sections_box)

	_hidden_button = Button.new()
	_hidden_button.flat = true
	_hidden_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_hidden_button.focus_mode = Control.FOCUS_NONE
	_hidden_button.icon = GodModeStyle.icon("eye", GodModeStyle.HINT, 14, 1.0)
	_hidden_button.add_theme_font_size_override("font_size", 12)
	_hidden_button.add_theme_color_override("font_color", HINT_COLOR)
	_hidden_button.add_theme_color_override("font_hover_color", GodModeStyle.TEXT)
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		_hidden_button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_hidden_button.pressed.connect(func() -> void:
		_show_hidden = not _show_hidden
		_rebuild_hidden()
	)
	add_child(_hidden_button)
	_hidden_box = VBoxContainer.new()
	_hidden_box.add_theme_constant_override("separation", 2)
	add_child(_hidden_box)

	add_child(HSeparator.new())
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	add_child(footer)
	var dot := Label.new()
	dot.text = "●"
	dot.add_theme_font_size_override("font_size", 10)
	dot.add_theme_color_override("font_color", LIVE_COLOR)
	footer.add_child(dot)
	_live_label = Label.new()
	_live_label.add_theme_font_size_override("font_size", 12)
	_live_label.add_theme_color_override("font_color", LIVE_COLOR)
	_live_label.clip_text = true
	_live_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(_live_label)
	_changes_label = Label.new()
	_changes_label.add_theme_font_size_override("font_size", 12)
	_changes_label.add_theme_color_override("font_color", CHANGED_COLOR)
	footer.add_child(_changes_label)
	var reset := _button(footer, "Reset", _reset_file)
	reset.tooltip_text = "Put every value of this file back to the one in its .tres."
	var save := GodModeStyle.primary(_button(footer, "Save to .tres", _save))
	save.tooltip_text = "Write every changed value into its balance file. Only works when res:// is a real folder."
	_rebuild()


## Shows `path` (a res://balance/... .tres). `filter` (lower case) narrows to matching fields
## and opens their categories; empty shows everything.
func show_file(path: String, filter := "") -> void:
	if path == _path and filter == _filter:
		return
	_path = path
	_filter = filter
	if is_node_ready():
		_rebuild()


func current_path() -> String:
	return _path


## Per frame while visible: live count, and a re-read when something else edited a value.
func refresh() -> void:
	if _path.is_empty():
		return
	if SandboxBalanceTuner.revision() != _seen_revision:
		_seen_revision = SandboxBalanceTuner.revision()
		for section in _sections_box.get_children():
			if section is SandboxValueSection:
				(section as SandboxValueSection).refresh_values()
		_refresh_changes()
	_live_label.text = live_text(_path, get_tree())


## "Live on 4 Towers" — the placed copies an edit of `path` reaches right now.
static func live_text(path: String, tree: SceneTree) -> String:
	if tree == null:
		return ""
	var resource: Resource = load(path)
	var count := 0
	var noun := ""
	for node in tree.get_nodes_in_group("buildings"):
		if node is Building and (node as Building).def == resource:
			count += 1
			noun = (node as Building).def.display_name
	for node in tree.get_nodes_in_group("units"):
		if node is Unit and (node as Unit).config == resource:
			count += 1
			noun = GameManager.role_label((node as Unit).role())
	if count == 0:
		if resource is BuildingDef or resource is RoleConfig:
			return "None on the map — applies to the next one"
		return "Applies to the next read"
	return "Live on %d %s%s" % [count, noun, "" if count == 1 else "s"]


func _rebuild() -> void:
	for child in _sections_box.get_children():
		_sections_box.remove_child(child)
		child.queue_free()
	_seen_revision = SandboxBalanceTuner.revision()
	if _path.is_empty():
		_hint(_sections_box, "Select something in the world, or pick a file in All values.")
		_rebuild_hidden()
		_refresh_changes()
		return
	var shown := 0
	for category in SandboxBalanceLayout.categories_of(_path):
		var matched := _matching(category)
		if matched.is_empty():
			continue
		shown += 1
		var section := SandboxValueSection.new().setup(_path, matched, _columns, not _filter.is_empty())
		section.edited.connect(func(text: String) -> void:
			_seen_revision = SandboxBalanceTuner.revision()
			_refresh_changes()
			status.emit("Balance: %s" % text)
		)
		_sections_box.add_child(section)
	if shown == 0:
		_hint(_sections_box, "No value matches \"%s\"." % _filter)
	_rebuild_hidden()
	_refresh_changes()


## `category` narrowed to the fields matching the filter (all of them without one).
func _matching(category: Dictionary) -> Dictionary:
	if _filter.is_empty() or _filter in str(category["title"]).to_lower():
		return category
	var fields: Array = []
	for field in category["fields"]:
		if _filter in str(field["label"]).to_lower() or _filter in str(field["property"]).to_lower():
			fields.append(field)
	if fields.is_empty():
		return {}
	var narrowed := category.duplicate()
	narrowed["fields"] = fields
	return narrowed


func _rebuild_hidden() -> void:
	for child in _hidden_box.get_children():
		_hidden_box.remove_child(child)
		child.queue_free()
	var hidden: Array = SandboxBalanceLayout.hidden_of(_path) if not _path.is_empty() else []
	_hidden_button.visible = not hidden.is_empty()
	_hidden_button.text = "%s %d field%s hidden — the game does not read them" % [
		"Hide" if _show_hidden else "Show", hidden.size(), "" if hidden.size() == 1 else "s"
	]
	_hidden_box.visible = _show_hidden
	if not _show_hidden:
		return
	for entry in hidden:
		var label := Label.new()
		label.text = "%s — %s" % [str(entry["label"]), str(entry["reason"])]
		label.tooltip_text = str(entry["property"])
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_size_override("font_size", 12)
		label.add_theme_color_override("font_color", HINT_COLOR)
		_hidden_box.add_child(label)


func _refresh_changes() -> void:
	var count := 0
	for change in SandboxBalanceTuner.changes():
		if str(change["path"]) == _path:
			count += 1
	_changes_label.text = "%d changed" % count if count > 0 else ""


func _reset_file() -> void:
	var count := 0
	for field in SandboxBalanceLayout.fields_of(_path):
		if SandboxBalanceTuner.reset(field["resource"] as Resource, str(field["property"]), get_tree()):
			count += 1
	_rebuild()
	status.emit("Balance: %d value(s) of %s back to the .tres." % [count, SandboxBalanceCatalog.label_of(_path)])


func _save() -> void:
	var written := SandboxBalanceTuner.save_to_disk()
	_rebuild()
	if written.is_empty():
		status.emit("Nothing saved — no changes, or res:// is read-only in this build.")
	else:
		status.emit("Saved %d file(s): %s. Check git diff (see docs/sandbox.README.md)." % [
			written.size(), ", ".join(Array(written).map(func(p: String) -> String: return p.get_file()))
		])


func _hint(parent: Node, text: String) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", HINT_COLOR)
	parent.add_child(label)


func _button(parent: Node, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 30)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(func() -> void:
		SoundManager.play_ui()
		callback.call()
	)
	parent.add_child(button)
	return button

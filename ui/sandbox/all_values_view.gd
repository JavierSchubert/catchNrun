class_name SandboxAllValuesView
extends HBoxContainer
## "All values" tab of the god-mode panel (docs/sandbox.README.md §4), opened with F2: every
## file under res://balance/, for the values no entity on the map leads to (Economy, Match,
## Skills, Shop, Research ...) and for a search across all of them.
##
##   Left:  search over files and field names, the files in collapsible groups (Rules,
##          Buildings, Units, ...). Discovered at runtime by SandboxBalanceCatalog.
##   Right: the chosen file as the same collapsible categories the Inspect tab shows
##          (SandboxValuesPane), wider: tables in 4 columns. "Reset all" puts every edited
##          value of every file back.

signal status(text: String)

const LIST_WIDTH := 240.0
const ACCENT := GodModeStyle.HINT
const CHANGED_COLOR := GodModeStyle.AMBER
## File-list group (SandboxBalanceCatalog.group_of, lower case) -> line icon of its files.
const GROUP_ICONS := {
	"buildings": "tower",
	"units": "users",
	"skills": "zap",
	"shop": "crystal",
	"shop items": "crystal",
	"research": "flask",
	"progression": "trend",
	"rules": "grid",
}

var _filter := ""
var _path := ""
var _search: LineEdit
var _tree: Tree
var _title: Label
var _reset_all_button: Button
var _pane: SandboxValuesPane
var _seen_revision := -1


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL

	var list_card := PanelContainer.new()
	list_card.custom_minimum_size = Vector2(LIST_WIDTH, 0)
	list_card.add_theme_stylebox_override("panel", GodModeStyle.box(GodModeStyle.CARD, GodModeStyle.CARD_BORDER, 8, 8.0, 8.0))
	add_child(list_card)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 6)
	list_card.add_child(left)
	_search = LineEdit.new()
	_search.placeholder_text = "Search files and fields…"
	_search.clear_button_enabled = true
	_search.right_icon = GodModeStyle.icon("search", GodModeStyle.HINT, 14, 1.0)
	_search.text_changed.connect(func(text: String) -> void:
		_filter = text.strip_edges().to_lower()
		_rebuild_tree()
		_show_path(_path)
	)
	left.add_child(_search)
	_tree = Tree.new()
	_tree.hide_root = true
	_tree.set_column_expand(0, true)
	_tree.add_theme_constant_override("icon_max_width", 14)
	_tree.allow_reselect = true
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree.item_selected.connect(func() -> void:
		var item := _tree.get_selected()
		if item != null and item.get_metadata(0) != null:
			_show_path(str(item.get_metadata(0)))
	)
	left.add_child(_tree)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	add_child(right)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	right.add_child(head)
	_title = Label.new()
	_title.add_theme_font_override("font", GodModeStyle.bold_font())
	_title.add_theme_font_size_override("font_size", 15)
	_title.clip_text = true
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	_reset_all_button = Button.new()
	_reset_all_button.text = "Reset all"
	_reset_all_button.tooltip_text = "Put every edited value of every balance file back to its .tres."
	_reset_all_button.focus_mode = Control.FOCUS_NONE
	_reset_all_button.custom_minimum_size = Vector2(0, 30)
	_reset_all_button.icon = GodModeStyle.icon("restart", GodModeStyle.FIELD_ICON, 14)
	_reset_all_button.pressed.connect(func() -> void:
		SoundManager.play_ui()
		var count := SandboxBalanceTuner.reset_all(get_tree())
		GameLog.info("SANDBOX", "balance: %d field(s) reset" % count)
		status.emit("Balance: %d value(s) back to the .tres files." % count)
	)
	head.add_child(_reset_all_button)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	_pane = SandboxValuesPane.new(4)
	_pane.status.connect(func(text: String) -> void: status.emit(text))
	scroll.add_child(_pane)

	var files := SandboxBalanceCatalog.tres_files(SandboxBalanceCatalog.ROOT)
	_path = "res://balance/buildings/tower.tres" if files.has("res://balance/buildings/tower.tres") \
		else (files[0] if not files.is_empty() else "")
	_rebuild_tree()
	_show_path(_path)


## Opens `path` (e.g. the file the Inspect tab shows when F2 is pressed).
func open_file(path: String) -> void:
	if path.is_empty():
		return
	_filter = ""
	if _search != null:
		_search.text = ""
	_rebuild_tree()
	_show_path(path)


func current_path() -> String:
	return _path


## Per frame while visible.
func refresh() -> void:
	_pane.refresh()
	if SandboxBalanceTuner.revision() != _seen_revision:
		_seen_revision = SandboxBalanceTuner.revision()
		_rebuild_tree()


func _show_path(path: String) -> void:
	_path = path
	_title.text = "%s  ·  %s" % [SandboxBalanceCatalog.label_of(path), path.trim_prefix("res://")] \
		if not path.is_empty() else "No file"
	## A search that names the file shows all of it; otherwise only the matching fields.
	var names_file := _filter.is_empty() or _filter in SandboxBalanceCatalog.label_of(path).to_lower() \
		or _filter in SandboxBalanceCatalog.group_of(path).to_lower()
	_pane.show_file(path, "" if names_file else _filter)


## Files grouped like SandboxBalanceCatalog orders them; a file shows when it or one of its
## fields matches the search. Groups fold; an edited file gets a "•" and amber text.
func _rebuild_tree() -> void:
	if _tree == null:
		return
	var changed := {}
	for change in SandboxBalanceTuner.changes():
		changed[str(change["path"])] = true
	var collapsed := {}
	var root_item := _tree.get_root()
	if root_item != null:
		for group_item in root_item.get_children():
			collapsed[group_item.get_text(0)] = group_item.collapsed
	_tree.clear()
	var root := _tree.create_item()
	var groups := {}
	var seen := {}
	for sheet in SandboxBalanceCatalog.sheets():
		var path := str(sheet["path"])
		if seen.has(path):
			continue
		if not _file_matches(path):
			continue
		seen[path] = true
		var group := str(sheet["group"])
		if not groups.has(group):
			var group_item := _tree.create_item(root)
			group_item.set_text(0, group.to_upper())
			group_item.set_custom_color(0, ACCENT)
			group_item.set_custom_font_size(0, 11)
			group_item.set_selectable(0, false)
			group_item.collapsed = bool(collapsed.get(group.to_upper(), false)) and _filter.is_empty()
			groups[group] = group_item
		var item := _tree.create_item(groups[group])
		var label := SandboxBalanceCatalog.label_of(path)
		item.set_text(0, ("• " + label) if changed.has(path) else label)
		if changed.has(path):
			item.set_custom_color(0, CHANGED_COLOR)
		item.set_metadata(0, path)
		item.set_icon(0, GodModeStyle.icon(str(GROUP_ICONS.get(group.to_lower(), "log")),
			CHANGED_COLOR if changed.has(path) else GodModeStyle.FIELD_ICON, 14))
		if path == _path:
			item.select(0)


func _file_matches(path: String) -> bool:
	if _filter.is_empty():
		return true
	if _filter in SandboxBalanceCatalog.label_of(path).to_lower() \
			or _filter in SandboxBalanceCatalog.group_of(path).to_lower():
		return true
	for field in SandboxBalanceLayout.fields_of(path):
		if _filter in str(field["property"]).to_lower() or _filter in str(field["label"]).to_lower():
			return true
	return false

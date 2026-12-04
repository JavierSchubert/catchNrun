class_name SandboxInspectViewPrototype
extends VBoxContainer
## BACKUP (prototype): the god-mode panel as committed in 228f8bf, before the restyle.
## Not used unless project.godot's Sandbox autoload points at sandbox_panel_prototype.tscn.
## "Inspect" tab of the god-mode panel (docs/sandbox.README.md §4): what you clicked in the
## world — its actions on top, its balance values below as collapsible categories.
##
##   * Header: icon, name and level, the balance file; "Follow selection" (on by default) keeps
##     it on whatever you select, off pins the current entity.
##   * Actions act on this one entity only (heal, destroy, Hunter level / skills, training-dummy
##     dials) and never touch balance.
##   * Values (SandboxValuesPanePrototype) are the balance file the entity reads: an edit applies to every
##     entity of the kind, live, and can be saved. Every other file is in the All values tab.
## With nothing selected it shows the character you play.

signal status(text: String)

const HINT_COLOR := Color(0.6, 0.66, 0.74)
const TITLE_COLOR := Color(0.95, 0.96, 0.98)
const SKULL_ICON := "res://assets/sprites/ui/skull.png"
const LEVEL_ICON := "res://assets/sprites/ui/level_3.png"
const RUNNER_ICON := "res://assets/sprites/units/Player_1.png"
const HUNTER_ICON := "res://assets/sprites/units/Enemy_1.png"

var _follow := true
var _subject: Node = null
var _subject_id := -1
var _filter := ""

var _icon: TextureRect
var _title: Label
var _path_label: Label
var _follow_check: CheckBox
var _actions_box: VBoxContainer
var _live_label: Label ## per-frame readout (HP, level, dummy DPS)
var _search: LineEdit
var _pane: SandboxValuesPanePrototype


func _ready() -> void:
	add_theme_constant_override("separation", 8)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	add_child(head)
	_icon = TextureRect.new()
	_icon.custom_minimum_size = Vector2(36, 36)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(_icon)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 0)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(names)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 16)
	_title.add_theme_color_override("font_color", TITLE_COLOR)
	_title.clip_text = true
	names.add_child(_title)
	_path_label = Label.new()
	_path_label.add_theme_font_size_override("font_size", 11)
	_path_label.add_theme_color_override("font_color", HINT_COLOR)
	_path_label.clip_text = true
	names.add_child(_path_label)
	_follow_check = CheckBox.new()
	_follow_check.text = "Follow selection"
	_follow_check.tooltip_text = "On: show whatever you select in the world. Off: keep this one."
	_follow_check.focus_mode = Control.FOCUS_NONE
	_follow_check.button_pressed = true
	_follow_check.toggled.connect(func(on: bool) -> void:
		_follow = on
		if on:
			_subject_id = -1 ## re-read the selection on the next refresh
	)
	head.add_child(_follow_check)

	_actions_box = VBoxContainer.new()
	_actions_box.add_theme_constant_override("separation", 6)
	add_child(_actions_box)

	_search = LineEdit.new()
	_search.placeholder_text = "Filter fields…  (e.g. speed)"
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(text: String) -> void:
		_filter = text.strip_edges().to_lower()
		_pane.show_file(_pane.current_path(), _filter)
	)
	add_child(_search)

	_pane = SandboxValuesPanePrototype.new(3)
	_pane.status.connect(func(text: String) -> void: status.emit(text))
	add_child(_pane)
	_show(null)


## Called every frame by the god-mode panel while the Inspect tab is shown.
func refresh() -> void:
	if _follow:
		var node := current_subject()
		var id := node.get_instance_id() if node != null else 0
		if id != _subject_id:
			_show(node)
	elif _subject != null and not is_instance_valid(_subject):
		_show(null)
	_refresh_live_label()
	_pane.refresh()


func current_path() -> String:
	return _pane.current_path() if _pane != null else ""


## The selected entity, or — with nothing selected — the sandbox character you play.
func current_subject() -> Node:
	var manager := SelectionQueries.manager(get_tree())
	if manager != null and manager.selected != null and is_instance_valid(manager.selected):
		return manager.selected
	if GameManager.sandbox_mode:
		return SelectionQueries.unit_for_peer(get_tree(), GameManager.local_peer_id())
	return null


## The balance file behind a world entity: a Building's def, a Unit's RoleConfig. Empty for
## anything without one (a training dummy's def is built in code, see TrainingDummy).
static func path_for(node: Node) -> String:
	if node == null or not is_instance_valid(node) or node is TrainingDummy:
		return ""
	if node is Building and (node as Building).def != null:
		return (node as Building).def.resource_path
	if node is Unit and (node as Unit).config != null:
		return (node as Unit).config.resource_path
	return ""


func _show(node: Node) -> void:
	_subject = node if node != null and is_instance_valid(node) else null
	_subject_id = _subject.get_instance_id() if _subject != null else 0
	var path := path_for(_subject)
	_title.text = _subject_name(_subject) if _subject != null else "Nothing selected"
	_path_label.text = path.trim_prefix("res://") if not path.is_empty() else \
		("built in code — no balance file" if _subject is TrainingDummy else "click a structure or character")
	_icon.texture = _subject_icon(_subject)
	_search.visible = not path.is_empty()
	_pane.visible = not path.is_empty()
	_pane.show_file(path, _filter)
	_rebuild_actions()


# --- Actions -------------------------------------------------------------------------------

func _rebuild_actions() -> void:
	for child in _actions_box.get_children():
		_actions_box.remove_child(child)
		child.queue_free()
	_live_label = null
	var node := _subject
	if node == null:
		return
	_live_label = Label.new()
	_live_label.add_theme_font_size_override("font_size", 12)
	_live_label.add_theme_color_override("font_color", HINT_COLOR)
	_live_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_actions_box.add_child(_live_label)
	if node is TrainingDummy:
		_dummy_actions()
	elif node is Building:
		var row := _flow(_actions_box)
		_icon_button(row, "Heal", StatIcons.icon(StatBlock.Stat.MAX_HEALTH), _heal_building.bind(node))
		_icon_button(row, "Destroy", SandboxValueSectionPrototype.small_icon(SKULL_ICON), _destroy_building.bind(node))
	elif node is Unit:
		var unit := node as Unit
		var row := _flow(_actions_box)
		_icon_button(row, "Heal", StatIcons.icon(StatBlock.Stat.MAX_HEALTH), _heal_unit.bind(unit))
		if unit.role() == RoleConfig.Role.HUNTER:
			_hunter_actions(row, unit)
	_refresh_live_label()


func _hunter_actions(row: Node, hunter: Unit) -> void:
	var level_icon := SandboxValueSectionPrototype.small_icon(LEVEL_ICON)
	_icon_button(row, "Lv −", level_icon, func() -> void: _sandbox_set_level(hunter, hunter.level - 1))
	_icon_button(row, "Lv +", level_icon, func() -> void: _sandbox_set_level(hunter, hunter.level + 1))
	_button(row, "Lv 1", func() -> void: _sandbox_set_level(hunter, 1))
	_button(row, "Max", func() -> void: _sandbox_set_level(hunter, XpProgress.max_level()))
	_button(row, "Choose skills…", _sandbox_open_loadout)
	_button(row, "Reset skills", func() -> void: _sandbox_reset_skills(hunter))


func _dummy_actions() -> void:
	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 6)
	_actions_box.add_child(hp_row)
	var hp_icon := TextureRect.new()
	hp_icon.texture = StatIcons.icon(StatBlock.Stat.MAX_HEALTH)
	hp_icon.custom_minimum_size = Vector2(18, 18)
	hp_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hp_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hp_row.add_child(hp_icon)
	var hp_label := Label.new()
	hp_label.text = "Dummy HP"
	hp_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_row.add_child(hp_label)
	var spin := SpinBox.new()
	spin.custom_minimum_size = Vector2(110, 0)
	spin.min_value = 1.0
	spin.max_value = 10000000.0
	spin.step = 50.0
	spin.value = TrainingDummy.max_health_setting
	spin.value_changed.connect(func(value: float) -> void:
		TrainingDummy.max_health_setting = maxf(value, 1.0)
		for dummy in SandboxDummyField.all(get_tree()):
			dummy.refresh_from_settings()
		status.emit("Sandbox: dummy HP %.0f." % TrainingDummy.max_health_setting)
	)
	hp_row.add_child(spin)
	var invincible := CheckBox.new()
	invincible.text = "Invincible"
	invincible.tooltip_text = "The dummies never go down, so a sustained-DPS run is never cut short."
	invincible.focus_mode = Control.FOCUS_NONE
	invincible.button_pressed = TrainingDummy.invincible
	invincible.toggled.connect(func(on: bool) -> void:
		TrainingDummy.invincible = on
		status.emit("Sandbox: dummies %s." % ("invincible" if on else "destructible"))
	)
	hp_row.add_child(invincible)
	var row := _flow(_actions_box)
	_button(row, "Reset dummies", func() -> void:
		var dummies := SandboxDummyField.all(get_tree())
		for dummy in dummies:
			dummy.reset_now()
		status.emit("Sandbox: %d dummy/dummies reset." % dummies.size())
	)
	_button(row, "Clear DPS", func() -> void:
		for dummy in SandboxDummyField.all(get_tree()):
			dummy.reset_stats()
		status.emit("Sandbox: dummy damage counters cleared.")
	)


## Per-frame readout of the subject: HP, Hunter level / XP / skills, dummy damage and DPS.
func _refresh_live_label() -> void:
	if _live_label == null:
		return
	var node := _subject
	if node == null or not is_instance_valid(node):
		_live_label.text = ""
		return
	if node is TrainingDummy:
		var data := SandboxDummyField.readout(get_tree())
		_live_label.text = "%d dummies | %.0f damage | %.1f DPS (%.0f s)" % [
			int(data["count"]), float(data["total"]), float(data["dps"]), TrainingDummy.DPS_WINDOW
		]
	elif node is Building:
		var building := node as Building
		_live_label.text = "HP %.0f / %.0f" % [building.health.current, building.max_health]
	elif node is Unit:
		var unit := node as Unit
		var text := "HP %.0f / %.0f" % [
			unit.health.current, unit.stats.final_value(StatBlock.Stat.MAX_HEALTH)
		]
		if unit.role() == RoleConfig.Role.HUNTER:
			var parts: PackedStringArray = []
			for slot in HunterSkills.SLOT_COUNT:
				var skill := unit.skill_def(slot)
				parts.append("%s %s %d" % [
					HunterSkills.CAST_LABELS[slot], skill.display_name if skill else "?", unit.skill_rank(slot)
				])
			text += " | Lv %d | XP %.0f / %.0f\n%s | %d pt" % [
				unit.level, unit.xp, XpProgress.xp_to_next(unit.level), " · ".join(parts),
				unit.unspent_skill_points(),
			]
		_live_label.text = text


func _subject_name(node: Node) -> String:
	if node is TrainingDummy:
		return "Training dummy"
	if node is Building:
		var building := node as Building
		var label := building.def.display_name if building.def != null else str(building.name)
		return "%s · Lv %d" % [label, building.level]
	if node is Unit:
		var unit := node as Unit
		var role := GameManager.role_label(unit.role())
		if unit.role() == RoleConfig.Role.HUNTER:
			return "%s · Lv %d" % [role, unit.level]
		return role
	return str(node.name)


func _subject_icon(node: Node) -> Texture2D:
	if node is Unit:
		var hunter := (node as Unit).role() == RoleConfig.Role.HUNTER
		return SandboxValueSectionPrototype.small_icon(HUNTER_ICON if hunter else RUNNER_ICON)
	if node is Building:
		var sprite := node.find_child("Sprite2D", true, false) as Sprite2D
		if sprite != null and sprite.texture != null:
			return sprite.texture
		return StatIcons.icon(StatBlock.Stat.MAX_HEALTH)
	return null


func _heal_unit(unit: Unit) -> void:
	if not is_instance_valid(unit) or not unit.is_alive():
		return
	var maximum := unit.stats.final_value(StatBlock.Stat.MAX_HEALTH)
	unit.health.heal(maximum, maximum)
	unit.sync_health = unit.health.current
	status.emit("Sandbox: %s healed." % GameManager.role_label(unit.role()))


func _heal_building(building: Building) -> void:
	if not is_instance_valid(building) or not building.is_alive():
		return
	building.health.heal(building.max_health, building.max_health)
	building.sync_current_health = building.health.current
	status.emit("Sandbox: %s healed." % _subject_name(building))


## Through the normal damage entry point, so death, bounty rules and FX are the real ones.
func _destroy_building(building: Building) -> void:
	if not is_instance_valid(building) or not building.is_alive():
		return
	var label := _subject_name(building)
	building.apply_damage(1.0e9)
	status.emit("Sandbox: %s destroyed." % label)


func _sandbox_set_level(hunter: Unit, target_level: int) -> void:
	if not is_instance_valid(hunter):
		return
	hunter.debug_set_level(target_level)
	_title.text = _subject_name(hunter)
	status.emit("Sandbox: Hunter Lv %d, %d skill point(s) to spend (keys 1–4)." % [
		hunter.level, hunter.unspent_skill_points()
	])


func _sandbox_reset_skills(hunter: Unit) -> void:
	if not is_instance_valid(hunter):
		return
	hunter.server_reset_skills()
	status.emit("Sandbox: skill ranks reset, %d point(s) to spend." % hunter.unspent_skill_points())


func _sandbox_open_loadout() -> void:
	var picker := get_tree().get_first_node_in_group(HunterLoadoutPanel.GROUP)
	if picker == null or not picker.has_method("open_panel"):
		status.emit("The skill picker lives in the match HUD — enter the match first.")
		return
	picker.call("open_panel")


# --- Widgets -------------------------------------------------------------------------------

func _flow(parent: Node) -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	parent.add_child(flow)
	return flow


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


func _icon_button(parent: Node, text: String, icon: Texture2D, callback: Callable) -> Button:
	var button := _button(parent, text, callback)
	button.icon = icon
	button.expand_icon = true
	button.add_theme_constant_override("icon_max_width", 18)
	return button

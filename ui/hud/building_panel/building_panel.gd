class_name BuildingPanel
extends Control
## Bottom-right build / manage UI. Layout mirrors the bottom-left minimap.
##
## Modes (HudMode):
##   UNIT_BUILD — local Runner unit selected → Wall / Tower / Mine / Heal Tower placement
##   BUILDING_MANAGE — owned structure selected → stats + Upgrade (Wall `W`, Mine `C`) /
##     stat picks (Tower `1`–`4`, Heal Tower `1`–`2`) / Destroy
## Modes are mutually exclusive. Gameplay rules stay in ConstructionManager / BuildingDef.
##
## Every action is a HotkeyActionButton captioned `[Hotkey] Name` (WP-21). Destroy asks
## inline ("Are you sure?" + [D] Yes / [N] No) instead of a popup dialog. D twice destroys.

## Preloaded instead of the class_name so the panel never depends on the global class cache.
const ActionButton := preload("res://ui/hud/widgets/hotkey_action_button.gd")

const BUILD_KEYS := ["wall", "tower", "crystal_mine", "heal_tower"]
const SHORT_NAMES := {
	"wall": "Wall",
	"tower": "Tower",
	"crystal_mine": "Mine",
	"heal_tower": "Heal Tower",
}
const BUILD_HOTKEYS := {
	KEY_W: "wall",
	KEY_T: "tower",
	KEY_C: "crystal_mine",
	KEY_H: "heal_tower",
}
const TOWER_PICK_HOTKEYS := {
	KEY_1: BuildingDef.TowerPath.RANGED_DAMAGE,
	KEY_2: BuildingDef.TowerPath.ATTACK_SPEED,
	KEY_3: BuildingDef.TowerPath.CRIT,
	KEY_4: BuildingDef.TowerPath.ATTACK_RANGE,
}
## Heal Tower picks (WP-24 rework): keys 1 / 2 upgrade directly with that HealPath.
const HEAL_PICK_HOTKEYS := {
	KEY_1: BuildingDef.HealPath.AMOUNT,
	KEY_2: BuildingDef.HealPath.FREQUENCY,
}
## Heal pick button names, indexed by BuildingDef.HealPath.
const HEAL_PICK_NAMES := ["Amount", "Frequency"]
## Icon shown on each heal pick button, indexed by BuildingDef.HealPath.
const HEAL_PICK_ICON_STATS := [
	StatBlock.Stat.HEALTH_REGENERATION,
	StatBlock.Stat.ATTACK_SPEED,
]
## Pick button names, indexed by BuildingDef.TowerPath.
const PICK_NAMES := ["Damage", "Speed", "Crit", "Range"]

## Icon shown on each tower pick button, indexed by BuildingDef.TowerPath.
const PICK_ICON_STATS := [
	StatBlock.Stat.MELEE_DAMAGE,
	StatBlock.Stat.ATTACK_SPEED,
	StatBlock.Stat.CRITICAL_CHANCE,
	StatBlock.Stat.ATTACK_RANGE,
]

@onready var _info_label: Label = %InfoLabel
@onready var _title_label: Label = $Margin/VBox/Header/Title
@onready var _content: Control = %Content
@onready var _minimize_button: Button = %MinimizeButton
@onready var _build_section: Control = %BuildSection
@onready var _wall_button: ActionButton = %WallButton
@onready var _tower_button: ActionButton = %TowerButton
@onready var _mine_button: ActionButton = %MineButton
@onready var _heal_tower_button: ActionButton = %HealTowerButton
@onready var _selected_section: Control = %SelectedSection
@onready var _selected_icon: TextureRect = %SelectedIcon
@onready var _selected_name: Label = %SelectedName
@onready var _repair_hint_row: HBoxContainer = %RepairHintRow
@onready var _repair_hint_icon: TextureRect = %RepairHintIcon
@onready var _stat_hp: StatIconRow = %StatHp
@onready var _stat_secondary: StatIconRow = %StatSecondary
@onready var _stat_tertiary: StatIconRow = %StatTertiary
@onready var _stat_quaternary: StatIconRow = %StatQuaternary
@onready var _max_level_label: Label = %MaxLevelLabel
@onready var _upgrade_area: Control = %UpgradeArea
@onready var _upgrade_hint: Label = %UpgradeHint
@onready var _upgrade_button: ActionButton = %UpgradeButton
@onready var _pick_grid: Control = %PickGrid
@onready var _pick_damage_button: ActionButton = %PickDamageButton
@onready var _pick_speed_button: ActionButton = %PickSpeedButton
@onready var _pick_crit_button: ActionButton = %PickCritButton
@onready var _pick_range_button: ActionButton = %PickRangeButton
@onready var _heal_pick_grid: Control = %HealPickGrid
@onready var _pick_heal_amount_button: ActionButton = %PickHealAmountButton
@onready var _pick_heal_frequency_button: ActionButton = %PickHealFrequencyButton
@onready var _destroy_button: ActionButton = %DestroyButton
@onready var _confirm_row: Control = %ConfirmRow
@onready var _confirm_label: Label = %ConfirmLabel
@onready var _yes_button: ActionButton = %YesButton
@onready var _no_button: ActionButton = %NoButton

var _armed_key := ""
var _ghost: BuildGhost
var _pending_building_name := ""
var _build_buttons: Dictionary = {}
var _expanded_top_offset := 0.0
var _expanded_minimum_height := 0.0
var _is_minimized := false
var _pick_buttons: Array[ActionButton] = []
var _heal_pick_buttons: Array[ActionButton] = []
var _mode: HudMode.Mode = HudMode.Mode.NONE
## Names of the structures the inline destroy confirmation was opened for. Empty = no
## confirmation showing. Any change of the managed selection cancels it.
var _destroy_confirm_targets: PackedStringArray = PackedStringArray()


func _ready() -> void:
	add_to_group("building_ui")
	_expanded_top_offset = offset_top
	_expanded_minimum_height = custom_minimum_size.y
	_minimize_button.pressed.connect(_on_minimize_pressed)
	_build_buttons = {
		"wall": _wall_button,
		"tower": _tower_button,
		"crystal_mine": _mine_button,
		"heal_tower": _heal_tower_button,
	}
	for key in BUILD_KEYS:
		var button: ActionButton = _build_buttons[key]
		button.configure(_hotkey_label_for(key), SHORT_NAMES[key], BuildingIcons.icon_for(key))
		button.pressed.connect(_on_build_button_pressed.bind(key))
	_pick_buttons = [_pick_damage_button, _pick_speed_button, _pick_crit_button, _pick_range_button]
	for path in _pick_buttons.size():
		_pick_buttons[path].configure(
			str(path + 1), PICK_NAMES[path], StatIcons.icon(PICK_ICON_STATS[path])
		)
		_pick_buttons[path].pressed.connect(_on_pick_pressed.bind(path))
	_heal_pick_buttons = [_pick_heal_amount_button, _pick_heal_frequency_button]
	for path in _heal_pick_buttons.size():
		_heal_pick_buttons[path].configure(
			str(path + 1), HEAL_PICK_NAMES[path], StatIcons.icon(HEAL_PICK_ICON_STATS[path])
		)
		_heal_pick_buttons[path].pressed.connect(_on_heal_pick_pressed.bind(path))
	## The hotkey badge follows the selected kind (W Wall, C Crystal Mine) in
	## _refresh_upgrade_area(); there is no generic upgrade key.
	_upgrade_button.configure("W", "Upgrade")
	_upgrade_button.pressed.connect(_on_upgrade_pressed)
	_destroy_button.configure("D", "Destroy")
	_destroy_button.pressed.connect(_on_destroy_pressed)
	_yes_button.configure("D", "Yes")
	_yes_button.tooltip_text = "Destroy the selected structure(s) (D / Enter)"
	_yes_button.pressed.connect(_confirm_destroy)
	_no_button.configure("N", "No")
	_no_button.tooltip_text = "Keep the selected structure(s) (N / Esc)"
	_no_button.pressed.connect(_cancel_destroy_confirm)
	_confirm_row.visible = false
	_selected_section.visible = false
	_build_section.visible = false
	_repair_hint_icon.texture = SkillIcons.icon_for(RepairSkill.DEF.id)
	_repair_hint_icon.tooltip_text = RepairSkill.DEF.display_name
	set_process(true)
	set_process_input(true)
	set_process_unhandled_input(true)


func is_armed() -> bool:
	return not _armed_key.is_empty()


## True while the inline "Are you sure?" row replaces the Upgrade / Destroy footer.
func is_destroy_confirm_open() -> bool:
	return not _destroy_confirm_targets.is_empty()


func _on_minimize_pressed() -> void:
	_is_minimized = not _is_minimized
	if _is_minimized:
		## The confirm row lives in the hidden content — never leave it open invisibly.
		_cancel_destroy_confirm()
	_apply_minimize_layout()


## Called by Match HUD after it repositions this panel so minimize state sticks.
func notify_hud_layout() -> void:
	_expanded_top_offset = offset_bottom - _expanded_minimum_height
	_apply_minimize_layout()


func _apply_minimize_layout() -> void:
	_content.visible = not _is_minimized
	if _is_minimized:
		custom_minimum_size.y = 54.0
		offset_top = offset_bottom - 54.0
		_minimize_button.text = "Expand"
		_minimize_button.tooltip_text = "Expand building panel"
	else:
		custom_minimum_size.y = _expanded_minimum_height
		offset_top = offset_bottom - _expanded_minimum_height
		_minimize_button.text = "Minimize"
		_minimize_button.tooltip_text = "Minimize building panel"


func _process(_delta: float) -> void:
	var show_panel := HudMode.is_active_runner(_local_peer_id())
	visible = show_panel
	if not show_panel:
		_disarm()
		_cancel_destroy_confirm()
		_mode = HudMode.Mode.NONE
		return
	_refresh_mode()
	_refresh_build_buttons()
	_refresh_selected_building()
	if is_armed() and HudMode.can_build(_mode):
		_update_ghost()
	elif _ghost != null:
		_ghost.visible = false


func _refresh_mode() -> void:
	var manager := _selection_manager()
	var selected: Node = manager.selected if manager != null else null
	var next := HudMode.resolve(selected, _local_peer_id(), true)
	if next != _mode:
		_cancel_destroy_confirm()
		if not HudMode.can_build(next):
			_disarm()
		_mode = next
	if _title_label != null:
		if HudMode.can_manage_building(_mode):
			_title_label.text = "Manage"
		else:
			_title_label.text = "Build"
	if _info_label != null:
		_info_label.visible = false
		_info_label.text = ""


## While the inline destroy confirmation is showing it owns the keyboard: D / Enter confirm
## (so D, D destroys — the D press that opened the question is not seen here again),
## N / Esc cancel, and every other key press is swallowed here (before GUI and the
## unhandled pass), so no other hotkey fires behind the question. Mouse input is untouched.
func _input(event: InputEvent) -> void:
	if not is_destroy_confirm_open() or not visible or _is_minimized:
		return
	if not event is InputEventKey:
		return
	## Typing into a text field (sandbox, future chat) is never swallowed.
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return
	var key := event as InputEventKey
	get_viewport().set_input_as_handled()
	if key.echo or not key.pressed:
		return
	var code := key.keycode if key.keycode != KEY_NONE else key.physical_keycode
	match code:
		KEY_D, KEY_ENTER, KEY_KP_ENTER:
			_confirm_destroy()
		KEY_N, KEY_ESCAPE:
			_cancel_destroy_confirm()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		if _handle_build_hotkey(event as InputEventKey):
			return
	if not is_armed():
		_handle_heal_focus_click(event)
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and key.keycode == KEY_ESCAPE:
			_disarm()
			get_viewport().set_input_as_handled()
		return
	if not event is InputEventMouseButton:
		return
	var click := event as InputEventMouseButton
	if not click.pressed:
		return
	if click.button_index == MOUSE_BUTTON_RIGHT:
		_disarm()
		get_viewport().set_input_as_handled()
		return
	if click.button_index != MOUSE_BUTTON_LEFT:
		return
	if get_viewport().gui_get_hovered_control() != null:
		return
	_try_place()
	get_viewport().set_input_as_handled()


## RMB while own Heal Tower(s) are selected: an own structure under the cursor (Wall, Tower,
## Mine, other Heal Tower) becomes their heal focus (each tower that has it in range); RMB on
## the ground resets them to the nearest damaged structure. RMB on a selected Heal Tower itself
## does nothing. RMB is otherwise unused while a structure is selected.
func _handle_heal_focus_click(event: InputEvent) -> void:
	if not event is InputEventMouseButton:
		return
	var click := event as InputEventMouseButton
	if not click.pressed or click.button_index != MOUSE_BUTTON_RIGHT:
		return
	if not HudMode.can_manage_building(_mode) or is_destroy_confirm_open():
		return
	var towers: Array[Building] = []
	for building in _managed_buildings():
		if building.is_heal_tower():
			towers.append(building)
	var manager := _construction_manager()
	if towers.is_empty() or manager == null:
		return
	var target := heal_focus_structure_at(_world_mouse_position(), towers[0].owner_peer_id)
	var focused := false
	for tower in towers:
		if target == null:
			manager.request_heal_focus(str(tower.name), "")
		elif tower.can_heal_focus(target):
			manager.request_heal_focus(str(tower.name), str(target.name))
			focused = true
	if focused:
		MoveClickMarker.spawn_on(target, MoveClickMarker.REPAIR_COLOR)
	get_viewport().set_input_as_handled()


## The owner's structure under `world_pos` (selection hit radius, nearest wins), or null.
func heal_focus_structure_at(world_pos: Vector2, owner_id: int) -> Building:
	var best: Building = null
	var best_distance := INF
	for node in get_tree().get_nodes_in_group("buildings"):
		var structure := node as Building
		if structure == null or structure.def == null:
			continue
		if structure.owner_peer_id != owner_id or structure.is_queued_for_deletion():
			continue
		var hit_radius := maxf(structure.selection_hit_radius(), 24.0)
		var distance := world_pos.distance_to(structure.global_position)
		if distance <= hit_radius and distance < best_distance:
			best_distance = distance
			best = structure
	return best


func _handle_build_hotkey(key: InputEventKey) -> bool:
	if key.echo or not key.pressed:
		return false
	var code := key.keycode if key.keycode != KEY_NONE else key.physical_keycode
	if is_destroy_confirm_open():
		## _input() already owns the keyboard; never act on a key behind the question.
		return false
	if HudMode.can_manage_building(_mode):
		return _handle_manage_hotkey(code)
	if not HudMode.can_build(_mode):
		return false
	if not BUILD_HOTKEYS.has(code):
		return false
	var build_key: String = BUILD_HOTKEYS[code]
	_on_build_button_pressed(build_key)
	get_viewport().set_input_as_handled()
	return true


## Manage-mode keys: D destroy (asks inline); W upgrades a Wall and C a Crystal Mine (the
## kind's build key); 1–4 are the tower picks and 1–2 the Heal Tower picks, acting directly.
## T on a tower and H on a Heal Tower are no-ops — their levels come from the picks.
func _handle_manage_hotkey(code: Key) -> bool:
	if code == KEY_D:
		_request_destroy_confirm()
		get_viewport().set_input_as_handled()
		return true
	if _primary_managed_is_tower():
		if TOWER_PICK_HOTKEYS.has(code):
			_on_pick_pressed(TOWER_PICK_HOTKEYS[code])
			get_viewport().set_input_as_handled()
			return true
		if code == KEY_T:
			get_viewport().set_input_as_handled()
			return true
		return false
	if _primary_managed_is_heal_tower():
		if HEAL_PICK_HOTKEYS.has(code):
			_on_heal_pick_pressed(HEAL_PICK_HOTKEYS[code])
			get_viewport().set_input_as_handled()
			return true
		if code == KEY_H:
			get_viewport().set_input_as_handled()
			return true
		return false
	var kind := _primary_managed_kind()
	var upgrade_key := (code == KEY_W and kind == BuildingDef.Kind.WALL) \
			or (code == KEY_C and kind == BuildingDef.Kind.CRYSTAL_MINE)
	if upgrade_key:
		_on_upgrade_pressed()
		get_viewport().set_input_as_handled()
		return true
	return false


func _on_build_button_pressed(key: String) -> void:
	if not HudMode.can_build(_mode):
		_disarm()
		return
	_armed_key = "" if _armed_key == key else key
	if not is_armed() and _ghost != null:
		_ghost.visible = false


func _on_upgrade_pressed() -> void:
	if not HudMode.can_manage_building(_mode) or is_destroy_confirm_open():
		return
	var manager := _construction_manager()
	if manager == null:
		return
	for building in _managed_buildings():
		## Towers / Heal Towers only level up through a stat pick.
		if building.can_upgrade() and not building.upgrade_requires_pick():
			manager.request_upgrade(building.name)


func _on_pick_pressed(path: int) -> void:
	if not HudMode.can_manage_building(_mode) or is_destroy_confirm_open():
		return
	var manager := _construction_manager()
	if manager == null:
		return
	for building in _managed_buildings():
		if building.can_upgrade() and building.is_tower():
			manager.request_upgrade(building.name, path)


func _on_heal_pick_pressed(path: int) -> void:
	if not HudMode.can_manage_building(_mode) or is_destroy_confirm_open():
		return
	var manager := _construction_manager()
	if manager == null:
		return
	for building in _managed_buildings():
		if building.can_upgrade() and building.is_heal_tower():
			manager.request_upgrade(building.name, path)


func _on_destroy_pressed() -> void:
	_request_destroy_confirm()


## Swaps the footer to the inline "Are you sure?" row for the current managed selection.
func _request_destroy_confirm() -> void:
	if _is_minimized or not HudMode.can_manage_building(_mode):
		return
	var buildings := _managed_buildings()
	if buildings.is_empty():
		return
	_destroy_confirm_targets = _building_names(buildings)
	var count := buildings.size()
	if count == 1:
		var kind_name: String = SHORT_NAMES.get(
			_build_key_for_kind(buildings[0].def.kind), "structure"
		)
		_confirm_label.text = "Destroy %s? Are you sure?" % kind_name
	else:
		_confirm_label.text = "Destroy %d structures? Are you sure?" % count
	_confirm_label.tooltip_text = _confirm_label.text
	_refresh_footer_visibility()


func _confirm_destroy() -> void:
	if not is_destroy_confirm_open():
		return
	var targets := _destroy_confirm_targets
	_cancel_destroy_confirm()
	if not HudMode.can_manage_building(_mode):
		return
	## Re-check: only structures that are still selected and owned get destroyed.
	if _building_names(_managed_buildings()) != targets:
		return
	var manager := _construction_manager()
	if manager == null:
		return
	for building_name in targets:
		manager.request_destroy(building_name)
	_pending_building_name = ""
	_selected_section.visible = false


func _cancel_destroy_confirm() -> void:
	if _destroy_confirm_targets.is_empty():
		return
	_destroy_confirm_targets = PackedStringArray()
	_refresh_footer_visibility()


func _refresh_footer_visibility() -> void:
	var confirming := is_destroy_confirm_open()
	if _confirm_row != null:
		_confirm_row.visible = confirming
	if _destroy_button != null:
		_destroy_button.visible = not confirming


func _building_names(buildings: Array[Building]) -> PackedStringArray:
	var names := PackedStringArray()
	for building in buildings:
		names.append(String(building.name))
	return names


func _disarm() -> void:
	_armed_key = ""
	if _ghost != null:
		_ghost.visible = false


func _primary_managed_kind() -> BuildingDef.Kind:
	var buildings := _managed_buildings()
	if buildings.is_empty() or buildings[0].def == null:
		return BuildingDef.Kind.WALL
	return buildings[0].def.kind


func _primary_managed_is_tower() -> bool:
	var buildings := _managed_buildings()
	return not buildings.is_empty() and buildings[0].is_tower()


func _primary_managed_is_heal_tower() -> bool:
	var buildings := _managed_buildings()
	return not buildings.is_empty() and buildings[0].is_heal_tower()


func _build_key_for_kind(kind: BuildingDef.Kind) -> String:
	match kind:
		BuildingDef.Kind.WALL:
			return "wall"
		BuildingDef.Kind.TOWER:
			return "tower"
		BuildingDef.Kind.CRYSTAL_MINE:
			return "crystal_mine"
		BuildingDef.Kind.HEAL_TOWER:
			return "heal_tower"
	return ""


func _refresh_build_buttons() -> void:
	var can_place := HudMode.can_build(_mode)
	_build_section.visible = can_place
	if not can_place:
		for key in BUILD_KEYS:
			var button: ActionButton = _build_buttons[key]
			button.button_pressed = false
			button.disabled = true
		return
	var crystals := GameManager.crystals_for(_local_peer_id())
	var construction := _construction_manager()
	for key in BUILD_KEYS:
		var def := ConstructionManager.def_for(key)
		var button: ActionButton = _build_buttons[key]
		button.button_pressed = _armed_key == key
		if def == null:
			button.disabled = true
			button.clear_cost()
			continue
		var hotkey := _hotkey_label_for(key)
		var cost := int(def.cost_for_level(1))
		button.set_cost(cost, crystals >= cost)
		button.tooltip_text = "Build %s [%s]" % [def.display_name, hotkey]
		var blocked_by_mine_cap: bool = key == "crystal_mine" and construction != null \
				and construction.owns_crystal_mine(_local_peer_id())
		if blocked_by_mine_cap:
			button.disabled = true
			button.tooltip_text = "Only one Crystal Mine allowed per player"
			if _armed_key == "crystal_mine":
				_disarm()
		else:
			button.disabled = crystals < cost


func _update_ghost() -> void:
	var manager := _construction_manager()
	var def := ConstructionManager.def_for(_armed_key)
	if manager == null or def == null:
		return
	_ensure_ghost()
	var world := _world_mouse_position()
	var anchor := manager.grid.snap_anchor_cell(world, def.footprint)
	var valid := manager.can_place_preview(_armed_key, anchor)
	_ghost.visible = true
	_ghost.set_placement(manager.grid, anchor, def.footprint, valid)
	## Heal Tower: preview the heal radius while placing it.
	_ghost.set_effect_radius(def.heal_radius if def.kind == BuildingDef.Kind.HEAL_TOWER else 0.0)


func _try_place() -> void:
	if not HudMode.can_build(_mode):
		_disarm()
		return
	var manager := _construction_manager()
	var def := ConstructionManager.def_for(_armed_key)
	if manager == null or def == null:
		return
	var anchor := manager.grid.snap_anchor_cell(_world_mouse_position(), def.footprint)
	if not manager.can_place_preview(_armed_key, anchor):
		return
	## The Runner walks to the site and builds there (BuildOrder). Shift/Ctrl+LMB queues the
	## site after the current ones and keeps placement armed, like move waypoints.
	var queue := SelectionManager.is_chain_modifier_held()
	manager.request_build(_armed_key, anchor, queue)
	if queue:
		return
	_disarm()


func _refresh_selected_building() -> void:
	if not HudMode.can_manage_building(_mode):
		_hide_selected_section()
		return
	var buildings := _managed_buildings()
	if buildings.is_empty():
		_hide_selected_section()
		return
	var building := buildings[0]
	if building.def == null:
		_hide_selected_section()
		return
	## A selection change (other structure, group grew / shrank) cancels the question.
	if is_destroy_confirm_open() and _building_names(buildings) != _destroy_confirm_targets:
		_cancel_destroy_confirm()
	_selected_section.visible = true
	_repair_hint_row.visible = _has_repairable_building(buildings)
	_pending_building_name = building.name
	var def := building.def
	var level_suffix := " (building...)" if building.is_under_construction() and building.level < 2 else ""
	if buildings.size() > 1:
		_selected_name.text = "%s ×%d — Lv %d / %d%s" % [
			def.display_name,
			buildings.size(),
			building.level,
			def.max_level,
			level_suffix,
		]
	else:
		_selected_name.text = "%s — Lv %d / %d%s" % [
			def.display_name,
			building.level,
			def.max_level,
			level_suffix,
		]
	_selected_icon.texture = BuildingIcons.icon_for_def(def, building.level)
	_bind_building_stat_rows(building)
	_refresh_upgrade_area(building)
	var group_count := buildings.size()
	_destroy_button.action_name = "Destroy" if group_count <= 1 else "Destroy all"
	_destroy_button.tooltip_text = "Destroy selected structure(s) — asks for confirmation (D)"
	_refresh_footer_visibility()


func _hide_selected_section() -> void:
	_cancel_destroy_confirm()
	_selected_section.visible = false
	_pending_building_name = ""


func _has_repairable_building(buildings: Array[Building]) -> bool:
	for building in buildings:
		if building.state != Building.State.UNDER_CONSTRUCTION and building.is_damaged():
			return true
	return false


func _bind_building_stat_rows(building: Building) -> void:
	var def := building.def
	var hp_text := "%.0f / %.0f" % [building.health.current, building.max_health]
	_stat_hp.bind_text(StatIcons.icon(StatBlock.Stat.MAX_HEALTH), hp_text, "Health")
	match def.kind:
		BuildingDef.Kind.WALL:
			_stat_tertiary.clear_row()
			_stat_quaternary.clear_row()
			_stat_tertiary.visible = false
			_stat_quaternary.visible = false
			_stat_secondary.visible = true
			if building.max_shield > 0.0:
				var shield_text := "%.0f / %.0f" % [building.shield.current, building.max_shield]
				_stat_secondary.bind_text(
					StatIcons.icon(StatBlock.Stat.DEFENSE),
					shield_text,
					"Shield",
				)
			else:
				_stat_secondary.bind_text(
					StatIcons.icon(StatBlock.Stat.DEFENSE),
					"Shield at Lv %d" % def.shield_unlock_level,
					"Shield",
				)
		BuildingDef.Kind.CRYSTAL_MINE:
			_stat_tertiary.clear_row()
			_stat_quaternary.clear_row()
			_stat_tertiary.visible = false
			_stat_quaternary.visible = false
			_stat_secondary.visible = true
			var output := def.mine_output_for_level(building.level)
			var rate := "%s / %ss" % [
				StatIcons.short_number(output),
				StatIcons.short_number(def.mine_interval),
			]
			_stat_secondary.bind_text(BuildingIcons.crystal_icon(), rate, "Crystal output")
		BuildingDef.Kind.TOWER:
			_stat_secondary.visible = true
			_stat_tertiary.visible = true
			_stat_quaternary.visible = true
			var stats := building.stats
			## Live tower damage is RANGED_DAMAGE; icon reuses the melee sword (same as pick UI).
			_stat_secondary.bind_text(
				StatIcons.icon(StatBlock.Stat.MELEE_DAMAGE),
				StatIcons.format_value(stats, StatBlock.Stat.RANGED_DAMAGE),
				"Damage",
			)
			_stat_tertiary.bind_stat(stats, StatBlock.Stat.ATTACK_SPEED)
			_stat_quaternary.bind_stat(stats, StatBlock.Stat.ATTACK_RANGE)
		BuildingDef.Kind.HEAL_TOWER:
			## Same rows as the SelectionPanel: HP per pulse, interval (pulses / s), radius.
			_stat_secondary.visible = true
			_stat_tertiary.visible = true
			_stat_quaternary.visible = true
			_stat_secondary.bind_text(
				StatIcons.icon(StatBlock.Stat.HEALTH_REGENERATION),
				"%s HP / pulse" % StatIcons.short_number(building.current_heal_amount()),
				"Heal per pulse (each target)",
			)
			_stat_tertiary.bind_text(
				StatIcons.icon(StatBlock.Stat.ATTACK_SPEED),
				_heal_interval_text(building.current_heal_interval()),
				"Heal interval (pulses per second)",
			)
			_stat_quaternary.bind_text(
				StatIcons.icon(StatBlock.Stat.ATTACK_RANGE),
				HealTargetsText.radius_and_targets(building),
				HealTargetsText.tooltip(building),
			)
		_:
			_stat_secondary.visible = false
			_stat_tertiary.visible = false
			_stat_quaternary.visible = false


func _refresh_upgrade_area(building: Building) -> void:
	var def := building.def
	var at_max_level := building.level >= def.max_level
	_max_level_label.visible = at_max_level
	_upgrade_area.visible = not at_max_level
	if _upgrade_hint != null:
		_upgrade_hint.visible = false
	if at_max_level:
		return
	var is_tower := def.kind == BuildingDef.Kind.TOWER
	var is_heal_tower := def.kind == BuildingDef.Kind.HEAL_TOWER
	var cost := building.next_upgrade_cost()
	var affordable := GameManager.crystals_for(_local_peer_id()) >= cost
	var upgrading := building.state == Building.State.UPGRADING
	_upgrade_button.visible = not is_tower and not is_heal_tower
	_pick_grid.visible = is_tower
	_heal_pick_grid.visible = is_heal_tower
	var can_pick := building.can_upgrade() and affordable
	if is_tower:
		for path in _pick_buttons.size():
			var pick_button := _pick_buttons[path]
			pick_button.detail_text = "Upgrading…" if upgrading else _pick_grant_short(def, path)
			pick_button.set_cost(int(cost), affordable)
			pick_button.tooltip_text = "%s [%d]" % [_pick_grant_long(def, path), path + 1]
			pick_button.disabled = not can_pick or upgrading
		return
	if is_heal_tower:
		for path in _heal_pick_buttons.size():
			var heal_button := _heal_pick_buttons[path]
			heal_button.detail_text = "Upgrading…" if upgrading else _heal_pick_short(building, path)
			heal_button.set_cost(int(cost), affordable)
			heal_button.tooltip_text = "%s [%d]" % [_heal_pick_long(building, path), path + 1]
			heal_button.disabled = not can_pick or upgrading
		return
	_upgrade_button.hotkey = _upgrade_hotkey_label(def.kind)
	_upgrade_button.icon_texture = _upgrade_icon_for(def.kind)
	_upgrade_button.set_cost(int(cost), affordable)
	if upgrading:
		_upgrade_button.action_name = "Upgrading…"
		_upgrade_button.detail_text = "to Lv %d" % (building.level + 1)
	else:
		_upgrade_button.action_name = "Upgrade all" if _managed_buildings().size() > 1 else "Upgrade"
		_upgrade_button.detail_text = _upgrade_delta_text(building)
	var hotkeys := _upgrade_hotkey_label(def.kind)
	_upgrade_button.tooltip_text = "%s [%s]" % [_upgrade_tooltip_for(def.kind), hotkeys]
	_upgrade_button.disabled = not building.can_upgrade() or not affordable


func _hotkey_label_for(key: String) -> String:
	match key:
		"wall":
			return "W"
		"tower":
			return "T"
		"crystal_mine":
			return "C"
		"heal_tower":
			return "H"
	return ""


func _managed_buildings() -> Array[Building]:
	var manager := _selection_manager()
	if manager == null:
		return []
	var buildings := manager.selected_buildings()
	var owned: Array[Building] = []
	var local_id := _local_peer_id()
	for building in buildings:
		if building.def != null and building.owner_peer_id == local_id:
			owned.append(building)
	return owned


func _upgrade_icon_for(kind: BuildingDef.Kind) -> Texture2D:
	match kind:
		BuildingDef.Kind.WALL:
			return StatIcons.icon(StatBlock.Stat.MAX_HEALTH)
		BuildingDef.Kind.CRYSTAL_MINE:
			return BuildingIcons.crystal_icon()
		_:
			return StatIcons.icon(StatBlock.Stat.MELEE_DAMAGE)


## The key that upgrades this kind: its build key (W Wall, C Crystal Mine). Towers and Heal
## Towers have no Upgrade button — their pick buttons carry 1–4 / 1–2.
func _upgrade_hotkey_label(kind: BuildingDef.Kind) -> String:
	match kind:
		BuildingDef.Kind.WALL:
			return "W"
		BuildingDef.Kind.CRYSTAL_MINE:
			return "C"
		BuildingDef.Kind.HEAL_TOWER:
			return "1–2"
		BuildingDef.Kind.TOWER:
			return "1–4"
		_:
			return ""


func _upgrade_tooltip_for(kind: BuildingDef.Kind) -> String:
	match kind:
		BuildingDef.Kind.WALL:
			return "Raise wall HP (and shield from Lv 15)"
		BuildingDef.Kind.CRYSTAL_MINE:
			return "Double crystal output"
		_:
			return "Upgrade"


func _upgrade_delta_text(building: Building) -> String:
	var def := building.def
	if def == null:
		return ""
	var next_level := building.level + 1
	match def.kind:
		BuildingDef.Kind.WALL:
			var hp_gain := def.hp_for_level(next_level) - def.hp_for_level(building.level)
			var parts: PackedStringArray = ["+%s HP" % StatIcons.short_number(hp_gain)]
			var next_shield := def.shield_for_level(next_level)
			var cur_shield := def.shield_for_level(building.level)
			if next_shield > cur_shield:
				parts.append("+%s Shield" % StatIcons.short_number(next_shield - cur_shield))
			elif cur_shield <= 0.0 and next_level >= def.shield_unlock_level:
				parts.append("Shield unlocks")
			return " · ".join(parts)
		BuildingDef.Kind.CRYSTAL_MINE:
			var cur_out := def.mine_output_for_level(building.level)
			var next_out := def.mine_output_for_level(next_level)
			return "+%s / %ss" % [
				StatIcons.short_number(next_out - cur_out),
				StatIcons.short_number(def.mine_interval),
			]
		_:
			return ""


func _heal_interval_text(interval: float) -> String:
	if interval <= 0.0:
		return "—"
	return "%ss (%s/s)" % [StatIcons.two_decimals(interval), StatIcons.two_decimals(1.0 / interval)]


## HP per pulse / seconds between pulses this Heal Tower reaches with one more `path` pick.
func _heal_after_pick(building: Building, path: int) -> float:
	var def := building.def
	if path == BuildingDef.HealPath.AMOUNT:
		return def.heal_amount_for_picks(building.heal_pick_count(path) + 1)
	return def.heal_interval_for_picks(building.heal_pick_count(path) + 1)


## Heal pick detail line: the value one more pick of `path` reaches.
func _heal_pick_short(building: Building, path: int) -> String:
	if path == BuildingDef.HealPath.AMOUNT:
		return "→ %s HP" % StatIcons.short_number(_heal_after_pick(building, path))
	return "→ %ss" % StatIcons.two_decimals(_heal_after_pick(building, path))


func _heal_pick_long(building: Building, path: int) -> String:
	var def := building.def
	if path == BuildingDef.HealPath.AMOUNT:
		return "+%s%% heal per pulse (%s → %s HP)" % [
			StatIcons.short_number(def.heal_amount_per_pick * 100.0),
			StatIcons.short_number(building.current_heal_amount()),
			StatIcons.short_number(_heal_after_pick(building, path)),
		]
	return "+%s%% pulse rate (every %ss → %ss)" % [
		StatIcons.short_number(def.heal_frequency_per_pick * 100.0),
		StatIcons.two_decimals(building.current_heal_interval()),
		StatIcons.two_decimals(_heal_after_pick(building, path)),
	]


func _pick_grant_short(def: BuildingDef, path: int) -> String:
	match path:
		BuildingDef.TowerPath.RANGED_DAMAGE:
			return "+%s%%" % StatIcons.short_number(def.tower_damage_per_pick * 100.0)
		BuildingDef.TowerPath.ATTACK_SPEED:
			return "+%s%%" % StatIcons.short_number(def.tower_attack_speed_per_pick * 100.0)
		BuildingDef.TowerPath.CRIT:
			return "+%s%%" % StatIcons.short_number(def.tower_crit_chance_per_pick * 100.0)
		BuildingDef.TowerPath.ATTACK_RANGE:
			return "+%s%%" % StatIcons.short_number(def.tower_range_per_pick * 100.0)
	return ""


func _pick_grant_long(def: BuildingDef, path: int) -> String:
	match path:
		BuildingDef.TowerPath.RANGED_DAMAGE:
			return "+%s%% Ranged Damage" % StatIcons.short_number(def.tower_damage_per_pick * 100.0)
		BuildingDef.TowerPath.ATTACK_SPEED:
			return "+%s%% Attack Speed" % StatIcons.short_number(def.tower_attack_speed_per_pick * 100.0)
		BuildingDef.TowerPath.CRIT:
			return "+%s%% Crit Chance and +%s%% Crit Damage" % [
				StatIcons.short_number(def.tower_crit_chance_per_pick * 100.0),
				StatIcons.short_number(def.tower_crit_damage_per_pick * 100.0),
			]
		BuildingDef.TowerPath.ATTACK_RANGE:
			return "+%s%% Attack Range" % StatIcons.short_number(def.tower_range_per_pick * 100.0)
	return ""


func _ensure_ghost() -> void:
	if _ghost != null and is_instance_valid(_ghost):
		return
	_ghost = BuildGhost.new()
	_ghost.name = "BuildGhost"
	var host := get_tree().current_scene
	if host == null:
		host = get_parent()
	host.add_child(_ghost)


func _world_mouse_position() -> Vector2:
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		return Vector2.ZERO
	return cam.get_global_mouse_position()


func _construction_manager() -> ConstructionManager:
	var tree := get_tree()
	if tree == null:
		return null
	return tree.get_first_node_in_group("construction_manager") as ConstructionManager


func _selection_manager() -> SelectionManager:
	return SelectionQueries.manager(get_tree())


func _local_peer_id() -> int:
	return GameManager.local_peer_id()

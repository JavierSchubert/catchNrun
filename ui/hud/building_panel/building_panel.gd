class_name BuildingPanel
extends Control
## Bottom-right build / manage UI. Layout mirrors the bottom-left minimap.
##
## Modes (HudMode):
##   UNIT_BUILD — local Runner unit selected → structure placement
##   BUILDING_MANAGE — owned structure selected → stats + Upgrade (the kind's build key:
##     Wall `W`, Tower `T`, Mine `C`, Heal Tower `H`; WP-33 R-6, no stat picks) / Destroy
## Modes are mutually exclusive. Gameplay rules stay in ConstructionManager / BuildingDef.
##
## Every action is a HotkeyActionButton captioned `[Hotkey] Name` (WP-21). Destroy asks
## inline ("Are you sure?" + [D] Yes / [N] No) instead of a popup dialog. D twice destroys.

## Preloaded: shared Tower specialization text (no global class cache dependency).
const TowerSpecText := preload("res://src/research/tower_spec_text.gd")
## Preloaded instead of the class_name so the panel never depends on the global class cache.
const ActionButton := preload("res://ui/hud/widgets/hotkey_action_button.gd")

const BUILD_KEYS := ["wall", "tower", "crystal_mine", "heal_tower", "research_center", "collector_hub", "crystal_extractor"]
const SHORT_NAMES := {
	"wall": "Wall",
	"tower": "Tower",
	"crystal_mine": "Mine",
	"heal_tower": "Heal Tower",
	"research_center": "Research",
	"collector_hub": "Collector",
	"crystal_extractor": "Extractor",
}
const BUILD_HOTKEYS := {
	KEY_W: "wall",
	KEY_T: "tower",
	KEY_C: "crystal_mine",
	KEY_H: "heal_tower",
	KEY_R: "research_center",
	KEY_V: "collector_hub",
	KEY_E: "crystal_extractor",
}
## Manage mode: the kind's build key upgrades it (WP-33 R-6: plain Upgrade for every kind).
const UPGRADE_HOTKEYS := {
	KEY_W: BuildingDef.Kind.WALL,
	KEY_T: BuildingDef.Kind.TOWER,
	KEY_C: BuildingDef.Kind.CRYSTAL_MINE,
	KEY_H: BuildingDef.Kind.HEAL_TOWER,
	KEY_R: BuildingDef.Kind.RESEARCH_CENTER,
}
## Research Center selected: E opens its research panel (WP-27 U-4).
const RESEARCH_PANEL_HOTKEY := KEY_E
## Tower without a specialization selected: 1–4 pick Focus / Frost / Wound / Warden
## (BuildingDef.TowerSpec order, WP-27 U-5).
const SPEC_HOTKEYS := {
	KEY_1: BuildingDef.TowerSpec.FOCUS,
	KEY_2: BuildingDef.TowerSpec.FROST,
	KEY_3: BuildingDef.TowerSpec.WOUND,
	KEY_4: BuildingDef.TowerSpec.WARDEN,
}
## Build mode: 1–6 pick the Extractor tier that is placed next.
const TIER_KEYS := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6]
const SPEC_NAMES := ["Focus", "Frost", "Wound", "Warden"]

## Collector Hub selected: its build key orders a drone.
const DRONE_HOTKEY := KEY_V
## Seconds between two refreshes of the whole panel.
const REFRESH_SECONDS := 0.1

@onready var _info_label: Label = %InfoLabel
@onready var _title_label: Label = $Margin/VBox/Header/Title
@onready var _content: Control = %Content
@onready var _minimize_button: Button = %MinimizeButton
@onready var _build_section: Control = %BuildSection
@onready var _wall_button: ActionButton = %WallButton
@onready var _tower_button: ActionButton = %TowerButton
@onready var _mine_button: ActionButton = %MineButton
@onready var _heal_tower_button: ActionButton = %HealTowerButton
@onready var _research_center_button: ActionButton = %ResearchCenterButton
@onready var _collector_button: ActionButton = %CollectorButton
@onready var _extractor_button: ActionButton = %ExtractorButton
@onready var _tier_grid: GridContainer = %TierGrid
@onready var _research_button: ActionButton = %ResearchButton
@onready var _drone_button: ActionButton = %DroneButton
@onready var _spec_section: Control = %SpecSection
@onready var _spec_label: Label = %SpecLabel
@onready var _spec_grid: Control = %SpecGrid
@onready var _spec_buttons: Array[ActionButton] = [
	%SpecFocusButton, %SpecFrostButton, %SpecWoundButton, %SpecWardenButton,
]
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
@onready var _destroy_button: ActionButton = %DestroyButton
@onready var _confirm_row: Control = %ConfirmRow
@onready var _confirm_label: Label = %ConfirmLabel
@onready var _yes_button: ActionButton = %YesButton
@onready var _no_button: ActionButton = %NoButton

var _armed_key := ""
var _refresh_wait := 0.0
var _refreshed_for: Variant = null
var _refreshed_key := ""
var _ghost: BuildGhost
## Green / red build raster around the cursor while a structure is armed (next to the ghost).
var _grid_overlay: BuildGridOverlay
var _pending_building_name := ""
var _build_buttons: Dictionary = {}
var _tier_buttons: Array[Button] = []
## Build keys that have been of use once (Guidance): their buttons stay.
var _useful := {}
## Extractor tier the player picked; 0 = the best one he has researched.
var _picked_tier := 0
var _expanded_top_offset := 0.0
var _expanded_minimum_height := 0.0
var _is_minimized := false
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
		"research_center": _research_center_button,
		"collector_hub": _collector_button,
		"crystal_extractor": _extractor_button,
	}
	_add_tier_buttons()
	_research_button.configure("E", "Research", StatIcons.icon(StatBlock.Stat.MAGIC_DAMAGE))
	_research_button.tooltip_text = "Open this Research Center's research (E)"
	_research_button.pressed.connect(_on_research_pressed)
	_drone_button.configure("V", "Build drone", ModelPictures.DRONE)
	_drone_button.pressed.connect(_on_drone_pressed)
	for spec in _spec_buttons.size():
		_spec_buttons[spec].configure(str(spec + 1), SPEC_NAMES[spec])
		_spec_buttons[spec].pressed.connect(_on_spec_pressed.bind(spec))
	for key in BUILD_KEYS:
		var button: ActionButton = _build_buttons[key]
		button.configure(_hotkey_label_for(key), SHORT_NAMES[key], BuildingIcons.icon_for(key))
		button.pressed.connect(_on_build_button_pressed.bind(key))
	## The hotkey badge follows the selected kind (W / T / C / H) in _refresh_upgrade_area();
	## there is no generic upgrade key.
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


func _process(delta: float) -> void:
	if is_armed() and HudMode.can_build(_mode):
		_update_ghost()
	## Prices, stats and buttons change slowly: only a click, a key or a new selection is shown at once.
	_refresh_wait -= delta
	var manager := _selection_manager()
	var selected: Node = manager.selected if manager != null else null
	if _refresh_wait > 0.0 and selected == _refreshed_for and _armed_key == _refreshed_key:
		return
	_refresh_wait = REFRESH_SECONDS
	_refreshed_for = selected
	_refreshed_key = _armed_key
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
	if not is_armed() or not HudMode.can_build(_mode):
		_hide_ghost()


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
	if selected is CollectorDrone and (selected as CollectorDrone).is_own(_local_peer_id()):
		_title_label.text = "Drone"
		_info_label.visible = true
		_info_label.text = "Right-click a mineral deposit to dig there, your Collector Hub to bring the load home, or any place to fly there."
	elif _info_label != null:
		_info_label.visible = false
		_info_label.text = ""


## While the inline destroy confirmation is showing it owns the keyboard: D / Enter confirm
## (so D, D destroys — the D press that opened the question is not seen here again),
## N / Esc cancel, and every other key press is swallowed here (before GUI and the
## unhandled pass), so no other hotkey fires behind the question. Mouse input is untouched.
func _input(event: InputEvent) -> void:
	if not event is InputEventMouseMotion:
		_refresh_wait = 0.0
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
	if not event is InputEventMouseMotion:
		_refresh_wait = 0.0
	if event is InputEventKey:
		if _handle_build_hotkey(event as InputEventKey):
			return
	if not is_armed():
		_handle_focus_click(event)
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
## does nothing. RMB while own Tower(s) are selected: _handle_attack_focus_click. RMB is
## otherwise unused while a structure is selected.
func _handle_focus_click(event: InputEvent) -> void:
	if not event is InputEventMouseButton:
		return
	var click := event as InputEventMouseButton
	if not click.pressed or click.button_index != MOUSE_BUTTON_RIGHT:
		return
	var towers := _heal_focus_towers()
	if towers.is_empty():
		_handle_attack_focus_click()
		return
	var manager := _construction_manager()
	if towers.is_empty() or manager == null:
		return
	## Same decision as the cursor (rmb_intent_at); a greyed target resets like the ground.
	var intent := RmbIntent.under_mouse(get_viewport(), _world_mouse_position(), rmb_intent_at)
	var target: Building = intent["target"] if RmbIntent.performs(intent, RmbIntent.Kind.HEAL) else null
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


## RMB with own Tower(s) selected: a Hunter in range becomes their attack focus (each tower
## that reaches him); the ground or an unreachable Hunter resets them to the nearest Hunter.
func _handle_attack_focus_click() -> void:
	var towers := _attack_focus_towers()
	var manager := _construction_manager()
	if towers.is_empty() or manager == null:
		return
	var intent := RmbIntent.under_mouse(get_viewport(), _world_mouse_position(), rmb_intent_at)
	var target: Unit = intent["target"] if RmbIntent.performs(intent, RmbIntent.Kind.ATTACK) else null
	for tower in towers:
		if target == null:
			manager.request_attack_focus(str(tower.name), "")
		elif tower.can_attack_focus(target):
			manager.request_attack_focus(str(tower.name), str(target.name))
	if target != null:
		MoveClickMarker.spawn_on(target, MoveClickMarker.ATTACK_COLOR)
	get_viewport().set_input_as_handled()


## Own combat Towers the panel manages right now (empty when RMB does not set an attack focus).
func _attack_focus_towers() -> Array[Building]:
	var towers: Array[Building] = []
	if not HudMode.can_manage_building(_mode) or is_destroy_confirm_open() or is_armed():
		return towers
	for building in _managed_buildings():
		if building.is_tower():
			towers.append(building)
	return towers


## The visible, attackable enemy Hunter under `world_pos` (nearest wins), or null.
func _hunter_at(world_pos: Vector2) -> Unit:
	var best: Unit = null
	var best_distance := INF
	for node in get_tree().get_nodes_in_group("units"):
		var unit := node as Unit
		if unit == null or unit.role() != RoleConfig.Role.HUNTER or not unit.is_attackable():
			continue
		if not VisionPresentation.can_local_see(unit):
			continue
		var distance := world_pos.distance_to(unit.global_position)
		if distance <= maxf(unit.selection_hit_radius(), 24.0) and distance < best_distance:
			best_distance = distance
			best = unit
	return best


## Own Heal Towers the panel manages right now (empty when RMB does not set a heal focus).
func _heal_focus_towers() -> Array[Building]:
	var towers: Array[Building] = []
	if not HudMode.can_manage_building(_mode) or is_destroy_confirm_open() or is_armed():
		return towers
	for building in _managed_buildings():
		if building.is_heal_tower():
			towers.append(building)
	return towers


## What a right-click at `world_pos` does while structures are managed (RmbIntent): HEAL for a
## heal focus, ATTACK for a Tower attack focus, MOVE otherwise. Read by the RMB handlers above
## and by CursorManager.
func rmb_intent_at(world_pos: Vector2) -> Dictionary:
	var towers := _heal_focus_towers()
	if towers.is_empty():
		return RmbIntent.tower_attack(_attack_focus_towers(), _hunter_at(world_pos))
	var owner_id := towers[0].owner_peer_id
	var foreign: Building = null
	var target := heal_focus_structure_at(world_pos, owner_id)
	if target == null:
		foreign = _foreign_structure_at(world_pos, owner_id)
	return RmbIntent.heal_focus(towers, target, foreign)


func _foreign_structure_at(world_pos: Vector2, owner_id: int) -> Building:
	for node in get_tree().get_nodes_in_group("buildings"):
		var structure := node as Building
		if structure == null or structure.def == null or structure.owner_peer_id == owner_id:
			continue
		if not VisionPresentation.can_local_see(structure):
			continue
		if world_pos.distance_to(structure.global_position) <= maxf(structure.selection_hit_radius(), 24.0):
			return structure
	return null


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
	var tier := TIER_KEYS.find(code) + 1
	if tier > 0 and tier <= _researched_tier():
		_on_tier_pressed(tier)
		get_viewport().set_input_as_handled()
		return true
	if not BUILD_HOTKEYS.has(code):
		return false
	var build_key: String = BUILD_HOTKEYS[code]
	_on_build_button_pressed(build_key)
	get_viewport().set_input_as_handled()
	return true


## Manage-mode keys: D destroy (asks inline); the kind's build key upgrades it — W Wall,
## T Tower, C Crystal Mine, H Heal Tower, R Research Center (WP-33 R-6). Another kind's key
## does nothing. Research Center: E opens the research panel. Tower without a specialization:
## 1–4 pick one (WP-27 U-5).
func _handle_manage_hotkey(code: Key) -> bool:
	if code == KEY_D:
		_request_destroy_confirm()
		get_viewport().set_input_as_handled()
		return true
	var kind := _primary_managed_kind()
	if code == RESEARCH_PANEL_HOTKEY and kind == BuildingDef.Kind.RESEARCH_CENTER:
		_on_research_pressed()
		get_viewport().set_input_as_handled()
		return true
	if code == DRONE_HOTKEY and kind == BuildingDef.Kind.COLLECTOR_HUB:
		_on_drone_pressed()
		get_viewport().set_input_as_handled()
		return true
	if SPEC_HOTKEYS.has(code) and kind == BuildingDef.Kind.TOWER and _spec_section.visible \
			and _spec_grid.visible:
		_on_spec_pressed(int(SPEC_HOTKEYS[code]))
		get_viewport().set_input_as_handled()
		return true
	var upgrade_key: bool = UPGRADE_HOTKEYS.has(code) and int(UPGRADE_HOTKEYS[code]) == kind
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
	if not is_armed():
		_hide_ghost()


func _on_upgrade_pressed() -> void:
	if not HudMode.can_manage_building(_mode) or is_destroy_confirm_open():
		return
	var manager := _construction_manager()
	if manager == null:
		return
	for building in _managed_buildings():
		if building.can_upgrade():
			manager.request_upgrade(building.name)


func _on_destroy_pressed() -> void:
	_request_destroy_confirm()


## Opens the research panel for the selected own Research Center (WP-27 U-4).
func _on_research_pressed() -> void:
	if not HudMode.can_manage_building(_mode) or is_destroy_confirm_open():
		return
	var buildings := _managed_buildings()
	if buildings.is_empty() or not buildings[0].is_research_center():
		return
	var panel := get_tree().get_first_node_in_group(ResearchPanel.GROUP)
	if panel != null and panel.has_method("open_for"):
		panel.call("open_for", buildings[0])


## Every selected Collector Hub builds one drone more (the host checks price and limit).
func _on_drone_pressed() -> void:
	if not HudMode.can_manage_building(_mode) or is_destroy_confirm_open():
		return
	var manager := _construction_manager()
	if manager == null:
		return
	for building in _managed_buildings():
		if building.is_collector_hub():
			manager.request_drone(building.name)


## Specializes every selected own Tower that can take `spec` (WP-27 U-5; free, once). The host
## re-checks Building.can_specialize.
func _on_spec_pressed(spec: int) -> void:
	if not HudMode.can_manage_building(_mode) or is_destroy_confirm_open():
		return
	var manager := _construction_manager()
	if manager == null:
		return
	var levels := GameManager.research_levels(_local_peer_id())
	for building in _managed_buildings():
		if Building.can_specialize(building, spec, levels):
			manager.request_specialize(building.name, spec)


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
	_hide_ghost()


func _hide_ghost() -> void:
	if _ghost != null:
		_ghost.visible = false
	if _grid_overlay != null and is_instance_valid(_grid_overlay):
		_grid_overlay.visible = false


func _primary_managed_kind() -> BuildingDef.Kind:
	var buildings := _managed_buildings()
	if buildings.is_empty() or buildings[0].def == null:
		return BuildingDef.Kind.WALL
	return buildings[0].def.kind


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
		BuildingDef.Kind.RESEARCH_CENTER:
			return "research_center"
		BuildingDef.Kind.CRYSTAL_EXTRACTOR:
			return "crystal_extractor"
		BuildingDef.Kind.COLLECTOR_HUB:
			return "collector_hub"
	return ""


func _add_tier_buttons() -> void:
	for tier in range(1, ConstructionManager.EXTRACTOR_DEF.max_level + 1):
		var button := Button.new()
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.size_flags_vertical = Control.SIZE_EXPAND_FILL
		button.text = "+%s" % StatIcons.short_number(ConstructionManager.EXTRACTOR_DEF.income_for_level(tier))
		button.add_theme_font_size_override("font_size", 16)
		for state in ["normal", "disabled"]:
			button.add_theme_stylebox_override(state, ActionButton.NORMAL_STYLE)
		button.add_theme_stylebox_override("hover", ActionButton.HOVER_STYLE)
		button.add_theme_stylebox_override("pressed", ActionButton.ARMED_STYLE)
		button.add_theme_stylebox_override("hover_pressed", ActionButton.ARMED_HOVER_STYLE)
		for state in ["font_pressed_color", "font_hover_pressed_color"]:
			button.add_theme_color_override(state, ActionButton.CAPTION_ARMED_COLOR)
		button.pressed.connect(_on_tier_pressed.bind(tier))
		_tier_grid.add_child(button)
		_tier_buttons.append(button)


## Highest Extractor tier the local player has researched.
func _researched_tier() -> int:
	return GameManager.research_level(_local_peer_id(), ResearchCatalog.CRYSTAL_EXTRACTORS)


## The tier the Extractor button builds.
func extractor_tier() -> int:
	var best := maxi(_researched_tier(), 1)
	return best if _picked_tier <= 0 else mini(_picked_tier, best)


## What is really placed for a build button: the Extractor adds the picked tier.
func placed_key(key: String) -> String:
	return ConstructionManager.extractor_key(extractor_tier()) if key == ConstructionManager.EXTRACTOR else key


## Picks a tier and gets it ready to be placed.
func _on_tier_pressed(tier: int) -> void:
	_picked_tier = tier
	if _armed_key != ConstructionManager.EXTRACTOR and not _extractor_button.disabled:
		_on_build_button_pressed(ConstructionManager.EXTRACTOR)


func _refresh_tier_buttons(crystals: float) -> void:
	var researched := _researched_tier()
	var def := ConstructionManager.EXTRACTOR_DEF
	_tier_grid.visible = researched > 0
	for i in _tier_buttons.size():
		var tier := i + 1
		var button := _tier_buttons[i]
		button.disabled = tier > researched
		button.set_pressed_no_signal(tier == extractor_tier())
		button.modulate.a = 1.0 if tier <= researched and crystals >= def.cost_for_level(tier) else 0.55
		button.tooltip_text = "Tier %d [%d]: +%s Crystals / %s s for %s Crystals%s" % [
			tier, tier, StatIcons.short_number(def.income_for_level(tier)), StatIcons.short_number(def.extractor_interval),
			StatIcons.short_number(def.cost_for_level(tier)), "" if tier <= researched else "\nResearch it in the Research Center first",
		]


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
	_refresh_tier_buttons(crystals)
	for key in BUILD_KEYS:
		var def := ConstructionManager.def_for(key)
		var button: ActionButton = _build_buttons[key]
		button.button_pressed = _armed_key == key
		button.visible = _is_useful(key)
		if def == null:
			button.disabled = true
			button.clear_cost()
			continue
		var hotkey := _hotkey_label_for(key)
		var cost := int(ConstructionManager.placement_cost(placed_key(key)))
		button.set_cost(cost, crystals >= cost)
		button.tooltip_text = "Build %s [%s]" % [def.display_name, hotkey]
		if key == ConstructionManager.EXTRACTOR:
			button.icon_texture = BuildingIcons.icon_for(placed_key(key))
			button.tooltip_text = "Build %s tier %d [%s]\nPick the tier with 1–6. Each one is bought and placed once." % [def.display_name, extractor_tier(), hotkey]
		elif key == ConstructionManager.COLLECTOR_HUB:
			button.tooltip_text += "\nIt builds drones that fetch Minerals from the map. A Hunter can destroy them."
		if not ConstructionManager.is_researched(_local_peer_id(), placed_key(key)):
			button.disabled = true
			button.clear_cost()
			button.detail_text = "Needs research"
			button.tooltip_text += "\nResearch it in the Research Center first"
			if _armed_key == key:
				_disarm()
			continue
		button.detail_text = ""
		## Limits per player: ConstructionManager.limit_for.
		var blocked_by_cap: bool = construction != null \
				and construction.is_capped(_local_peer_id(), key, false)
		if blocked_by_cap:
			button.disabled = true
			var limit := ConstructionManager.limit_for(_local_peer_id(), key)
			button.tooltip_text = "Only %s %s allowed per player" % ["one" if limit == 1 else str(limit), def.display_name]
			if _armed_key == key:
				_disarm()
		else:
			button.disabled = crystals < cost


## With the hints on, later buildings appear when the player is that far. The sandbox shows all.
func _is_useful(key: String) -> bool:
	if not SettingsManager.hints or GameManager.sandbox_mode:
		return true
	if not _useful.has(key):
		var construction := _construction_manager()
		if Guidance.build_shown(key, func(kind: BuildingDef.Kind) -> bool:
				return construction == null or construction.owned_of_kind(_local_peer_id(), kind) != null):
			_useful[key] = true
	return _useful.has(key)


func _update_ghost() -> void:
	var manager := _construction_manager()
	var key := placed_key(_armed_key)
	var def := ConstructionManager.def_for(key)
	if manager == null or def == null:
		return
	_ensure_ghost()
	var world := _world_mouse_position()
	var anchor := manager.snap_anchor(key, world)
	var valid := manager.can_place_preview(key, anchor)
	_ghost.visible = true
	_ghost.def = def
	_ghost.level = ConstructionManager.level_for(key)
	_ghost.set_placement(manager.grid, anchor, def.footprint, valid)
	## Heal Tower: preview the heal radius while placing it.
	_ghost.set_effect_radius(def.heal_radius if def.kind == BuildingDef.Kind.HEAL_TOWER else 0.0)
	_grid_overlay.show_around(manager.grid, manager.grid.world_to_cell(world), manager.cell_buildable,
			def.kind == BuildingDef.Kind.WALL)


func _try_place() -> void:
	if not HudMode.can_build(_mode):
		_disarm()
		return
	var manager := _construction_manager()
	var key := placed_key(_armed_key)
	var def := ConstructionManager.def_for(key)
	if manager == null or def == null:
		return
	var anchor := manager.snap_anchor(key, _world_mouse_position())
	if not manager.can_place_preview(key, anchor):
		return
	## The Runner walks to the site and builds there (BuildOrder). Shift/Ctrl+LMB queues the
	## site after the current ones and keeps placement armed, like move waypoints.
	var queue := SelectionManager.is_chain_modifier_held()
	manager.request_build(key, anchor, queue)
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
	var level_suffix := " (building...)" if building.state == Building.State.UNDER_CONSTRUCTION else ""
	var level_word := "Tier" if def.is_tiered() else "Lv"
	if buildings.size() > 1:
		_selected_name.text = "%s ×%d — %s %d / %d%s" % [
			def.display_name,
			buildings.size(),
			level_word,
			building.level,
			def.max_level,
			level_suffix,
		]
	else:
		_selected_name.text = "%s — %s %d / %d%s" % [
			def.display_name,
			level_word,
			building.level,
			def.max_level,
			level_suffix,
		]
	_selected_icon.texture = BuildingIcons.icon_for_def(def, building.level)
	_bind_building_stat_rows(building)
	_refresh_upgrade_area(building)
	_refresh_research_button(building)
	_refresh_drone_button(building)
	_refresh_spec_section(buildings)
	var group_count := buildings.size()
	_destroy_button.action_name = "Destroy" if group_count <= 1 else "Destroy all"
	_destroy_button.tooltip_text = "Destroy selected structure(s) — asks for confirmation (D)"
	_refresh_footer_visibility()


## Research Center: the [E] Research button opens its panel (only once it is built).
func _refresh_research_button(building: Building) -> void:
	var is_center := building.is_research_center()
	_research_button.visible = is_center
	if not is_center:
		return
	var built := building.state != Building.State.UNDER_CONSTRUCTION
	_research_button.disabled = not built
	_research_button.detail_text = ""
	if not built:
		_research_button.detail_text = "after construction"
	elif not building.research_id.is_empty():
		var def := ResearchCatalog.get_def(building.research_id)
		_research_button.detail_text = "%s — %s s" % [
			def.display_name if def != null else building.research_id,
			StatIcons.short_number(ceilf(building.research_left)),
		]


## Collector Hub: the [V] Build drone button with its price, the queue and the limit.
func _refresh_drone_button(building: Building) -> void:
	_drone_button.visible = building.is_collector_hub()
	if not _drone_button.visible:
		return
	var factory := building.drone_factory()
	var cost := building.def.collector_drone_cost
	var affordable := GameManager.crystals_for(_local_peer_id()) >= cost
	var built := building.state != Building.State.UNDER_CONSTRUCTION
	_drone_button.set_cost(int(cost), affordable)
	_drone_button.disabled = not affordable or not factory.has_room()
	_drone_button.tooltip_text = "Build a drone that fetches Minerals [V]\nSelect it and right-click to send it to a deposit or anywhere else. The Hunter can destroy it."
	if not built:
		_drone_button.detail_text = "after construction"
	elif factory.queued > 0:
		_drone_button.detail_text = "%d in work — %d %%" % [factory.queued, int(factory.progress * 100.0)]
	elif not factory.has_room():
		_drone_button.detail_text = "limit reached"
	else:
		_drone_button.detail_text = "%s s" % StatIcons.short_number(building.def.collector_drone_seconds)


## Tower specialization (WP-27 U-5): own Tower(s) without a spec get four [1]–[4] buttons, each
## disabled until its research is done; a Tower with a spec shows it instead (never switched).
func _refresh_spec_section(buildings: Array[Building]) -> void:
	var tower: Building = buildings[0] if not buildings.is_empty() else null
	var show_section := tower != null and tower.is_tower()
	_spec_section.visible = show_section
	if not show_section:
		return
	if tower.tower_spec >= 0:
		_spec_grid.visible = false
		_spec_label.text = "Specialization: %s" % TowerSpecText.stat_line(tower)
		_spec_label.tooltip_text = TowerSpecText.tooltip(tower)
		return
	_spec_grid.visible = true
	_spec_label.text = "Specialize (free, once) [1]–[4]"
	_spec_label.tooltip_text = "Each specialization needs its research in your Research Center"
	var levels := GameManager.research_levels(_local_peer_id())
	for spec in _spec_buttons.size():
		var button := _spec_buttons[spec]
		var research := ResearchCatalog.get_def(ResearchCatalog.research_for_spec(spec))
		var allowed := false
		for building in buildings:
			if Building.can_specialize(building, spec, levels):
				allowed = true
				break
		button.disabled = not allowed
		if allowed:
			button.tooltip_text = "%s — %s [%d]" % [
				SPEC_NAMES[spec], research.description if research != null else "", spec + 1
			]
		elif tower.state == Building.State.UNDER_CONSTRUCTION:
			button.tooltip_text = "The Tower is still being built"
		else:
			button.tooltip_text = "Needs research: %s (Research Center)" % (
				research.display_name if research != null else SPEC_NAMES[spec]
			)


## "Frost" for a BuildingDef.TowerSpec value ("" for none / invalid).
static func spec_name(spec: int) -> String:
	if spec < 0 or spec >= SPEC_NAMES.size():
		return ""
	return SPEC_NAMES[spec]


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
					"No shield",
					"Shield — comes from the Wall Shield research (Research Center)",
				)
		BuildingDef.Kind.CRYSTAL_MINE, BuildingDef.Kind.CRYSTAL_EXTRACTOR:
			_stat_tertiary.clear_row()
			_stat_quaternary.clear_row()
			_stat_tertiary.visible = false
			_stat_quaternary.visible = false
			_stat_secondary.visible = true
			var output := def.income_for_level(building.level)
			var rate := "%s / %ss" % [
				StatIcons.short_number(output),
				StatIcons.short_number(def.income_interval()),
			]
			_stat_secondary.bind_text(BuildingIcons.crystal_icon(), rate, "Crystal output")
		BuildingDef.Kind.COLLECTOR_HUB:
			_stat_tertiary.visible = false
			_stat_quaternary.visible = false
			_stat_secondary.visible = true
			_stat_secondary.bind_text(BuildingIcons.mineral_icon(), "%d / %d drones" % [
				DroneFactory.count_for(get_tree(), building.owner_peer_id), DroneFactory.limit_for(get_tree(), building.owner_peer_id)
			], "Your drones, and how many your Collector Hubs allow")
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
				"Heal per pulse (one target, +15 % per level)",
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
		BuildingDef.Kind.RESEARCH_CENTER:
			## Running research + the unlocked research tier (= the center's level).
			_stat_secondary.visible = true
			_stat_tertiary.visible = true
			_stat_quaternary.visible = false
			_stat_quaternary.clear_row()
			var running := "Idle"
			if not building.research_id.is_empty():
				var research := ResearchCatalog.get_def(building.research_id)
				running = "%s %s s" % [
					research.display_name if research != null else building.research_id,
					StatIcons.short_number(ceilf(building.research_left)),
				]
			_stat_secondary.bind_text(StatIcons.icon(StatBlock.Stat.MAGIC_DAMAGE), running, "Running research")
			_stat_tertiary.bind_text(
				StatIcons.icon(StatBlock.Stat.DEFENSE),
				"Tier %d" % building.level,
				"Research tiers unlocked (one per Research Center level)",
			)
		_:
			_stat_secondary.visible = false
			_stat_tertiary.visible = false
			_stat_quaternary.visible = false


func _refresh_upgrade_area(building: Building) -> void:
	var def := building.def
	var at_max_level := building.level >= def.max_level
	## Extractors and Collector Hubs are never upgraded.
	var fixed := def.is_tiered() or def.max_level <= 1
	_max_level_label.visible = at_max_level and not fixed
	_upgrade_area.visible = not at_max_level and not fixed
	if _upgrade_hint != null:
		_upgrade_hint.visible = false
	if at_max_level or fixed:
		return
	var cost := building.next_upgrade_cost()
	var minerals := building.next_upgrade_minerals()
	var peer_id := _local_peer_id()
	var enough_crystals := GameManager.crystals_for(peer_id) >= cost
	var enough_minerals := GameManager.minerals_for(peer_id) >= minerals
	var affordable := enough_crystals and enough_minerals
	var manager := _construction_manager()
	var missing: Array[BuildingRequirement] = []
	if manager != null:
		missing = manager.unmet_requirements(peer_id, def, building.level + 1)
	var upgrading := building.state == Building.State.UPGRADING
	_upgrade_button.visible = true
	_upgrade_button.hotkey = _upgrade_hotkey_label(def.kind)
	_upgrade_button.icon_texture = _upgrade_icon_for(def.kind)
	_upgrade_button.set_cost(int(cost), enough_crystals)
	_upgrade_button.set_minerals(int(minerals), enough_minerals)
	if upgrading:
		_upgrade_button.action_name = "Upgrading…"
		_upgrade_button.detail_text = "to Lv %d" % (building.level + 1)
	else:
		_upgrade_button.action_name = "Upgrade all" if _managed_buildings().size() > 1 else "Upgrade"
		_upgrade_button.detail_text = _upgrade_delta_text(building)
		if not missing.is_empty():
			_upgrade_button.detail_text = "Needs " + missing[0].label()
	var hotkeys := _upgrade_hotkey_label(def.kind)
	_upgrade_button.tooltip_text = "%s [%s]" % [_upgrade_tooltip_for(def.kind), hotkeys]
	for line in missing:
		_upgrade_button.tooltip_text += "\nLevel %d needs: %s" % [building.level + 1, line.label()]
	if not enough_crystals:
		_upgrade_button.tooltip_text += "\nNot enough Crystals"
	if not enough_minerals:
		_upgrade_button.tooltip_text += "\nNot enough Minerals: " + (
			"dig at a deposit in the lowland" if MineralMining.is_unlocked(peer_id)
			else "research Mineral Mining in the Research Center first")
	_upgrade_button.disabled = not building.can_upgrade() or not affordable or not missing.is_empty()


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
		"research_center":
			return "R"
		"collector_hub":
			return "V"
		"crystal_extractor":
			return "E"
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
		BuildingDef.Kind.HEAL_TOWER:
			return StatIcons.icon(StatBlock.Stat.HEALTH_REGENERATION)
		_:
			return StatIcons.icon(StatBlock.Stat.MELEE_DAMAGE)


## The key that upgrades this kind: its build key (W Wall, T Tower, C Crystal Mine,
## H Heal Tower; WP-33 R-6).
func _upgrade_hotkey_label(kind: BuildingDef.Kind) -> String:
	for code in UPGRADE_HOTKEYS:
		if UPGRADE_HOTKEYS[code] == kind:
			return OS.get_keycode_string(code)
	return ""


func _upgrade_tooltip_for(kind: BuildingDef.Kind) -> String:
	match kind:
		BuildingDef.Kind.WALL:
			return "Raise wall HP (+20 % per level)"
		BuildingDef.Kind.TOWER:
			return "Raise tower HP and damage (+15 % per level)"
		BuildingDef.Kind.CRYSTAL_MINE:
			return "Raise crystal output"
		BuildingDef.Kind.HEAL_TOWER:
			return "Raise heal tower HP and heal (+15 % per level)"
		BuildingDef.Kind.RESEARCH_CENTER:
			return "Unlock the next research tier"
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
			return "+%s HP" % StatIcons.short_number(hp_gain)
		BuildingDef.Kind.TOWER:
			var base_damage := def.tower_base_stats.ranged_damage if def.tower_base_stats != null else 0.0
			var gain := base_damage * (def.tower_damage_multiplier(next_level) - def.tower_damage_multiplier(building.level))
			return "+%s Damage" % StatIcons.short_number(gain)
		BuildingDef.Kind.HEAL_TOWER:
			var heal_gain := def.heal_amount_for_level(next_level) - def.heal_amount_for_level(building.level)
			return "+%s HP / pulse" % StatIcons.short_number(heal_gain)
		BuildingDef.Kind.CRYSTAL_MINE:
			var cur_out := def.mine_output_for_level(building.level)
			var next_out := def.mine_output_for_level(next_level)
			return "+%s / %ss" % [
				StatIcons.short_number(next_out - cur_out),
				StatIcons.short_number(def.mine_interval),
			]
		BuildingDef.Kind.RESEARCH_CENTER:
			return "Research tier %d" % next_level
		_:
			return ""


func _heal_interval_text(interval: float) -> String:
	if interval <= 0.0:
		return "—"
	return "%ss (%s/s)" % [StatIcons.two_decimals(interval), StatIcons.two_decimals(1.0 / interval)]


func _ensure_ghost() -> void:
	if _ghost != null and is_instance_valid(_ghost):
		return
	_ghost = BuildGhost.new()
	_ghost.name = "BuildGhost"
	var host := get_tree().current_scene
	if host == null:
		host = get_parent()
	host.add_child(_ghost)
	_grid_overlay = BuildGridOverlay.new()
	_grid_overlay.name = "BuildGridOverlay"
	_grid_overlay.visible = false
	host.add_child(_grid_overlay)


func _world_mouse_position() -> Vector2:
	if get_viewport().get_camera_2d() == null:
		return Vector2.ZERO
	return WorldView.screen_to_world(get_viewport(), get_viewport().get_mouse_position())


func _construction_manager() -> ConstructionManager:
	var tree := get_tree()
	if tree == null:
		return null
	return tree.get_first_node_in_group("construction_manager") as ConstructionManager


func _selection_manager() -> SelectionManager:
	return SelectionQueries.manager(get_tree())


func _local_peer_id() -> int:
	return GameManager.local_peer_id()

extends CanvasLayer
## Match HUD: phase status, selection panel, and minimap.
## Bottom chrome is laid out at runtime so panels do not overlap across resolutions.

const SANDBOX_CONTROLS := preload("res://game/match/sandbox_controls.gd")
const RUNNER_DODGE_SLOT := preload("res://ui/hud/runner_dodge_slot.gd")

const MARGIN := 16.0
const GAP := 12.0
const MINIMAP_SIZE := Vector2(220.0, 146.0)
const TIMER_SIZE := Vector2(220.0, 36.0)
## Hunter skill bar Q / W / E / R (WP-32): 2x2 grid of 70 px slots inside the selection strip.
const SKILL_BAR_SIZE := Vector2(150.0, 150.0)
## Includes the in-panel skill slot (LoL-style) so the skill bar never sits beside the strip.
const SELECTION_SIZE := Vector2(640.0, 200.0)
const BUILDING_SIZE := Vector2(420.0, 600.0)
## Hunter level-up popup: four compact 124x146 StatUpgradeCards, one per skill Q / W / E / R
## (WP-32), + a one-line header (18 pt title, 14 pt key hint). Same height as the selection panel; it sits directly right of it
## (_layout_chrome).
const UPGRADE_SIZE := Vector2(548.0, 200.0)
## The Hunter's item slots (2 x 3), directly left of the selection panel.
const INVENTORY_SIZE := Vector2(134.0, 200.0)
const STATUS_TOP := 72.0
const STATUS_HEIGHT := 56.0
const RESOURCE_CLEARANCE := 280.0
## Left edge of the status band: clears the 460 px god-mode column (x 16–476 + gap, see
## game/sandbox/sandbox_layout.gd COLUMN_WIDTH). Fixed in every match, so the status line
## never moves when the sandbox chrome appears.
const STATUS_LEFT := 488.0

@onready var _root: Control = %Root
@onready var _status: Label = %Status
@onready var _selection_panel: SelectionPanel = %SelectionPanel
@onready var _minimap: MatchMinimap = %Minimap
@onready var _match_timer: Control = %MatchTimer
@onready var _building_panel: Control = %BuildingPanel
@onready var _hunter_skill_bar: Control = %HunterSkillBar
@onready var _hunter_upgrade_panel: Control = %HunterUpgradePanel
@onready var _hunter_inventory_panel: Control = %HunterInventoryPanel
@onready var _resource_bar: Control = %ResourceBar

## Seconds between two refreshes of the texts and the selection panel; a new selection shows at once.
const REFRESH_SECONDS := 1.0 / 15.0

## Under the resource bar; the alerts sit below the objective.
const OBJECTIVE_TOP := 72.0

var _objective := ObjectivePanel.new()
var _alert := AlertBanner.new()
var _refresh_wait := 0.0
var _refreshed_for: Variant = null
var _layout_signature := ""


func _ready() -> void:
	SettingsMenu.attach(_root)
	SoundManager.ensure_music()
	if GameManager.sandbox_mode:
		_root.add_child(SANDBOX_CONTROLS.new())
	_status.visible = GameManager.sandbox_mode
	_objective.visible = not GameManager.sandbox_mode
	_root.add_child(_objective)
	_root.add_child(_alert)
	_root.move_child(_objective, 0)
	_add_feedback()
	GameManager.match_finished.connect(_on_match_finished)
	GameManager.phase_changed.connect(_on_phase_changed)
	if not get_viewport().size_changed.is_connected(_on_viewport_size_changed):
		get_viewport().size_changed.connect(_on_viewport_size_changed)
	_nest_skill_bar_into_selection()
	_layout_chrome(true)
	_refresh()


func _process(delta: float) -> void:
	_refresh_wait -= delta
	var manager := SelectionQueries.manager(get_tree())
	var selected: Node = manager.selected if manager != null else null
	if _refresh_wait > 0.0 and selected == _refreshed_for:
		return
	_refresh_wait = REFRESH_SECONDS
	_refreshed_for = selected
	_refresh()
	## Layout only when role / upgrade visibility / size signature changes.
	_layout_chrome(false)


## Sounds and warnings; a server or a bot has nobody to warn.
func _add_feedback() -> void:
	if LaunchOptions.server_mode or not LaunchOptions.bot_role.is_empty():
		return
	var feedback := MatchFeedback.new()
	add_child(feedback)
	feedback.warned.connect(_alert.warn)
	feedback.pinged.connect(_minimap.ping)


func _nest_skill_bar_into_selection() -> void:
	if _hunter_skill_bar == null or _selection_panel == null:
		return
	var slot := _selection_panel.get_node_or_null("%SkillSlot") as Control
	if slot == null:
		return
	if _hunter_skill_bar.get_parent() != slot:
		_hunter_skill_bar.reparent(slot)
	_hunter_skill_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hunter_skill_bar.offset_left = 0.0
	_hunter_skill_bar.offset_top = 0.0
	_hunter_skill_bar.offset_right = 0.0
	_hunter_skill_bar.offset_bottom = 0.0
	_hunter_skill_bar.custom_minimum_size = SKILL_BAR_SIZE
	## WP-27: the Runner's Dodge Roll slot shares the skill slot (built in code).
	if slot.get_node_or_null("RunnerDodgeSlot") == null:
		var dodge_slot := RUNNER_DODGE_SLOT.new() as Control
		slot.add_child(dodge_slot)
		dodge_slot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	slot.visible = _skill_slot_wanted()


## The skill slot shows the Hunter's skill bar, or a Runner's cliff jump and Dodge Roll.
func _skill_slot_wanted() -> bool:
	return _local_role() in [RoleConfig.Role.HUNTER, RoleConfig.Role.RUNNER]


func _on_viewport_size_changed() -> void:
	_layout_chrome(true)


func _on_match_finished(_winner_team: String) -> void:
	VictoryScreen.open_over(self, GameManager.last_result)


func _on_phase_changed(phase: GameManager.Phase) -> void:
	if phase == GameManager.Phase.ENDED:
		_objective.hide() ## They would shine through the result screen.
		_alert.hide()
	_layout_chrome(true)


func _refresh() -> void:
	if GameManager.sandbox_mode:
		_refresh_sandbox_status()
	else:
		_objective.show_objective(MatchObjective.next(MatchObjective.read(get_tree())))
	_place_under(_objective, OBJECTIVE_TOP)
	_place_under(_alert, OBJECTIVE_TOP + (_objective.size.y if _objective.visible else STATUS_HEIGHT + GAP) + GAP)
	_refresh_selection_panel()


## Centred on the screen at this height.
func _place_under(control: Control, top: float) -> void:
	control.position = Vector2((_root.size.x - control.size.x) * 0.5, top)


## The sandbox is for trying things out: phase, unit and keys in small print.
func _refresh_sandbox_status() -> void:
	var timer := ""
	if GameManager.phase == GameManager.Phase.RUNNER_PREPARATION:
		timer = " | preparation %s" % MatchObjective.clock(ceili(GameManager.time_left))
	elif GameManager.phase == GameManager.Phase.HUNTER_ACTIVE:
		timer = " | hunter is in the match"
	var controls := "Click a character to play it | RMB command | F centers on it (hold to follow)"
	if LaunchOptions.sandbox_enabled:
		controls += " | G toggles the god-mode panel | F2 all values"
	_status.text = "\n".join(["%s%s" % [GameManager.phase_label(), timer], _local_unit_text(), controls])


func _refresh_selection_panel() -> void:
	if _selection_panel == null:
		return
	var manager := SelectionQueries.manager(get_tree())
	if manager == null:
		_selection_panel.bind_selection(null, false)
		return
	_selection_panel.bind_selection(manager.selected, manager.is_controllable_selected())


func _layout_chrome(force: bool) -> void:
	if _root == null:
		return
	var view := _root.get_viewport_rect().size
	if view.x < 32.0 or view.y < 32.0:
		return

	var is_runner := _local_role() == RoleConfig.Role.RUNNER
	var is_hunter := _local_role() == RoleConfig.Role.HUNTER
	var upgrade_visible := _hunter_upgrade_panel != null and _hunter_upgrade_panel.visible
	var skill_slot_wanted := _skill_slot_wanted()
	var signature := "%dx%d|%s|%s|%s|%s" % [
		int(view.x),
		int(view.y),
		str(is_runner),
		str(is_hunter),
		str(upgrade_visible),
		str(skill_slot_wanted),
	]
	if not force and signature == _layout_signature:
		return
	_layout_signature = signature

	var reserve_building := is_runner
	var left_bound := MARGIN + MINIMAP_SIZE.x + GAP
	var right_bound := view.x - MARGIN
	if reserve_building:
		right_bound -= BUILDING_SIZE.x + GAP

	var middle := maxf(right_bound - left_bound, 0.0)
	## Selection strip owns the skill bar slot internally (no side overlap). It is centred
	## on the screen, pushed inwards only if it would hit the minimap / building panel.
	var selection_width := clampf(middle, 0.0, SELECTION_SIZE.x)
	var cluster_left := clampf(
		(view.x - selection_width) * 0.5, left_bound, maxf(right_bound - selection_width, left_bound)
	)
	var bottom_inset := MARGIN

	_place_anchored(
		_minimap,
		Control.PRESET_BOTTOM_LEFT,
		MARGIN,
		MARGIN + MINIMAP_SIZE.x,
		bottom_inset + MINIMAP_SIZE.y,
		bottom_inset,
		MINIMAP_SIZE
	)
	## Elapsed-match clock sits directly above the minimap (same width).
	var timer_bottom := bottom_inset + MINIMAP_SIZE.y + GAP
	_place_anchored(
		_match_timer,
		Control.PRESET_BOTTOM_LEFT,
		MARGIN,
		MARGIN + TIMER_SIZE.x,
		timer_bottom + TIMER_SIZE.y,
		timer_bottom,
		TIMER_SIZE
	)
	_place_anchored(
		_selection_panel,
		Control.PRESET_BOTTOM_LEFT,
		cluster_left,
		cluster_left + selection_width,
		bottom_inset + SELECTION_SIZE.y,
		bottom_inset,
		Vector2(selection_width, SELECTION_SIZE.y)
	)
	var skill_slot := _selection_panel.get_node_or_null("%SkillSlot") as Control
	if skill_slot != null:
		skill_slot.visible = skill_slot_wanted
		if _hunter_skill_bar != null and _hunter_skill_bar.get_parent() != skill_slot:
			_nest_skill_bar_into_selection()

	if _building_panel != null:
		_place_anchored(
			_building_panel,
			Control.PRESET_BOTTOM_RIGHT,
			-(MARGIN + BUILDING_SIZE.x),
			-MARGIN,
			bottom_inset + BUILDING_SIZE.y,
			bottom_inset,
			BUILDING_SIZE
		)
		if _building_panel.has_method("notify_hud_layout"):
			_building_panel.call("notify_hud_layout")

	if _hunter_inventory_panel != null:
		var inventory_left := cluster_left - GAP - INVENTORY_SIZE.x
		var inventory_inset := bottom_inset
		if inventory_left < left_bound:
			## Too narrow to sit between the minimap and the strip: on top of the strip instead.
			inventory_left = cluster_left
			inventory_inset += SELECTION_SIZE.y + GAP
		_place_anchored(
			_hunter_inventory_panel,
			Control.PRESET_BOTTOM_LEFT,
			inventory_left,
			inventory_left + INVENTORY_SIZE.x,
			inventory_inset + INVENTORY_SIZE.y,
			inventory_inset,
			INVENTORY_SIZE
		)

	if _hunter_upgrade_panel != null:
		## Directly right of the selection panel, same bottom line and height, so the
		## level / stats / skill bar strip and the level-up cards read as one bottom band.
		var upgrade_left := cluster_left + selection_width + GAP
		if upgrade_left + UPGRADE_SIZE.x <= view.x - MARGIN:
			_place_anchored(
				_hunter_upgrade_panel,
				Control.PRESET_BOTTOM_LEFT,
				upgrade_left,
				upgrade_left + UPGRADE_SIZE.x,
				bottom_inset + UPGRADE_SIZE.y,
				bottom_inset,
				UPGRADE_SIZE
			)
		else:
			## Too narrow to sit beside it: stack above the selection band instead.
			var upgrade_inset := bottom_inset + SELECTION_SIZE.y + GAP
			_place_anchored(
				_hunter_upgrade_panel,
				Control.PRESET_BOTTOM_RIGHT,
				-(MARGIN + UPGRADE_SIZE.x),
				-MARGIN,
				upgrade_inset + UPGRADE_SIZE.y,
				upgrade_inset,
				UPGRADE_SIZE
			)

	## The level-up popup now lives in the bottom band, so the status line only clears the
	## building panel.
	_layout_status(reserve_building, false)
	if _resource_bar != null:
		_resource_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_resource_bar.offset_left = -RESOURCE_CLEARANCE * 0.5
		_resource_bar.offset_right = RESOURCE_CLEARANCE * 0.5
		_resource_bar.offset_top = 16.0
		_resource_bar.offset_bottom = 64.0


func _layout_status(clear_building: bool, clear_upgrade: bool) -> void:
	if _status == null:
		return
	var left := STATUS_LEFT
	var right_clear := RESOURCE_CLEARANCE
	if clear_building:
		right_clear = maxf(right_clear, BUILDING_SIZE.x + MARGIN + GAP)
	if clear_upgrade:
		right_clear = maxf(right_clear, UPGRADE_SIZE.x + MARGIN + GAP)
	_status.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_status.offset_left = left
	_status.offset_right = -right_clear
	_status.offset_top = STATUS_TOP
	_status.offset_bottom = STATUS_TOP + STATUS_HEIGHT


func _place_anchored(
	control: Control,
	preset: Control.LayoutPreset,
	left: float,
	right: float,
	top: float,
	bottom: float,
	size: Vector2
) -> void:
	if control == null:
		return
	control.set_anchors_preset(preset)
	control.offset_left = left
	control.offset_right = right
	control.offset_top = -top
	control.offset_bottom = -bottom
	control.custom_minimum_size = size


func _local_role() -> int:
	var id := GameManager.local_peer_id()
	if not GameManager.players.has(id):
		return GameManager.ANY_ROLE
	return int(GameManager.players[id].get("role", GameManager.ANY_ROLE))


func _local_unit_text() -> String:
	var id := GameManager.local_peer_id()
	if not GameManager.players.has(id):
		return "Waiting for the roster"
	var entry: Dictionary = GameManager.players[id]
	var role_id := int(entry.get("role", GameManager.ANY_ROLE))
	var role_name := GameManager.role_label(role_id)
	var player_name := str(entry.get("name", "Player"))
	if GameManager.is_eliminated(id):
		return "%s — %s eliminated (observing)" % [player_name, role_name]
	var unit := SelectionQueries.unit_for_peer(get_tree(), id, false)
	if unit != null:
		var maximum := unit.stats.final_value(StatBlock.Stat.MAX_HEALTH)
		return "%s — %s | HP %.0f / %.0f" % [player_name, role_name, unit.health.current, maximum]
	if role_id == RoleConfig.Role.HUNTER and GameManager.phase == GameManager.Phase.RUNNER_PREPARATION:
		return "%s — Hunter, waiting for preparation to end" % player_name
	return "%s — %s, waiting to spawn" % [player_name, role_name]

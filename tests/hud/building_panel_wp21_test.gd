extends Node
## Headless checks for WP-21 (build panel rework) + the WP-24 build slot: `[Hotkey] Name`
## captions, inline destroy confirmation (no ConfirmationDialog), direct tower picks 1–4,
## direct Heal Tower picks 1–2, W / C upgrades (no U key), and the grids staying inside the
## panel.
##   godot --headless --path . res://tests/hud/building_panel_wp21_test.tscn

const WALL_SCENE := preload("res://src/buildings/wall.tscn")
const TOWER_SCENE := preload("res://src/buildings/tower.tscn")
const MINE_SCENE := preload("res://src/buildings/crystal_mine.tscn")
const HEAL_TOWER_SCENE := preload("res://src/buildings/heal_tower.tscn")
const ActionButton := preload("res://ui/hud/widgets/hotkey_action_button.gd")

var _failures: PackedStringArray = PackedStringArray()

@onready var _panel: BuildingPanel = %BuildingPanel
@onready var _selection: SelectionManager = %SelectionManager
@onready var _construction: ConstructionManager = %ConstructionManager


func _ready() -> void:
	GameManager.prepare_game_test()
	GameManager.grant_crystals(1, 1000000.0)
	## Drive the panel by hand so the checks never race its own _process.
	_panel.set_process(false)
	_selection.set_process(false)
	_test_captions()
	_test_no_confirmation_dialog()
	_test_inline_destroy_confirm()
	_test_confirm_blocks_other_hotkeys()
	_test_selection_and_mode_change_cancel()
	_test_minimized_panel_never_confirms()
	_test_direct_tower_picks()
	_test_group_tower_picks()
	_test_plain_upgrades()
	_test_upgrade_caption_follows_kind()
	_test_heal_tower_picks_and_focus()
	_test_group_heal_tower_picks()
	await _test_layout_fits_panel()
	if _failures.is_empty():
		print("PASS: building panel wp21")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _test_captions() -> void:
	var expected := {
		"WallButton": "[W] Wall",
		"TowerButton": "[T] Tower",
		"MineButton": "[C] Mine",
		"HealTowerButton": "[H] Heal Tower",
		"UpgradeButton": "[W] Upgrade",
		"DestroyButton": "[D] Destroy",
		"YesButton": "[D] Yes",
		"NoButton": "[N] No",
		"PickDamageButton": "[1] Damage",
		"PickSpeedButton": "[2] Speed",
		"PickCritButton": "[3] Crit",
		"PickRangeButton": "[4] Range",
		"PickHealAmountButton": "[1] Amount",
		"PickHealFrequencyButton": "[2] Frequency",
	}
	for node_name in expected:
		var button := _panel.get_node_or_null("%" + node_name) as ActionButton
		_check(button != null, "%s is a HotkeyActionButton" % node_name)
		if button == null:
			continue
		_check(
			button.caption() == expected[node_name],
			"%s caption is '%s' (got '%s')" % [node_name, expected[node_name], button.caption()]
		)
		_check(button.focus_mode == Control.FOCUS_NONE, "%s never takes keyboard focus" % node_name)
	var wall_button := _panel.get_node("%WallButton") as ActionButton
	_check(wall_button.toggle_mode, "build buttons are toggles (armed state)")
	_check(wall_button.icon_texture != null, "build buttons fall back to the BuildingIcons art")


func _test_no_confirmation_dialog() -> void:
	for child in _panel.get_children():
		_check(not child is ConfirmationDialog, "the panel has no ConfirmationDialog child")


func _test_inline_destroy_confirm() -> void:
	var wall := _owned(WALL_SCENE, "ConfirmWall")
	_select(wall)
	_check(_panel._mode == HudMode.Mode.BUILDING_MANAGE, "selecting an own wall enters BUILDING_MANAGE")
	_unhandled_key(KEY_D)
	_check(_panel.is_destroy_confirm_open(), "D opens the inline confirmation")
	_check(_panel._confirm_row.visible, "the confirm row is shown")
	_check(not _panel._destroy_button.visible, "the Destroy button is swapped out")
	_input_key(KEY_N)
	_check(not _panel.is_destroy_confirm_open(), "N cancels")
	_check(_panel._destroy_button.visible, "Destroy is back after cancel")
	_check(not wall.is_queued_for_deletion(), "cancel keeps the wall")

	_panel._on_destroy_pressed()
	_check(_panel.is_destroy_confirm_open(), "the Destroy button opens the confirmation")
	_input_key(KEY_ESCAPE)
	_check(not _panel.is_destroy_confirm_open(), "Esc cancels")

	_panel._on_destroy_pressed()
	_panel._no_button.pressed.emit()
	_check(not _panel.is_destroy_confirm_open(), "the No button cancels")

	## One real D key event runs _input first (question not open yet: ignored) and then
	## _unhandled_input (opens it): the opening D must not confirm on its own.
	var d_press := _key(KEY_D)
	_panel._input(d_press)
	_panel._unhandled_input(d_press)
	_refresh()
	_check(_panel.is_destroy_confirm_open(), "the first D opens the confirmation")
	_check(not wall.is_queued_for_deletion(), "the first D alone destroys nothing")
	_input_key(KEY_Y)
	_check(_panel.is_destroy_confirm_open() and not wall.is_queued_for_deletion(),
		"Y no longer confirms (swallowed while the question shows)")
	_input_key(KEY_D)
	_check(not _panel.is_destroy_confirm_open(), "the second D closes the confirmation")
	_check(wall.is_queued_for_deletion(), "D, D destroys the wall")
	_selection.clear_selection()
	_refresh()

	var enter_wall := _owned(WALL_SCENE, "EnterWall")
	_select(enter_wall)
	_unhandled_key(KEY_D)
	_input_key(KEY_ENTER)
	_check(enter_wall.is_queued_for_deletion(), "Enter confirms too")
	_selection.clear_selection()
	_refresh()

	var yes_wall := _owned(WALL_SCENE, "YesWall")
	_select(yes_wall)
	_panel._on_destroy_pressed()
	_panel._yes_button.pressed.emit()
	_check(yes_wall.is_queued_for_deletion(), "the Yes button confirms")
	_selection.clear_selection()
	_refresh()


func _test_confirm_blocks_other_hotkeys() -> void:
	var wall := _owned(WALL_SCENE, "BlockWall")
	_select(wall)
	_unhandled_key(KEY_D)
	_input_key(KEY_W)
	_check(wall.state == Building.State.IDLE, "W does nothing while the confirmation is open")
	_check(_panel.is_destroy_confirm_open(), "other keys keep the confirmation open")
	_check(not _panel._handle_build_hotkey(_key(KEY_W)), "the unhandled pass ignores keys while confirming")
	_input_key(KEY_N)
	_free(wall)


func _test_selection_and_mode_change_cancel() -> void:
	var first := _owned(WALL_SCENE, "CancelWallA")
	var second := _owned(WALL_SCENE, "CancelWallB")
	_select(first)
	_unhandled_key(KEY_D)
	_select(second)
	_check(not _panel.is_destroy_confirm_open(), "a selection change cancels the confirmation")
	_check(not first.is_queued_for_deletion(), "the first wall survives the cancelled question")
	_unhandled_key(KEY_D)
	_selection.clear_selection()
	_refresh()
	_check(_panel._mode == HudMode.Mode.NONE, "clearing the selection leaves BUILDING_MANAGE")
	_check(not _panel.is_destroy_confirm_open(), "a mode change cancels the confirmation")
	_free(first)
	_free(second)


func _test_minimized_panel_never_confirms() -> void:
	## Review fix: the confirm row lives in the hidden content, so a minimized panel must never
	## hold an invisible question that swallows the keyboard.
	var wall := _owned(WALL_SCENE, "MinimizeWall")
	_select(wall)
	_unhandled_key(KEY_D)
	_check(_panel.is_destroy_confirm_open(), "D opens the confirmation before minimizing")
	_panel._on_minimize_pressed()
	_check(not _panel.is_destroy_confirm_open(), "minimizing cancels an open confirmation")
	_unhandled_key(KEY_D)
	_check(not _panel.is_destroy_confirm_open(), "D does nothing while the panel is minimized")
	_input_key(KEY_D)
	_check(not wall.is_queued_for_deletion(), "D while minimized destroys nothing")
	_panel._on_minimize_pressed()
	_check(not _panel._is_minimized, "the panel expands again")
	_free(wall)


func _test_direct_tower_picks() -> void:
	var tower := _owned(TOWER_SCENE, "PickTower")
	_select(tower)
	_unhandled_key(KEY_3)
	_check(tower.state == Building.State.UPGRADING, "key 3 upgrades a selected tower without pressing T / U")
	_check(tower.pending_tower_pick() == BuildingDef.TowerPath.CRIT, "key 3 queues the Crit pick")
	_free(tower)
	var t_tower := _owned(TOWER_SCENE, "TTower")
	_select(t_tower)
	_unhandled_key(KEY_T)
	_unhandled_key(KEY_U)
	_check(t_tower.state == Building.State.IDLE, "T / U are no-ops on a tower")
	_check(not _panel._handle_manage_hotkey(KEY_U), "U is not handled at all on a tower")
	_free(t_tower)


func _test_group_tower_picks() -> void:
	var a := _owned(TOWER_SCENE, "GroupTowerA")
	var b := _owned(TOWER_SCENE, "GroupTowerB")
	_selection._set_selected(a, [a, b])
	_refresh()
	_unhandled_key(KEY_2)
	_check(a.state == Building.State.UPGRADING and b.state == Building.State.UPGRADING, "key 2 upgrades every selected tower")
	_check(
		a.pending_tower_pick() == BuildingDef.TowerPath.ATTACK_SPEED
				and b.pending_tower_pick() == BuildingDef.TowerPath.ATTACK_SPEED,
		"the group gets the Speed pick"
	)
	_free(a)
	_free(b)


func _test_plain_upgrades() -> void:
	var cases := [
		[WALL_SCENE, "WWall", KEY_W],
		[MINE_SCENE, "CMine", KEY_C],
	]
	for entry in cases:
		var building := _owned(entry[0], entry[1])
		_select(building)
		_unhandled_key(entry[2])
		_check(
			building.state == Building.State.UPGRADING,
			"%s upgrades with %s" % [entry[1], OS.get_keycode_string(entry[2])]
		)
		_check(building.pending_tower_pick() == -1, "%s upgrade carries no tower pick" % entry[1])
		_free(building)
	## U is gone: it upgrades nothing and is not consumed.
	for scene in [WALL_SCENE, MINE_SCENE, HEAL_TOWER_SCENE]:
		var u_building := _owned(scene, "U%s" % scene.resource_path.get_file().get_basename())
		_select(u_building)
		_check(not _panel._handle_manage_hotkey(KEY_U), "U is not a manage hotkey (%s)" % u_building.name)
		_unhandled_key(KEY_U)
		_check(u_building.state == Building.State.IDLE, "U does not upgrade %s" % u_building.name)
		_free(u_building)
	var wrong := _owned(WALL_SCENE, "CWall")
	_select(wrong)
	_unhandled_key(KEY_C)
	_check(wrong.state == Building.State.IDLE, "C does not upgrade a wall")
	_free(wrong)
	var wrong_mine := _owned(MINE_SCENE, "WMine")
	_select(wrong_mine)
	_unhandled_key(KEY_W)
	_check(wrong_mine.state == Building.State.IDLE, "W does not upgrade a mine")
	_free(wrong_mine)


func _test_upgrade_caption_follows_kind() -> void:
	var wall := _owned(WALL_SCENE, "CaptionWall")
	_select(wall)
	_check(_panel._upgrade_button.visible, "a wall shows the Upgrade button")
	_check(_panel._upgrade_button.caption() == "[W] Upgrade", "wall caption is [W] Upgrade (got '%s')" % _panel._upgrade_button.caption())
	_check(not _panel._heal_pick_grid.visible, "a wall hides the heal picks")
	_free(wall)
	var mine := _owned(MINE_SCENE, "CaptionMine")
	_select(mine)
	_check(_panel._upgrade_button.caption() == "[C] Upgrade", "mine caption is [C] Upgrade (got '%s')" % _panel._upgrade_button.caption())
	_free(mine)
	var tower := _owned(TOWER_SCENE, "CaptionTower")
	_select(tower)
	_check(not _panel._upgrade_button.visible, "a tower has no Upgrade button")
	_check(_panel._pick_grid.visible and not _panel._heal_pick_grid.visible, "a tower shows only its 4 picks")
	_free(tower)


func _test_heal_tower_picks_and_focus() -> void:
	_test_heal_tower_picks()
	_test_heal_focus_right_click()


func _test_heal_tower_picks() -> void:
	var heal := _owned(HEAL_TOWER_SCENE, "PickHeal")
	_select(heal)
	_check(not _panel._upgrade_button.visible, "a heal tower has no plain Upgrade button")
	_check(_panel._heal_pick_grid.visible, "a heal tower shows the heal pick buttons")
	_check(not _panel._pick_grid.visible, "a heal tower hides the tower picks")
	_check(_panel._pick_heal_amount_button.icon_texture != null, "the Amount pick has an icon")
	_check(not _panel._pick_heal_amount_button.disabled, "the Amount pick is enabled when affordable")
	_unhandled_key(KEY_H)
	_unhandled_key(KEY_U)
	_unhandled_key(KEY_3)
	_check(heal.state == Building.State.IDLE, "H / U / 3 do not upgrade a heal tower")
	_unhandled_key(KEY_2)
	_check(heal.state == Building.State.UPGRADING, "key 2 upgrades a selected heal tower directly")
	_check(heal.pending_heal_pick() == BuildingDef.HealPath.FREQUENCY, "key 2 queues the Frequency pick")
	_check(heal.pending_tower_pick() == -1, "a heal pick is not a tower pick")
	_free(heal)
	var amount := _owned(HEAL_TOWER_SCENE, "PickHealAmount")
	_select(amount)
	_unhandled_key(KEY_1)
	_check(amount.pending_heal_pick() == BuildingDef.HealPath.AMOUNT, "key 1 queues the Amount pick")
	_free(amount)
	var button := _owned(HEAL_TOWER_SCENE, "PickHealButton")
	_select(button)
	_panel._pick_heal_frequency_button.pressed.emit()
	_check(button.pending_heal_pick() == BuildingDef.HealPath.FREQUENCY, "the Frequency button queues the Frequency pick")
	_free(button)


func _test_group_heal_tower_picks() -> void:
	var a := _owned(HEAL_TOWER_SCENE, "GroupHealA")
	var b := _owned(HEAL_TOWER_SCENE, "GroupHealB")
	_selection._set_selected(a, [a, b])
	_refresh()
	_unhandled_key(KEY_1)
	_check(
		a.pending_heal_pick() == BuildingDef.HealPath.AMOUNT
				and b.pending_heal_pick() == BuildingDef.HealPath.AMOUNT,
		"key 1 gives every selected heal tower the Amount pick"
	)
	_free(a)
	_free(b)


## RMB with the Heal Tower selected: an own Wall under the cursor becomes its heal focus;
## RMB on empty ground resets it. (No camera here: the cursor maps to the world origin.)
func _test_heal_focus_right_click() -> void:
	var heal := _owned(HEAL_TOWER_SCENE, "FocusHeal")
	heal.position = Vector2(120, 0)
	var wall := _owned(WALL_SCENE, "FocusWall")
	wall.position = Vector2.ZERO
	_select(heal)
	var rmb := InputEventMouseButton.new()
	rmb.button_index = MOUSE_BUTTON_RIGHT
	rmb.pressed = true
	_panel._unhandled_input(rmb)
	_refresh()
	_check(heal.heal_focus() == wall, "RMB on an own Wall in range sets the Heal Tower's focus")
	_check(heal.is_heal_range_visible(), "the selected Heal Tower shows its radius")
	wall.position = Vector2(2000, 0) ## nothing under the cursor any more
	_panel._unhandled_input(rmb)
	_refresh()
	_check(heal.heal_focus_name.is_empty(), "RMB on the ground resets the focus")
	_selection.clear_selection()
	_refresh()
	_free(heal)
	_free(wall)


func _test_layout_fits_panel() -> void:
	## Manage mode, worst case: a tower below max level (2×2 pick grid) with the inline
	## confirmation open (taller than the Destroy button it replaces).
	var tower := _owned(TOWER_SCENE, "LayoutTower")
	tower.apply_damage(50.0)
	_select(tower)
	_check(not _panel._build_section.visible, "manage mode hides the build grid")
	await _settle()
	_check_inside([
		"PickDamageButton", "PickSpeedButton", "PickCritButton", "PickRangeButton", "DestroyButton",
	])
	_unhandled_key(KEY_D)
	await _settle()
	_check_inside(["YesButton", "NoButton", "ConfirmLabel"])
	_input_key(KEY_N)
	_free(tower)
	var heal := _owned(HEAL_TOWER_SCENE, "LayoutHeal")
	_select(heal)
	await _settle()
	_check_inside(["PickHealAmountButton", "PickHealFrequencyButton", "DestroyButton"])
	_free(heal)
	## Build mode: the 2×2 build grid (no unit in this harness, so show it by hand).
	_panel._selected_section.visible = false
	_panel._build_section.visible = true
	await _settle()
	_check_inside(["WallButton", "TowerButton", "MineButton", "HealTowerButton"])
	var wall_rect := (_panel.get_node("%WallButton") as Control).get_global_rect()
	var tower_rect := (_panel.get_node("%TowerButton") as Control).get_global_rect()
	var heal_rect := (_panel.get_node("%HealTowerButton") as Control).get_global_rect()
	_check(is_equal_approx(wall_rect.position.y, tower_rect.position.y), "Wall and Tower share the first row")
	_check(heal_rect.position.y > wall_rect.position.y, "the heal tower slot is on the second grid row")


func _settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


func _check_inside(node_names: Array) -> void:
	var panel_rect := _panel.get_global_rect().grow(0.5)
	for node_name in node_names:
		var control := _panel.get_node("%" + str(node_name)) as Control
		var rect := control.get_global_rect()
		_check(
			panel_rect.encloses(rect),
			"%s stays inside the panel (%s in %s)" % [node_name, rect, panel_rect]
		)


func _owned(scene: PackedScene, node_name: String) -> Building:
	var building := scene.instantiate() as Building
	building.name = node_name
	building.owner_peer_id = 1
	_construction.buildings_root.add_child(building)
	building.state = Building.State.IDLE
	building.progress_ratio = 0.0
	return building


func _select(building: Building) -> void:
	_selection.select_entity(building)
	_refresh()


func _refresh() -> void:
	_panel._process(0.0)


func _free(building: Building) -> void:
	if _selection.selected_group.has(building):
		_selection.clear_selection()
	if is_instance_valid(building) and building.get_parent() != null:
		building.get_parent().remove_child(building)
		building.queue_free()
	_refresh()


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	return event


func _unhandled_key(code: Key) -> void:
	_panel._unhandled_input(_key(code))
	_refresh()


func _input_key(code: Key) -> void:
	_panel._input(_key(code))
	_refresh()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)

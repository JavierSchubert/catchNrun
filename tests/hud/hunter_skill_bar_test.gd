extends Node
## WP-32 U-3: Hunter skill bar Q / W / E / R. Slot maths (cooldown sweep, timer text) are checked
## directly; the bar is bound to a real Hunter unit (offline peer = host) and a slot click casts.
##   godot --headless --path . res://tests/hud/hunter_skill_bar_test.tscn

const BAR_SCENE := preload("res://ui/hud/hunter_skill_bar.tscn")
const SlotScript := preload("res://ui/hud/widgets/skill_slot_button.gd")
const HUNTER_SCENE := preload("res://src/units/hunter/hunter.tscn")
const SELECTION_SCENE := preload("res://ui/hud/selection_panel/selection_panel.tscn")
const LOADOUT_SCENE := preload("res://ui/hud/hunter_loadout_panel.tscn")
const HUNTER_PEER := 1

var _failures: PackedStringArray = PackedStringArray()


func _ready() -> void:
	GameManager.prepare_game_test()
	var entry: Dictionary = GameManager.players[HUNTER_PEER]
	entry["role"] = RoleConfig.Role.HUNTER
	GameManager.players[HUNTER_PEER] = entry
	GameManager._set_phase(GameManager.Phase.HUNTER_ACTIVE)

	_test_slot_maths()
	_test_sweep_polygon()
	await _test_bar_follows_the_hunter()
	await _test_loadout_panel()
	if _failures.is_empty():
		print("PASS: hunter skill bar")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _test_slot_maths() -> void:
	_near(SlotScript.cooldown_fraction(0.0, 10.0), 0.0, "no cooldown left = no sweep")
	_near(SlotScript.cooldown_fraction(5.0, 10.0), 0.5, "half the cooldown left = half the sweep")
	_near(SlotScript.cooldown_fraction(12.0, 10.0), 1.0, "the sweep never exceeds the full slot")
	_near(SlotScript.cooldown_fraction(3.0, 0.0), 0.0, "no total cooldown = no sweep")
	_eq(SlotScript.timer_text(8.2), "9", "whole seconds round up")
	_eq(SlotScript.timer_text(0.42), "0.4", "tenths in the last second")
	_eq(SlotScript.timer_text(0.0), "", "no text when ready")


func _test_sweep_polygon() -> void:
	var rect := Rect2(0.0, 0.0, 100.0, 100.0)
	_eq(SlotScript.sweep_polygon(rect, 0.0).size(), 0, "no polygon without a cooldown")
	var quarter := SlotScript.sweep_polygon(rect, 0.25)
	_check(quarter.size() >= 3, "a quarter cooldown draws a polygon")
	if quarter.size() < 3:
		return
	_check(quarter[0].is_equal_approx(rect.get_center()), "the sweep starts in the slot centre")
	_check(quarter[1].is_equal_approx(Vector2(0.0, 50.0)), "a quarter left starts at 9 o'clock")
	_check(quarter[quarter.size() - 1].is_equal_approx(Vector2(50.0, 0.0)), "the sweep ends at 12 o'clock")
	var inside := rect.grow(0.01)
	for point in SlotScript.sweep_polygon(rect, 1.0):
		if not inside.has_point(point):
			_failures.append("sweep point %s leaves the slot" % point)
			break


func _test_bar_follows_the_hunter() -> void:
	var world := Node2D.new()
	add_child(world)
	var hunter := HUNTER_SCENE.instantiate() as Unit
	hunter.name = str(HUNTER_PEER) ## Unit reads its peer id from the node name.
	world.add_child(hunter)
	hunter.set_physics_process(false)
	var bar := BAR_SCENE.instantiate() as HunterSkillBar
	add_child(bar)
	## No selection manager here, so _process would unbind; the test binds by hand.
	bar.set_process(false)
	await get_tree().physics_frame

	var seek := HunterSkills.Index.SEEK
	var sprint := HunterSkills.Index.SPRINT
	var breaker := HunterSkills.Index.BREAKER
	var frenzy := HunterSkills.Index.FRENZY
	bar.bind_hunter(hunter)
	_eq(bar.slot(frenzy).key_label, "R", "slot 4 is the R key")
	_eq(bar.slot(frenzy).max_rank, HunterSkills.def(frenzy).max_rank, "pips show the max rank")
	_check(bar.slot(seek).disabled, "an unlearned skill cannot be clicked")
	_check(bar.slot(seek).tooltip_text.contains("Not learned"), "the tooltip says it is not learned")

	hunter.grant_xp(XpProgress.xp_to_next(1) + XpProgress.xp_to_next(2) + 0.01)
	hunter._server_rank_up_skill(sprint)
	hunter._server_rank_up_skill(breaker)
	bar.bind_hunter(hunter)
	_eq(bar.slot(sprint).rank, 1, "the slot shows the learned rank")
	_check(not bar.slot(sprint).disabled, "a learned, ready skill can be clicked")
	_check(bar.slot(sprint).tooltip_text.contains("Rank 1"), "the tooltip shows the rank")

	hunter._server_cast_skill(sprint)
	bar.bind_hunter(hunter)
	var slot := bar.slot(sprint)
	_check(slot.disabled, "a skill on cooldown cannot be clicked")
	_check(slot.active_left > 0.0, "the slot shows the running effect")
	_near(SlotScript.cooldown_fraction(slot.cooldown_left, slot.cooldown_total), 1.0,
		"the sweep covers the slot right after the cast")
	_eq(slot.center_text(), SlotScript.timer_text(HunterSkills.def(sprint).duration_at(1)),
		"the effect time is shown while it runs")
	hunter._server_tick_skills(HunterSkills.def(sprint).duration_at(1) + 0.01)
	bar.bind_hunter(hunter)
	_eq(slot.center_text(), SlotScript.timer_text(hunter.skill_cooldown_left(sprint)),
		"after the effect the cooldown is shown")

	## A click casts like the key (host path, offline peer = host).
	bar.slot(breaker).pressed.emit()
	_check(hunter.skill_cooldowns[breaker] > 0.0, "clicking the E slot casts Breaker")
	_check(hunter.skill_active[breaker] > 0.0, "the Breaker strike is armed")

	await _test_selection_panel_regen_column(hunter)

	bar.free()
	hunter.free()
	world.free()


## Regeneration sits alone in a third stat column for units; buildings fold it back to 2.
## The whole strip (portrait, 3 stat columns, skill bar) must fit the 640 px panel.
func _test_selection_panel_regen_column(hunter: Unit) -> void:
	var panel := SELECTION_SCENE.instantiate() as SelectionPanel
	add_child(panel)
	panel.size = SelectionPanel.PANEL_SIZE
	await get_tree().process_frame
	panel.bind_selection(hunter, true)
	var grid := panel.get_node("%StatsGrid") as GridContainer
	var regen := grid.get_node("StatRegen") as Control
	_eq(grid.columns, 3, "units show three stat columns")
	_check(regen.visible, "regeneration has its own column")
	_eq(regen.get_index(), 2, "regeneration is the top cell of the third column")
	var value := (regen.get_node("Value") as RichTextLabel).get_parsed_text()
	_check(not value.is_empty(), "the regeneration value is filled")
	var content := panel.get_node("%Content") as Control
	_check(content.get_combined_minimum_size().x <= SelectionPanel.PANEL_SIZE.x - 26.0,
		"portrait + 3 stat columns + skill bar fit the panel (min width %s)" % content.get_combined_minimum_size().x)
	panel._set_extra_column(false)
	_eq(grid.columns, 2, "buildings fold back to two columns")
	_check(not regen.visible, "the regeneration column folds away for buildings")
	panel.free()


## The skill picker opens for the Hunter during the Runner preparation, keeps three basics and
## one ultimate, and sends every complete pick to the host.
func _test_loadout_panel() -> void:
	var I := HunterSkills.Index
	GameManager._set_phase(GameManager.Phase.RUNNER_PREPARATION)
	var panel := LOADOUT_SCENE.instantiate() as HunterLoadoutPanel
	add_child(panel)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(panel.visible, "the picker opens for the Hunter during the preparation")
	_eq(panel.current_loadout(), HunterSkills.default_loadout(), "it starts from the current loadout")
	_eq(panel.card(I.SEEK).get_node("%BonusLabel").text, "Q", "a picked card shows its key")
	_check(panel.card(I.PLUNDER).disabled, "a fourth basic skill cannot be picked")
	panel.pick(I.SEEK)
	_check(panel.current_loadout().is_empty(), "two basics are not complete")
	_check(not panel.card(I.PLUNDER).disabled, "after a deselect another basic can be picked")
	_eq(GameManager.hunter_loadout(HUNTER_PEER), HunterSkills.default_loadout(), "an incomplete pick is not sent")
	panel.pick(I.PLUNDER)
	panel.pick(I.PHASE)
	var expected := PackedInt32Array([I.SPRINT, I.BREAKER, I.PLUNDER, I.PHASE])
	_eq(GameManager.hunter_loadout(HUNTER_PEER), expected, "a complete pick reaches the roster")
	_eq(panel.card(I.PLUNDER).get_node("%BonusLabel").text, "E", "Plunder moves to E (pool order)")
	_eq(panel.card(I.PHASE).get_node("%BonusLabel").text, "R", "the ultimate is R")
	GameManager._set_phase(GameManager.Phase.HUNTER_ACTIVE)
	await get_tree().process_frame
	_check(not panel.visible, "the picker closes when the Hunter phase starts")
	panel.free()
	var entry: Dictionary = GameManager.players[HUNTER_PEER]
	entry["skills"] = HunterSkills.default_loadout()
	GameManager.players[HUNTER_PEER] = entry


func _eq(actual: Variant, expected: Variant, message: String) -> void:
	if actual != expected:
		_failures.append("%s (got %s, expected %s)" % [message, actual, expected])


func _near(actual: float, expected: float, message: String) -> void:
	if not is_equal_approx(actual, expected):
		_failures.append("%s (got %s, expected %s)" % [message, actual, expected])


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)

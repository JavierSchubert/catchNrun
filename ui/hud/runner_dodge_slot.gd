class_name RunnerDodgeSlot
extends Control
## Runner Dodge Roll slot (WP-27 research "dodge_roll") in the SelectionPanel SkillSlot — the
## spot where the Hunter has his skill bar. One SkillSlotButton in the same look: key badge
## "SP" (Space), research level as pips, cooldown sweep from the owner's cooldown view
## (Unit.dodge_cooldown_view, started by the host). Visible only while the local Runner is
## selected and has the research. A click rolls along the current movement.
## Left of it: the cliff jump with its cooldown. Every Runner has it, it needs no key and no click.

## Preloaded so the slot does not depend on the global class cache (same as HunterSkillBar).
const SkillSlotButtonScript := preload("res://ui/hud/widgets/skill_slot_button.gd")
const SLOT_SIZE := Vector2(70.0, 70.0)
const KEY_LABEL := "SP"
## Same palette as the Hunter slots; green like Sprint (movement).
const ACCENT := Color(0.31764707, 0.78431374, 0.47058824, 1)
const JUMP_ACCENT := Color(0.38, 0.75, 0.95, 1)

const GAP := 8.0

var _button: SkillSlotButtonScript
var _jump: SkillSlotButtonScript
var _runner: Unit


func _ready() -> void:
	name = "RunnerDodgeSlot"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_button = _new_button("DodgeButton")
	_button.pressed.connect(_on_pressed)
	_jump = _new_button("JumpButton")
	visible = false


func _new_button(button_name: String) -> SkillSlotButtonScript:
	var button := SkillSlotButtonScript.new()
	button.name = button_name
	button.custom_minimum_size = SLOT_SIZE
	button.size = SLOT_SIZE
	button.set_anchors_preset(Control.PRESET_CENTER)
	add_child(button)
	_place(button, 0.0)
	return button


static func _place(button: Control, shift: float) -> void:
	button.offset_left = shift - SLOT_SIZE.x * 0.5
	button.offset_right = shift + SLOT_SIZE.x * 0.5
	button.offset_top = -SLOT_SIZE.y * 0.5
	button.offset_bottom = SLOT_SIZE.y * 0.5


func _process(_delta: float) -> void:
	var runner := _local_runner_if_selected()
	bind_runner(runner)


## Shows `runner`'s cliff jump and, once researched, the Dodge Roll (null hides both). Tests call it directly.
func bind_runner(runner: Unit) -> void:
	_runner = runner
	var lvl := DodgeRoll.level_of(runner.peer_id) if runner != null else 0
	var jumps := runner != null and runner.config.cliff_jump_speed > 0.0
	visible = lvl > 0 or jumps
	_button.visible = lvl > 0
	_jump.visible = jumps
	var shift := (SLOT_SIZE.x + GAP) * 0.5 if lvl > 0 and jumps else 0.0
	_place(_button, shift)
	_place(_jump, -shift)
	if jumps:
		_show_jump(runner)
	if lvl <= 0:
		return
	var off_cooldown := runner.dodge_cooldown_view <= 0.0
	_button.show_state(
		StatIcons.icon_large(StatBlock.Stat.MOVEMENT_SPEED),
		KEY_LABEL,
		ACCENT,
		lvl,
		DodgeRoll.def().max_level,
		runner.dodge_cooldown_view,
		maxf(runner.dodge_cooldown_total, 0.0),
		0.0,
		off_cooldown and runner.is_alive()
	)
	var tooltip := tooltip_for(lvl)
	if _button.tooltip_text != tooltip:
		_button.tooltip_text = tooltip


func _show_jump(runner: Unit) -> void:
	var cooldown := runner.config.cliff_jump_cooldown
	_jump.show_state(StatIcons.icon_large(StatBlock.Stat.MOVEMENT_SPEED), "", JUMP_ACCENT, 1, 1,
		runner.jump_cooldown_view, cooldown, 0.0, runner.jump_cooldown_view <= 0.0 and runner.is_alive())
	var tooltip := "Cliff Jump\nRight-click beyond a cliff: the Runner jumps up or down on his way.\n%s s cooldown · until then he takes the ramp or waits, whichever is faster" % StatIcons.short_number(cooldown)
	if _jump.tooltip_text != tooltip:
		_jump.tooltip_text = tooltip


func button() -> SkillSlotButtonScript:
	return _button


func jump_button() -> SkillSlotButtonScript:
	return _jump


static func tooltip_for(lvl: int) -> String:
	return "[Space] Dodge Roll — Level %d / %d\nA short dash along your movement (standing: toward the cursor).\n%d px · %s s cooldown · no invulnerability" % [
		lvl, DodgeRoll.def().max_level, int(DodgeRoll.distance()), StatIcons.short_number(DodgeRoll.cooldown_for(lvl))
	]


func _on_pressed() -> void:
	if _runner == null or not is_instance_valid(_runner):
		return
	_runner.request_dodge(Vector2.ZERO)


func _local_runner_if_selected() -> Unit:
	if not is_inside_tree():
		return null
	var unit := SelectionQueries.selected_controllable(get_tree())
	if unit == null or unit.role() != RoleConfig.Role.RUNNER:
		return null
	return unit

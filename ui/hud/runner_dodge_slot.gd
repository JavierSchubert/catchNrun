class_name RunnerDodgeSlot
extends Control
## Runner Dodge Roll slot (WP-27 research "dodge_roll") in the SelectionPanel SkillSlot — the
## spot where the Hunter has his skill bar. One SkillSlotButton in the same look: key badge
## "SP" (Space), research level as pips, cooldown sweep from the owner's cooldown view
## (Unit.dodge_cooldown_view, started by the host). Visible only while the local Runner is
## selected and has the research. A click rolls along the current movement.

## Preloaded so the slot does not depend on the global class cache (same as HunterSkillBar).
const SkillSlotButtonScript := preload("res://ui/hud/widgets/skill_slot_button.gd")
const SLOT_SIZE := Vector2(70.0, 70.0)
const KEY_LABEL := "SP"
## Same palette as the Hunter slots; green like Sprint (movement).
const ACCENT := Color(0.31764707, 0.78431374, 0.47058824, 1)

var _button: SkillSlotButtonScript
var _runner: Unit


func _ready() -> void:
	name = "RunnerDodgeSlot"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_button = SkillSlotButtonScript.new()
	_button.name = "DodgeButton"
	_button.custom_minimum_size = SLOT_SIZE
	_button.size = SLOT_SIZE
	_button.set_anchors_preset(Control.PRESET_CENTER)
	_button.offset_left = -SLOT_SIZE.x * 0.5
	_button.offset_top = -SLOT_SIZE.y * 0.5
	_button.offset_right = SLOT_SIZE.x * 0.5
	_button.offset_bottom = SLOT_SIZE.y * 0.5
	_button.pressed.connect(_on_pressed)
	add_child(_button)
	visible = false


func _process(_delta: float) -> void:
	var runner := _local_runner_if_selected()
	bind_runner(runner)


## Shows `runner`'s Dodge Roll (null or no research hides the slot). Tests call it directly.
func bind_runner(runner: Unit) -> void:
	_runner = runner
	var lvl := DodgeRoll.level_of(runner.peer_id) if runner != null else 0
	visible = runner != null and lvl > 0
	if not visible:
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


func button() -> SkillSlotButtonScript:
	return _button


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

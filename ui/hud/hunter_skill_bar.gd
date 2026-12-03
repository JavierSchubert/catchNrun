class_name HunterSkillBar
extends Control
## Hunter skill bar Q / W / E / R (WP-32, docs/progression_rework.README.md U-3), nested in the
## SelectionPanel SkillSlot by the HUD: one SkillSlotButton per skill in a 2x2 grid with rank
## pips, cooldown sweep and effect timer. A click casts like the key. Visible only while the
## local controllable Hunter is selected. Spending skill points stays in the level-up popup.

## Preloaded so the bar does not depend on the global class cache (same as HunterUpgradePanel).
const SkillSlotButtonScript := preload("res://ui/hud/widgets/skill_slot_button.gd")

const SLOT_SIZE := Vector2(70.0, 70.0)
const SLOT_GAP := 6
const COLUMNS := 2

var _grid: GridContainer
var _slots: Array[SkillSlotButtonScript] = []
var _hunter: Unit


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_slots()
	visible = false
	set_process(true)


func _process(_delta: float) -> void:
	var hunter := _local_hunter_if_selected() if _local_is_hunter() else null
	visible = hunter != null
	bind_hunter(hunter)


## Fills every slot from `hunter` (null clears the binding). Called each frame; tests call it
## directly.
func bind_hunter(hunter: Unit) -> void:
	_hunter = hunter
	if hunter == null:
		return
	for index in _slots.size():
		_bind_slot(_slots[index], hunter, index)


func slot(index: int) -> SkillSlotButtonScript:
	return _slots[index] if index >= 0 and index < _slots.size() else null


## Tooltip for pool skill `skill_id` in `slot` at `rank`: key, name, rank, description,
## current or next rank.
static func tooltip_for(slot: int, skill_id: int, rank: int) -> String:
	var skill := HunterSkills.def(skill_id)
	if skill == null or slot < 0 or slot >= HunterSkills.SLOT_COUNT:
		return ""
	var header := "[%s] %s — Rank %d / %d" % [
		HunterSkills.CAST_LABELS[slot], skill.display_name, rank, skill.max_rank
	]
	var summary := HunterSkills.rank_summary(skill_id, rank)
	if rank <= 0:
		summary = "Not learned — spend a skill point (key %d in the level-up popup)\nNext: %s" % [
			slot + 1, HunterSkills.rank_summary(skill_id, 1)
		]
	return "%s\n%s\n%s" % [header, skill.description, summary]


func _build_slots() -> void:
	if _grid != null:
		return
	_grid = GridContainer.new()
	_grid.name = "Grid"
	_grid.columns = COLUMNS
	_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grid.add_theme_constant_override("h_separation", SLOT_GAP)
	_grid.add_theme_constant_override("v_separation", SLOT_GAP)
	@warning_ignore("integer_division")
	var rows := (HunterSkills.SLOT_COUNT + COLUMNS - 1) / COLUMNS
	var grid_size := Vector2(
		SLOT_SIZE.x * COLUMNS + SLOT_GAP * (COLUMNS - 1),
		SLOT_SIZE.y * rows + SLOT_GAP * (rows - 1)
	)
	_grid.set_anchors_preset(Control.PRESET_CENTER)
	_grid.offset_left = -grid_size.x * 0.5
	_grid.offset_top = -grid_size.y * 0.5
	_grid.offset_right = grid_size.x * 0.5
	_grid.offset_bottom = grid_size.y * 0.5
	add_child(_grid)
	for index in HunterSkills.SLOT_COUNT:
		var button := SkillSlotButtonScript.new()
		button.name = "Slot%s" % HunterSkills.CAST_LABELS[index]
		button.custom_minimum_size = SLOT_SIZE
		button.pressed.connect(_on_slot_pressed.bind(index))
		_grid.add_child(button)
		_slots.append(button)


## `index` is the slot; the skill in it comes from the Hunter's loadout.
func _bind_slot(button: SkillSlotButtonScript, hunter: Unit, index: int) -> void:
	var skill := hunter.skill_def(index)
	if skill == null:
		return
	var rank := hunter.skill_rank(index)
	button.show_state(
		SkillIcons.icon_for(skill.id),
		HunterSkills.CAST_LABELS[index],
		HunterSkills.COLORS[index],
		rank,
		skill.max_rank,
		hunter.skill_cooldown_left(index),
		skill.cooldown_at(rank),
		hunter.skill_active_left(index),
		hunter.can_cast_skill(index)
	)
	var tooltip := tooltip_for(index, hunter.skill_id(index), rank)
	if button.tooltip_text != tooltip:
		button.tooltip_text = tooltip


func _on_slot_pressed(index: int) -> void:
	if _hunter == null or not is_instance_valid(_hunter) or not _hunter.can_cast_skill(index):
		return
	_hunter.request_skill(index)


func _local_is_hunter() -> bool:
	var local_id := GameManager.local_peer_id()
	return int(GameManager.players.get(local_id, {}).get("role", GameManager.ANY_ROLE)) \
			== RoleConfig.Role.HUNTER


func _local_hunter_if_selected() -> Unit:
	var unit := SelectionQueries.selected_controllable(get_tree())
	if unit == null or unit.role() != RoleConfig.Role.HUNTER:
		return null
	return unit

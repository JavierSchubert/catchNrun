class_name HunterUpgradePanel
extends Control
## Hunter level-up popup (WP-32): while the local Hunter has unspent skill points it shows one
## compact StatUpgradeCard per skill Q / W / E / R — same panel, position and card look as the
## former level-up rewards (CP-36). A card that cannot take a point right now is dimmed and
## says why. Keys 1–4 (Unit._handle_skill_hotkey) or a click spend the point.
## Card colours: HunterSkills.COLORS (the former rarity palette); no category text on the card.

## Preloaded so the panel does not depend on the global class cache for StatUpgradeCard.
const StatUpgradeCardScript := preload("res://ui/hud/widgets/stat_upgrade_card.gd")

@onready var _title: Label = %Title
@onready var _hint: Label = %Hint
@onready var _choice_buttons: Array[Button] = [
	%ChoiceOne,
	%ChoiceTwo,
	%ChoiceThree,
	%ChoiceFour,
]

var _display_signature := ""


func _ready() -> void:
	for index in _choice_buttons.size():
		_choice_buttons[index].pressed.connect(_on_choice_pressed.bind(index))
	set_process(true)


func _process(_delta: float) -> void:
	var hunter := _local_hunter()
	var points := hunter.unspent_skill_points() if hunter != null else 0
	visible = hunter != null and points > 0
	if not visible:
		_display_signature = ""
		return
	var signature := "%d:%d:%s:%s:%s" % [hunter.level, points, hunter.skill_ranks, hunter.skill_loadout, SettingsManager.hints]
	if signature == _display_signature:
		return
	_display_signature = signature
	_title.text = "Skill point — Level %d" % hunter.level
	_hint.text = "%d to spend · keys 1–4" % points if points > 1 else "Keys 1–4 or click"
	var recommended := Guidance.skill_slot(hunter) if SettingsManager.hints else -1
	for index in _choice_buttons.size():
		Guidance.mark(_choice_buttons[index], index == recommended)
		_bind_card(_choice_buttons[index] as StatUpgradeCardScript, hunter, index)


## `index` is the slot (0..3 = Q / W / E / R); the skill in it comes from the Hunter's loadout.
func _bind_card(card: StatUpgradeCardScript, hunter: Unit, index: int) -> void:
	var skill_id := hunter.skill_id(index)
	var skill := HunterSkills.def(skill_id)
	if card == null or skill == null:
		return
	var rank := hunter.skill_rank(index)
	var status := HunterSkills.rank_up_status(hunter.skill_ranks, hunter.level, index, hunter.skill_loadout)
	card.disabled = status != HunterSkills.Status.OK
	card.set_accent(HunterSkills.COLORS[index])
	var detail := "[%d] Rank %d→%d" % [index + 1, rank, rank + 1]
	if status != HunterSkills.Status.OK:
		detail = HunterSkills.status_text(skill_id, rank, status)
	card.set_entry(
		SkillIcons.icon_for(skill.id),
		"%s %s" % [HunterSkills.CAST_LABELS[index], skill.display_name],
		HunterSkills.next_rank_headline(skill_id, rank) if rank < skill.max_rank else "Max",
		detail,
	)
	card.set_custom_tooltip("%s\n%s" % [
		skill.description,
		HunterSkills.rank_summary(skill_id, mini(rank + 1, skill.max_rank)),
	])


func _local_hunter() -> Unit:
	var local_id := GameManager.local_peer_id()
	if int(GameManager.players.get(local_id, {}).get("role", GameManager.ANY_ROLE)) \
			!= RoleConfig.Role.HUNTER:
		return null
	return SelectionQueries.unit_for_peer(get_tree(), local_id, false)


func _on_choice_pressed(index: int) -> void:
	var hunter := _local_hunter()
	if hunter == null:
		return
	hunter.request_skill_rank_up(index)

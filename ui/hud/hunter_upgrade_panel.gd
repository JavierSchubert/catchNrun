class_name HunterUpgradePanel
extends Control
## Presents the local Hunter's server-rolled level-up choices as three StatUpgradeCards.
## Rarity is shown only by the card colour (balance/progression/hunter_level_up.tres), never as text.

## Preloaded so the panel does not depend on the global class cache for StatUpgradeCard.
const StatUpgradeCardScript := preload("res://ui/hud/widgets/stat_upgrade_card.gd")

@onready var _title: Label = %Title
@onready var _hint: Label = %Hint
@onready var _choice_buttons: Array[Button] = [
	%ChoiceOne,
	%ChoiceTwo,
	%ChoiceThree,
]

var _display_signature := ""


func _ready() -> void:
	for index in _choice_buttons.size():
		_choice_buttons[index].pressed.connect(_on_choice_pressed.bind(index))
	set_process(true)


func _process(_delta: float) -> void:
	var local_id := GameManager.local_peer_id()
	if int(GameManager.players.get(local_id, {}).get("role", GameManager.ANY_ROLE)) \
			!= RoleConfig.Role.HUNTER:
		visible = false
		_display_signature = ""
		return
	var hunter := _local_hunter()
	visible = hunter != null and hunter.pending_upgrade_choice_level > 0
	if not visible:
		_display_signature = ""
		return
	var signature := "%d:%s:%s:%s" % [
		hunter.pending_upgrade_choice_level,
		hunter.pending_upgrade_choice_stats,
		hunter.pending_upgrade_choice_rarities,
		hunter.pending_upgrade_choice_values,
	]
	if signature == _display_signature:
		return
	_display_signature = signature
	_title.text = "Hunter Upgrade — Level %d" % hunter.pending_upgrade_choice_level
	_hint.text = "Luck %.0f%% — improves rarity odds" % (
		hunter.stats.final_value(StatBlock.Stat.LUCK) * 100.0
	)
	var count := hunter.pending_upgrade_choice_stats.size()
	var complete := count == HunterUpgradeProgression.choice_count() \
			and hunter.pending_upgrade_choice_rarities.size() == count \
			and hunter.pending_upgrade_choice_values.size() == count
	for index in _choice_buttons.size():
		var card := _choice_buttons[index] as StatUpgradeCardScript
		card.disabled = not complete
		if not complete:
			card.set_accent(StatUpgradeCardScript.DEFAULT_ACCENT)
			card.set_placeholder("Rolling...")
			continue
		var stat_id := hunter.pending_upgrade_choice_stats[index]
		var stat: StatBlock.Stat = stat_id as StatBlock.Stat
		var rarity := hunter.pending_upgrade_choice_rarities[index]
		var value := hunter.pending_upgrade_choice_values[index]
		card.set_accent(
			HunterUpgradeProgression.rarity_color(rarity),
			rarity == HunterUpgradeProgression.Rarity.LEGENDARY
		)
		card.set_value_range(HunterUpgradeProgression.value_range(stat, rarity))
		card.set_stat(stat_id, value, HunterUpgradeProgression.is_percent_stat(stat))


func _local_hunter() -> Unit:
	var local_id := GameManager.local_peer_id()
	if int(GameManager.players.get(local_id, {}).get("role", GameManager.ANY_ROLE)) \
			!= RoleConfig.Role.HUNTER:
		return null
	return SelectionQueries.unit_for_peer(get_tree(), local_id, false)


func _on_choice_pressed(index: int) -> void:
	var hunter := _local_hunter()
	if hunter == null or index >= hunter.pending_upgrade_choice_stats.size():
		return
	hunter.request_hunter_upgrade(index)


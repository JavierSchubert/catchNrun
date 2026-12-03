class_name HunterLoadoutPanel
extends Control
## Hunter skill picker (WP-32, docs/progression_rework.README.md §3): three basic skills for
## Q / W / E and one ultimate for R, out of the pool in HunterSkills. Cards use the shared
## StatUpgradeCard look: a picked card glows in its slot colour and shows its key.
##
## Opens by itself for the local Hunter during the Runner preparation (he waits anyway); the
## choice goes to the host (GameManager.request_hunter_loadout) on every complete selection and
## the Hunter spawns with it. Without a choice the default loadout applies. The sandbox opens
## it on demand (open_panel) — there it re-skills the Hunter on the map at once.

## Preloaded so the panel does not depend on the global class cache for StatUpgradeCard.
const StatUpgradeCardScript := preload("res://ui/hud/widgets/stat_upgrade_card.gd")
const CARD_SCENE := preload("res://ui/hud/widgets/stat_upgrade_card.tscn")
const CARD_SIZE := Vector2(124.0, 146.0)
const GROUP := "hunter_loadout_ui"

@onready var _title: Label = %Title
@onready var _hint: Label = %Hint
@onready var _basic_row: HBoxContainer = %BasicRow
@onready var _ultimate_row: HBoxContainer = %UltimateRow
@onready var _done_button: Button = %DoneButton

## Current picks (pool skill ids). Seeded from the roster whenever the panel opens.
var _basics: Array[int] = []
var _ultimate := -1
var _cards: Dictionary = {} ## skill id -> StatUpgradeCard
var _manual_open := false
var _dismissed := false
var _was_preparation := false


func _ready() -> void:
	add_to_group(GROUP)
	_build_cards()
	_done_button.pressed.connect(close_panel)
	visible = false
	set_process(true)


func _process(_delta: float) -> void:
	var preparation := _in_preparation_for_local_hunter()
	if preparation and not _was_preparation:
		_dismissed = false
		_seed_from_roster()
	_was_preparation = preparation
	var should_show := (_manual_open and _local_is_hunter()) or (preparation and not _dismissed)
	if should_show != visible:
		visible = should_show
		if should_show:
			_seed_from_roster()
	if visible:
		_refresh()


## Sandbox: open the picker for the Hunter the local player is playing.
func open_panel() -> void:
	_manual_open = true
	_dismissed = false
	_seed_from_roster()
	visible = _local_is_hunter()
	_refresh()


func close_panel() -> void:
	_manual_open = false
	_dismissed = true
	visible = false


func is_picked(skill_id: int) -> bool:
	return _basics.has(skill_id) or _ultimate == skill_id


## The loadout of the current picks (empty while incomplete).
func current_loadout() -> PackedInt32Array:
	return HunterSkills.loadout_from_choice(_basics, _ultimate)


## Card click: basics toggle (at most three), the ultimate is a single choice. A complete
## selection is sent to the host right away.
func pick(skill_id: int) -> void:
	if HunterSkills.ULTIMATE_POOL.has(skill_id):
		_ultimate = skill_id
	elif HunterSkills.BASIC_POOL.has(skill_id):
		if _basics.has(skill_id):
			_basics.erase(skill_id)
		elif _basics.size() < HunterSkills.BASIC_SLOTS:
			_basics.append(skill_id)
	var loadout := current_loadout()
	if not loadout.is_empty():
		GameManager.request_hunter_loadout(loadout)
	_refresh()


func card(skill_id: int) -> StatUpgradeCardScript:
	return _cards.get(skill_id) as StatUpgradeCardScript


func _build_cards() -> void:
	for skill_id in HunterSkills.BASIC_POOL:
		_add_card(_basic_row, skill_id)
	for skill_id in HunterSkills.ULTIMATE_POOL:
		_add_card(_ultimate_row, skill_id)


func _add_card(row: Container, skill_id: int) -> void:
	var new_card := CARD_SCENE.instantiate() as StatUpgradeCardScript
	new_card.name = "Card_%s" % HunterSkills.def(skill_id).id
	new_card.custom_minimum_size = CARD_SIZE
	new_card.compact = true
	new_card.pressed.connect(pick.bind(skill_id))
	row.add_child(new_card)
	_cards[skill_id] = new_card


func _seed_from_roster() -> void:
	var loadout := GameManager.hunter_loadout(GameManager.local_peer_id())
	_basics.clear()
	for slot in HunterSkills.BASIC_SLOTS:
		_basics.append(loadout[slot])
	_ultimate = loadout[HunterSkills.ULTIMATE_SLOT]


func _refresh() -> void:
	var loadout := current_loadout()
	for skill_id in _cards.keys():
		_bind_card(card(skill_id), int(skill_id), loadout)
	_title.text = "Choose your skills"
	if loadout.is_empty():
		var missing := HunterSkills.BASIC_SLOTS - _basics.size()
		_hint.text = "Pick %d more basic skill%s" % [missing, "" if missing == 1 else "s"]
	elif _manual_open:
		_hint.text = "Changing skills resets your skill points"
	else:
		_hint.text = "Locked when the Hunter enters"


func _bind_card(target: StatUpgradeCardScript, skill_id: int, loadout: PackedInt32Array) -> void:
	var skill := HunterSkills.def(skill_id)
	if target == null or skill == null:
		return
	var slot := loadout.find(skill_id) if not loadout.is_empty() else -1
	var picked := is_picked(skill_id)
	var basic_full := HunterSkills.BASIC_POOL.has(skill_id) and not picked \
		and _basics.size() >= HunterSkills.BASIC_SLOTS
	target.disabled = basic_full
	if slot >= 0:
		target.set_accent(HunterSkills.COLORS[slot], true)
	else:
		target.set_accent(StatUpgradeCardScript.DEFAULT_ACCENT)
	var kind := "Ultimate · Lv %d" % skill.unlock_levels[0] if skill.is_ultimate() else "Basic"
	var headline := "—"
	if slot >= 0:
		headline = HunterSkills.CAST_LABELS[slot]
	elif picked:
		headline = "✓"
	target.set_entry(SkillIcons.icon_for(skill.id), skill.display_name, headline, kind)
	var reason := "\nDeselect a basic skill first." if basic_full else ""
	target.set_custom_tooltip("%s\n%s%s" % [skill.description, HunterSkills.rank_summary(skill_id, 1), reason])


func _local_is_hunter() -> bool:
	var entry: Dictionary = GameManager.players.get(GameManager.local_peer_id(), {})
	return int(entry.get("role", GameManager.ANY_ROLE)) == RoleConfig.Role.HUNTER


func _in_preparation_for_local_hunter() -> bool:
	return not GameManager.sandbox_mode \
		and GameManager.phase == GameManager.Phase.RUNNER_PREPARATION \
		and _local_is_hunter()

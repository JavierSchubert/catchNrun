class_name ResourceBar
extends Control
## Top-center HUD strip: a Crystal icon, the local player's Crystal balance, a one-off gold
## "+N" when the local Hunter gets a structure bounty (H-22), and the income
## per second ("+1.4/s"): a Runner's finished Crystal Mines, a Hunter's farming (Crystals from
## his hits over the last few seconds, Unit.farm_rate). The income line hides at 0, so a
## Hunter sees it while he farms and it fades out a few seconds after the last hit.
## The Hunter's farmed Crystals have no number in the world — this is where they show.
##
## Shown to both roles, only while the local player is in an active match phase and not
## eliminated.
##
## Presentation only: the balance comes from GameManager, the per-mine rate from each
## BuildingDef and the farm rate from the host. No economy rule is duplicated here (root
## README "Implementation Principle").

## Structure bounty pop (WP-32 H-22): shown once next to the balance, then fades.
const BOUNTY_HOLD := 1.4
const BOUNTY_FADE := 0.8

@onready var _crystal_icon: TextureRect = %CrystalIcon
@onready var _amount_label: Label = %AmountLabel
@onready var _bounty_label: Label = %BountyLabel
@onready var _income_label: Label = %IncomeLabel
@onready var _mineral_icon: TextureRect = %MineralIcon
@onready var _mineral_label: Label = %MineralLabel

var _bounty_tween: Tween


func _ready() -> void:
	_crystal_icon.texture = BuildingIcons.crystal_icon()
	_mineral_icon.texture = BuildingIcons.mineral_icon()
	_bounty_label.visible = false
	GameManager.bounty_paid.connect(_on_bounty_paid)
	set_process(true)


## "+2750": the bounty pop text.
static func bounty_text(amount: float) -> String:
	return "+%d" % int(roundf(amount))


## Shows `amount` once next to the balance (gold, then fades). A new bounty restarts it.
func show_bounty(amount: float) -> void:
	if amount <= 0.0 or _bounty_label == null:
		return
	_bounty_label.text = bounty_text(amount)
	_bounty_label.visible = true
	_bounty_label.modulate.a = 1.0
	if _bounty_tween != null and _bounty_tween.is_valid():
		_bounty_tween.kill()
	_bounty_tween = create_tween()
	_bounty_tween.tween_interval(BOUNTY_HOLD)
	_bounty_tween.tween_property(_bounty_label, "modulate:a", 0.0, BOUNTY_FADE)
	_bounty_tween.tween_callback(func() -> void: _bounty_label.visible = false)


## Only the local player's own bounty pops (GameManager routes it to his machine).
func _on_bounty_paid(peer_id: int, amount: float) -> void:
	if peer_id != _local_peer_id():
		return
	show_bounty(amount)


func _process(_delta: float) -> void:
	var show_bar := _local_is_active_player()
	visible = show_bar
	if not show_bar:
		return
	var peer_id := _local_peer_id()
	_amount_label.text = "%d" % int(GameManager.crystals_for(peer_id))
	## Minerals matter only once a Runner can dig for them.
	var minerals := GameManager.minerals_for(peer_id)
	_mineral_icon.visible = minerals > 0.0 or MineralMining.is_unlocked(peer_id)
	_mineral_label.visible = _mineral_icon.visible
	_mineral_label.text = "%d" % int(minerals)
	var mines := _crystal_income_per_second(peer_id)
	var farming := _farm_rate(peer_id)
	var income := mines + farming
	## Below 0.05 the label would read "+0.0/s": hide it instead.
	_income_label.visible = income >= 0.05
	_income_label.text = income_text(income)
	_income_label.tooltip_text = _income_tooltip(mines, farming)


static func income_text(per_second: float) -> String:
	return "+%.1f/s" % per_second


func _income_tooltip(mines: float, farming: float) -> String:
	var lines: PackedStringArray = []
	if mines > 0.0:
		lines.append("Crystal Mines: +%.1f/s" % mines)
	if farming > 0.0:
		lines.append("Your hits (last %d s): +%.1f/s" % [int(Unit.FARM_RATE_WINDOW), farming])
	return "\n".join(lines)


## The local Hunter's farm rate (host-computed, replicated on his unit); 0 for Runners.
func _farm_rate(peer_id: int) -> float:
	var unit := SelectionQueries.unit_for_peer(get_tree(), peer_id, false)
	if unit == null or unit.role() != RoleConfig.Role.HUNTER:
		return 0.0
	return maxf(unit.farm_rate, 0.0)


## Sum of what every finished Crystal Mine owned by `peer_id` yields per second.
## Read-only mirror of what Building._tick_mine() grants; the rates live in BuildingDef.
func _crystal_income_per_second(peer_id: int) -> float:
	var tree := get_tree()
	if tree == null:
		return 0.0
	var total := 0.0
	for node in tree.get_nodes_in_group("buildings"):
		var building := node as Building
		if building == null or building.def == null:
			continue
		if building.def.kind != BuildingDef.Kind.CRYSTAL_MINE:
			continue
		## A mine keeps producing while it upgrades — Building.server_tick() runs
		## _tick_active() in UPGRADING as well as IDLE, so only an unfinished
		## level-1 build contributes nothing.
		if building.owner_peer_id != peer_id or building.state == Building.State.UNDER_CONSTRUCTION:
			continue
		var interval := building.def.mine_interval
		if interval <= 0.0:
			continue
		total += building.def.mine_output_for_level(building.level) / interval
	return total


## Same phase / elimination gate as HudMode.is_active_runner(), minus the
## role check — Crystals are shown to Runners and Hunters alike.
func _local_is_active_player() -> bool:
	var peer_id := _local_peer_id()
	if not GameManager.players.has(peer_id):
		return false
	if GameManager.phase != GameManager.Phase.RUNNER_PREPARATION and GameManager.phase != GameManager.Phase.HUNTER_ACTIVE:
		return false
	return not GameManager.is_eliminated(peer_id)


func _local_peer_id() -> int:
	return GameManager.local_peer_id()

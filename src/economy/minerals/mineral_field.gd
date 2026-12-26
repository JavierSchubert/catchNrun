class_name MineralField
extends Node2D
## The mineral deposits of the match (docs/economy.README.md §2.3). Every peer builds the same
## places from the map's Deposits markers; the host decides which of them hold Minerals and sends
## the amounts whenever they change. A dry deposit is replaced elsewhere after a while.

const GROUP := &"mineral_field"
## A place is skipped while a unit or structure stands this close.
const CLEARANCE := 90.0

var _deposits: Array[MineralDeposit] = []
## Host-only: seconds until each dry deposit is replaced.
var _waiting: Array[float] = []
var _sent := PackedFloat32Array()


func _ready() -> void:
	add_to_group(GROUP)
	var map := ArenaMap.find_in(get_tree())
	if map != null:
		setup(map.deposit_positions())


func setup(places: Array[Vector2]) -> void:
	for place in places:
		var deposit := MineralDeposit.new()
		deposit.name = "Deposit%d" % (_deposits.size() + 1)
		add_child(deposit)
		deposit.global_position = place
		_deposits.append(deposit)
	if multiplayer.is_server():
		GameManager.all_players_loaded.connect(_broadcast)
		for i in wanted():
			_fill_one()


func deposits() -> Array[MineralDeposit]:
	return _deposits


## Deposits that hold Minerals at the same time: more of them on a bigger map.
func wanted() -> int:
	return mini(roundi(GameManager.economy_config.mineral_deposit_count * MapCatalog.area_share()), _deposits.size())


func filled() -> Array[MineralDeposit]:
	return _deposits.filter(func(d: MineralDeposit) -> bool: return d.remaining > 0.0)


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or _deposits.is_empty():
		return
	var missing := wanted() - filled().size()
	while _waiting.size() < missing:
		_waiting.append(GameManager.economy_config.mineral_respawn_seconds)
	for i in range(_waiting.size() - 1, -1, -1):
		_waiting[i] -= delta
		if _waiting[i] <= 0.0 and _fill_one():
			_waiting.remove_at(i)
	if _amounts() != _sent:
		_broadcast()


## A random empty place that nobody stands on; false when there is none right now.
func _fill_one() -> bool:
	var free: Array[MineralDeposit] = _deposits.filter(_is_free)
	if free.is_empty():
		return false
	var deposit: MineralDeposit = free.pick_random()
	deposit.remaining = GameManager.economy_config.mineral_deposit_size
	return true


func _is_free(deposit: MineralDeposit) -> bool:
	if deposit.remaining > 0.0:
		return false
	for node: Node2D in get_tree().get_nodes_in_group("units") + get_tree().get_nodes_in_group("buildings"):
		if node.global_position.distance_to(deposit.global_position) < CLEARANCE:
			return false
	return true


func _amounts() -> PackedFloat32Array:
	var amounts := PackedFloat32Array()
	for deposit in _deposits:
		amounts.append(deposit.remaining)
	return amounts


func _broadcast() -> void:
	_sent = _amounts()
	if GameManager.everyone_loaded() and not multiplayer.get_peers().is_empty():
		_receive_amounts.rpc(_sent)


@rpc("authority", "reliable")
func _receive_amounts(amounts: PackedFloat32Array) -> void:
	for i in mini(amounts.size(), _deposits.size()):
		_deposits[i].remaining = amounts[i]

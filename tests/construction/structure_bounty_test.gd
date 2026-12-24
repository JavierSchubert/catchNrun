extends Node
## WP-32 H-22 structure bounty (docs/economy.README.md §3.2): a Hunter who destroys a structure
## gets 150 + 30 % of the Crystals invested in it (all levels + a running upgrade), once. Repair never
## creates extra bounty, the owner's demolish within the deny window still pays the Hunter, and
## the payout is announced once on the Hunter's own machine (resource bar "+N").
##   godot --headless --path . res://tests/construction/structure_bounty_test.tscn

const WALL_SCENE := preload("res://src/buildings/wall.tscn")
const RESOURCE_BAR_SCENE := preload("res://ui/hud/resource_bar/resource_bar.tscn")

## The local player is the Hunter (offline peer 1 = host), the structures belong to peer 2.
const HUNTER_PEER := 1
const OWNER_PEER := 2

var _failures: PackedStringArray = PackedStringArray()
var _announced: Array = []


func _ready() -> void:
	GameManager.prepare_game_test()
	var hunter: Dictionary = GameManager.players[HUNTER_PEER]
	hunter["role"] = RoleConfig.Role.HUNTER
	GameManager.players[HUNTER_PEER] = hunter
	GameManager.players[OWNER_PEER] = GameManager._new_player("Runner", RoleConfig.Role.RUNNER)
	GameManager._set_phase(GameManager.Phase.HUNTER_ACTIVE)
	GameManager.bounty_paid.connect(func(peer_id: int, amount: float) -> void:
		_announced.append([peer_id, amount])
	)
	_test_config()
	_test_invested_crystals()
	_test_bounty_on_kill()
	_test_no_bounty_without_hunter()
	_test_repair_never_adds_bounty()
	_test_demolish_within_the_deny_window()
	_test_route()
	await _test_resource_bar_pop()
	if _failures.is_empty():
		print("PASS: structure bounty")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _test_config() -> void:
	var config := GameManager.economy_config
	## The numbers are tuning (economy.tres); the test pins the formula, base + share x invested.
	var base := config.hunter_structure_bounty_base
	var share := config.hunter_structure_bounty_share
	_check(base > 0.0, "early kills count too: a destroyed structure always pays a base")
	_check(share > 0.0 and share <= 1.0, "the bounty is a share of the invested Crystals")
	_near(GameManager.structure_bounty_for(80.0), roundf(base + share * 80.0), "bounty = round(base + share x invested)")
	_near(GameManager.structure_bounty_for(4380.0), roundf(base + share * 4380.0), "a big investment pays its share")
	_near(GameManager.structure_bounty_for(0.0), 0.0, "nothing invested, no bounty")
	_check(config.bounty_deny_window > 0.0, "the owner's demolish has a deny window")


func _test_invested_crystals() -> void:
	var wall := _wall("InvestWall", 3)
	var def := wall.def
	_near(wall.invested_crystals(), def.cost_for_level(1) + def.cost_for_level(2) + def.cost_for_level(3),
		"invested = every level's cost")
	wall.begin_upgrade()
	_near(wall.invested_crystals(), def.cost_for_level(1) + def.cost_for_level(2) + def.cost_for_level(3)
		+ def.cost_for_level(4), "a running upgrade is already paid, so it counts")
	wall.free()


func _test_bounty_on_kill() -> void:
	var wall := _wall("KillWall", 10)
	var invested := wall.invested_crystals()
	var expected := GameManager.structure_bounty_for(invested)
	var before := GameManager.crystals_for(HUNTER_PEER)
	_announced.clear()
	wall.apply_damage(wall.max_health * 0.5, HUNTER_PEER)
	_near(GameManager.crystals_for(HUNTER_PEER), before, "no bounty before the structure falls")
	wall.apply_damage(wall.max_health, HUNTER_PEER)
	_check(not wall.health.is_alive(), "the second hit destroys the wall")
	_near(GameManager.crystals_for(HUNTER_PEER) - before, expected,
		"destroying a Lv 10 wall (invested %d) pays %d" % [int(invested), int(expected)])
	_check(_announced.size() == 1 and _announced[0][0] == HUNTER_PEER and is_equal_approx(_announced[0][1], expected),
		"the bounty is announced once to the Hunter (got %s)" % [_announced])


func _test_no_bounty_without_hunter() -> void:
	var wall := _wall("NoHunterWall", 5)
	var before := GameManager.crystals_for(HUNTER_PEER)
	wall.apply_damage(wall.max_health * 2.0)
	_near(GameManager.crystals_for(HUNTER_PEER), before, "damage with no Hunter attached pays no bounty")


func _test_repair_never_adds_bounty() -> void:
	var wall := _wall("RepairWall", 5)
	var expected := GameManager.structure_bounty_for(wall.invested_crystals())
	var before := GameManager.crystals_for(HUNTER_PEER)
	for i in 3:
		wall.apply_damage(wall.max_health * 0.9, HUNTER_PEER)
		wall.repair(wall.max_health)
	_near(GameManager.crystals_for(HUNTER_PEER), before, "repaired damage never pays a bounty")
	wall.apply_damage(wall.max_health * 2.0, HUNTER_PEER)
	_near(GameManager.crystals_for(HUNTER_PEER) - before, expected,
		"the kill pays the bounty once, however often it was repaired")


func _test_demolish_within_the_deny_window() -> void:
	var window := GameManager.economy_config.bounty_deny_window
	var denied := _wall("DenyWall", 6)
	var expected := GameManager.structure_bounty_for(denied.invested_crystals())
	denied.apply_damage(10.0, HUNTER_PEER)
	denied.server_tick(window - 1.0)
	var before := GameManager.crystals_for(HUNTER_PEER)
	_near(denied.server_demolish(), expected, "demolishing within the window returns the bounty")
	_near(GameManager.crystals_for(HUNTER_PEER) - before, expected,
		"the owner's demolish within %d s of a Hunter hit still pays him" % int(window))
	_check(denied.is_queued_for_deletion(), "the structure is demolished")

	var late := _wall("LateWall", 6)
	late.apply_damage(10.0, HUNTER_PEER)
	late.server_tick(window + 1.0)
	before = GameManager.crystals_for(HUNTER_PEER)
	_near(late.server_demolish(), 0.0, "after the window a demolish pays nothing")
	_near(GameManager.crystals_for(HUNTER_PEER), before, "no Crystals after the window")

	var untouched := _wall("UntouchedWall", 6)
	before = GameManager.crystals_for(HUNTER_PEER)
	untouched.server_demolish()
	_near(GameManager.crystals_for(HUNTER_PEER), before, "a structure the Hunter never hit pays nothing")


## The announcement reaches the machine that plays the Hunter: here (offline / host / sandbox)
## locally; a connected remote peer over RPC; nobody when that peer is gone.
func _test_route() -> void:
	_check(GameManager.bounty_route(GameManager.local_peer_id()) == "local", "the local Hunter is told locally")
	_check(GameManager.bounty_route(999) == "none", "a peer that is not connected gets nothing")
	_near(GameManager.award_structure_bounty(999, 1000.0), 0.0, "a peer outside the roster is never paid")
	_announced.clear()
	GameManager.award_structure_bounty(OWNER_PEER, 1000.0)
	_check(_announced.is_empty(), "a bounty for another (unconnected) peer is not announced here")


func _test_resource_bar_pop() -> void:
	var bar := RESOURCE_BAR_SCENE.instantiate() as ResourceBar
	add_child(bar)
	await get_tree().process_frame
	var label := bar.get_node("%BountyLabel") as Label
	_check(not label.visible, "no bounty label before a bounty")
	GameManager.bounty_paid.emit(OWNER_PEER, 300.0)
	_check(not label.visible, "another player's bounty never pops here")
	GameManager.award_structure_bounty(HUNTER_PEER, 1500.0)
	_check(label.visible, "the Hunter's bounty pops next to the balance")
	_check(label.text == "+600", "the pop shows the bounty 150 + 0.3 x 1500 (got '%s')" % label.text)
	_check(ResourceBar.bounty_text(2749.6) == "+2750", "the pop rounds to whole Crystals")
	bar.free()


func _wall(node_name: String, level: int) -> Building:
	var wall := WALL_SCENE.instantiate() as Building
	wall.name = node_name
	wall.owner_peer_id = OWNER_PEER
	add_child(wall)
	wall.state = Building.State.IDLE
	while wall.level < level:
		wall.begin_upgrade()
		wall._complete_construction()
	return wall


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _near(actual: float, expected: float, message: String, eps := 0.01) -> void:
	if absf(actual - expected) > eps:
		_failures.append("%s (got %s expected %s)" % [message, actual, expected])

extends Node
## WP-32 Hunter bot: HunterBotBrain decisions (skill points, casts, shopping) as pure rules,
## then the Unit bot hooks on a real Hunter (offline peer = host, request paths only).
##   godot --headless --path . res://tests/bots/hunter_bot_brain_test.tscn

const Brain := preload("res://src/units/bot/hunter_bot_brain.gd")
const HUNTER_SCENE := preload("res://src/units/hunter/hunter.tscn")
const SHOP_SCENE := preload("res://src/buildings/item_shop/item_shop.tscn")
const WALL_SCENE := preload("res://src/buildings/wall.tscn")
const HUNTER_PEER := 1

var _failures: PackedStringArray = PackedStringArray()
var _world: Node2D


func _ready() -> void:
	GameManager.prepare_game_test()
	var entry: Dictionary = GameManager.players[HUNTER_PEER]
	entry["role"] = RoleConfig.Role.HUNTER
	GameManager.players[HUNTER_PEER] = entry
	GameManager._set_phase(GameManager.Phase.HUNTER_ACTIVE)
	_world = Node2D.new()
	add_child(_world)

	_test_point_order()
	_test_cast_choice()
	_test_shop_choice()
	_test_brain_state()
	await _test_bot_spends_and_casts()
	await _test_bot_phases_on_low_health()
	await _test_bot_shops()
	if _failures.is_empty():
		print("PASS: hunter bot brain")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _test_point_order() -> void:
	var I := HunterSkills.Index
	var default := HunterSkills.default_loadout()
	_eq(Brain.rank_up_slot(HunterSkills.empty_ranks(), 1, default), default.find(I.BREAKER),
		"the first point goes to Breaker")
	_eq(Brain.rank_up_slot(PackedInt32Array([0, 0, 1, 0]), 2, default), default.find(I.SPRINT),
		"Breaker capped at Lv 2: next in the order that is equipped (Sprint; Plunder is not)")
	_eq(Brain.rank_up_slot(PackedInt32Array([1, 1, 3, 0]), 6, default), HunterSkills.ULTIMATE_SLOT,
		"the ultimate first as soon as it opens")
	_eq(Brain.rank_up_slot(PackedInt32Array([0, 0, 1, 0]), 1, default), -1, "no point -> nothing")
	var no_breaker := PackedInt32Array([I.SEEK, I.SPRINT, I.PLUNDER, I.PHASE])
	_eq(Brain.rank_up_slot(HunterSkills.empty_ranks(), 1, no_breaker), no_breaker.find(I.PLUNDER),
		"without Breaker the order continues with Plunder")
	var ranks := HunterSkills.empty_ranks()
	for level in range(1, 19):
		var slot := Brain.rank_up_slot(ranks, level, no_breaker)
		if slot >= 0:
			ranks[slot] += 1
	_eq(HunterSkills.spent_points(ranks), 18, "following the bot spends every point up to Lv 18")


func _test_cast_choice() -> void:
	var I := HunterSkills.Index
	var default := HunterSkills.default_loadout()
	var all := [true, true, true, true]
	var none := [false, false, false, false]
	var phase_kit := PackedInt32Array([I.SEEK, I.SPRINT, I.PLUNDER, I.PHASE])
	var hurt := Brain.situation(true, true, false, 80.0, true, 0.2, true)
	_eq(Brain.cast_slot(phase_kit, all, hurt), phase_kit.find(I.PHASE), "Phase when low and taking damage")
	_check(Brain.cast_slot(phase_kit, all, Brain.situation(true, true, false, 80.0, true, 0.2, false))
		!= phase_kit.find(I.PHASE), "no Phase while not taking damage")
	_check(Brain.cast_slot(phase_kit, all, Brain.situation(true, true, false, 80.0, true, 0.9, true))
		!= phase_kit.find(I.PHASE), "no Phase while Health is still high")
	_eq(Brain.cast_slot(default, all, hurt), default.find(I.BREAKER),
		"without Phase in the loadout a hurt bot keeps fighting")
	_eq(Brain.cast_slot(default, all, Brain.situation()), default.find(I.SEEK), "Seek when no target is known")
	var at_wall := Brain.situation(true, false, true, 60.0, true, 1.0, false)
	_eq(Brain.cast_slot(default, all, at_wall), default.find(I.SEEK), "Seek also while farming (no Runner known)")
	var no_seek := [false, true, true, true]
	_eq(Brain.cast_slot(default, no_seek, at_wall), default.find(I.BREAKER), "Breaker on a target in range")
	_eq(Brain.cast_slot(default, [false, true, false, true], at_wall), default.find(I.FRENZY),
		"Frenzy while fighting when Breaker is down")
	_eq(Brain.cast_slot(phase_kit, [false, true, true, false], at_wall), phase_kit.find(I.PLUNDER),
		"Plunder while hitting a structure")
	var runner_in_range := Brain.situation(true, true, false, 60.0, true, 1.0, false)
	_eq(Brain.cast_slot(phase_kit, [true, true, true, true], runner_in_range), -1,
		"no Plunder on a Runner, no Seek with a Runner known")
	_eq(Brain.cast_slot(default, all, Brain.situation(true, true, false, 600.0, false, 1.0, false)),
		default.find(I.SPRINT), "Sprint on a long chase")
	_eq(Brain.cast_slot(default, all, Brain.situation(true, true, false, 200.0, false, 1.0, false)), -1,
		"no Sprint on a short chase")
	_eq(Brain.cast_slot(default, none, hurt), -1, "nothing castable -> nothing")


func _test_shop_choice() -> void:
	var items := ShopCatalog.items_for_role(RoleConfig.Role.HUNTER)
	_check(not items.is_empty(), "the Hunter shop has items")
	if items.is_empty():
		return
	var cheapest := INF
	for entry in items:
		cheapest = minf(cheapest, ShopCatalog.cost_for(entry, 0))
	var empty := PackedStringArray()
	_eq(Brain.next_purchase(items, empty, cheapest - 1.0), "", "nothing below the cheapest price")
	var pick := Brain.next_purchase(items, empty, cheapest)
	_check(not pick.is_empty(), "the cheapest first level is affordable")
	if pick.is_empty():
		return
	_near(ShopCatalog.cost_for(ShopCatalog.item_by_id(pick), 0), cheapest, "it picks the cheapest level")
	## Owning a level: the owned item competes with its *next* level's price, the others with
	## their first level. Expected value comes from the shop data, so price tuning cannot break it.
	var owned := PackedStringArray([pick])
	var second := Brain.next_purchase(items, owned, 1.0e9)
	var expected_cost := INF
	for entry in items:
		var level := ShopCatalog.level_of(owned, str(entry["id"]))
		if not ShopCatalog.is_max_level(entry, level):
			expected_cost = minf(expected_cost, ShopCatalog.cost_for(entry, level))
	_near(ShopCatalog.cost_for(ShopCatalog.item_by_id(second), ShopCatalog.level_of(owned, second)),
		expected_cost, "an owned item's next level is weighed by its own price")
	var maxed := PackedStringArray()
	var top := ShopCatalog.max_level_of(ShopCatalog.item_by_id(pick))
	for i in top:
		maxed.append(pick)
	if top > 0:
		_check(Brain.next_purchase([ShopCatalog.item_by_id(pick)], maxed, 1.0e9) == "", "a maxed item is never picked")
	## Every slot taken: it levels what it owns, however cheap a new item would be.
	var full := PackedStringArray()
	for i in ShopCatalog.slots_for_role(RoleConfig.Role.HUNTER):
		for level in 2:
			full.append(str(items[i]["id"]))
	_check(full.has(Brain.next_purchase(items, full, 1.0e9)), "with a full inventory it only levels its own items")


func _test_brain_state() -> void:
	var brain := Brain.new()
	_check(brain.ready_to_decide(), "the first decision comes at once")
	_check(not brain.ready_to_decide(), "decisions are paced")
	brain.tick(Brain.DECISION_INTERVAL)
	_check(brain.ready_to_decide(), "the next decision after the interval")
	brain.note_health(100.0)
	_check(not brain.recently_damaged(), "no damage yet")
	brain.note_health(90.0)
	_check(brain.recently_damaged(), "a Health drop counts as taking damage")
	brain.tick(Brain.RECENT_DAMAGE_SECONDS + 0.1)
	brain.note_health(95.0)
	_check(not brain.recently_damaged(), "regeneration is not damage; it wears off")
	_check(not brain.needs_rest(Brain.REST_BELOW + 0.05), "a scratch is no reason to leave")
	_check(brain.needs_rest(Brain.REST_BELOW - 0.05), "low Health sends it off to heal")
	_check(brain.needs_rest(Brain.REST_UNTIL - 0.05), "until it is nearly full again")
	_check(not brain.needs_rest(Brain.REST_UNTIL), "then it comes back")
	var items := ShopCatalog.items_for_role(RoleConfig.Role.HUNTER)
	_check(not brain.consider_shopping(items, PackedStringArray(), 1.0e9, true, true), "no shopping in a fight")
	_check(not brain.consider_shopping(items, PackedStringArray(), 1.0e9, false, false), "no shopping without a shop")
	_check(not brain.consider_shopping(items, PackedStringArray(), 0.0, false, true), "no shopping when broke")
	_check(brain.consider_shopping(items, PackedStringArray(), 1.0e9, false, true), "shopping when affordable and calm")
	_check(brain.is_shopping(), "the trip is running")
	brain.tick(Brain.SHOP_TIMEOUT)
	_check(brain.shop_timed_out(), "a trip gives up after the timeout")
	brain.finish_shopping()
	_check(not brain.consider_shopping(items, PackedStringArray(), 1.0e9, false, true), "a retry waits")
	brain.tick(Brain.SHOP_RETRY_DELAY)
	_check(brain.consider_shopping(items, PackedStringArray(), 1.0e9, false, true), "after the delay it may shop again")


## On the host the request paths apply at once: the bot raises Breaker and arms it.
func _test_bot_spends_and_casts() -> void:
	var hunter := await _spawn()
	hunter._bot_brain = Brain.new()
	hunter._bot_decide(null)
	var breaker := hunter.slot_of(HunterSkills.Index.BREAKER)
	_eq(hunter.skill_rank(breaker), 1, "the bot spends its first point on Breaker")
	var wall := WALL_SCENE.instantiate() as Building
	wall.name = "BotWall"
	wall.owner_peer_id = 2
	_world.add_child(wall)
	wall.state = Building.State.IDLE
	hunter.global_position = wall.global_position + Vector2(40, 0)
	await get_tree().physics_frame
	_check(hunter.attack.in_attack_range(hunter.global_position, wall), "test setup: the wall is in range")
	hunter._bot_decide(wall)
	_check(hunter.skill_active[breaker] > 0.0, "the bot arms Breaker before hitting a structure in range")
	wall.free()
	hunter.free()


func _test_bot_phases_on_low_health() -> void:
	var hunter := await _spawn()
	var I := HunterSkills.Index
	hunter.server_apply_loadout(PackedInt32Array([I.SEEK, I.SPRINT, I.BREAKER, I.PHASE]))
	hunter.debug_set_level(6)
	hunter._bot_brain = Brain.new()
	hunter._bot_decide(null)
	_eq(hunter.skill_rank(HunterSkills.ULTIMATE_SLOT), 1, "the bot takes Phase as soon as it opens")
	var maximum := hunter.stats.final_value(StatBlock.Stat.MAX_HEALTH)
	hunter._bot_brain.note_health(hunter.health.current)
	hunter.health.take_damage(maximum * 0.8, maximum)
	hunter._bot_brain.note_health(hunter.health.current)
	hunter._bot_brain.tick(Brain.DECISION_INTERVAL)
	hunter._bot_decide(null)
	_check(hunter.is_phased(), "low and taking damage: the bot casts Phase")
	hunter.free()


## A calm bot with Crystals walks to the shop and buys there.
func _test_bot_shops() -> void:
	var hunter := await _spawn()
	var shop := SHOP_SCENE.instantiate() as ItemShop
	shop.name = "BotShop"
	_world.add_child(shop)
	shop.global_position = Vector2(600, 0)
	var entry: Dictionary = GameManager.players[HUNTER_PEER]
	entry["crystals"] = 1.0e6
	GameManager.players[HUNTER_PEER] = entry
	hunter.global_position = Vector2(-600, 0)
	await get_tree().physics_frame
	hunter._bot_brain = Brain.new()
	hunter._bot_decide(null)
	_check(hunter._bot_brain.is_shopping(), "with Crystals and no fight the bot goes shopping")
	hunter._bot_shop_tick()
	_check(hunter.movement.has_order(), "it walks towards the shop")
	_check(hunter.shop_inventory.is_empty(), "nothing is bought from afar")
	hunter.global_position = shop.approach_point(hunter.global_position, hunter.config.body_radius)
	_check(hunter.in_shop_range(shop), "the approach point is inside the shop's reach")
	hunter._bot_shop_tick()
	_eq(hunter.shop_inventory.size(), 1, "at the shop it buys a level")
	for i in 3:
		hunter._bot_brain.tick(Brain.BUY_INTERVAL)
		hunter._bot_shop_tick()
	_eq(hunter.shop_inventory.size(), 4, "it keeps buying, one level per interval")
	shop.free()
	hunter.free()


func _spawn() -> Unit:
	var unit := HUNTER_SCENE.instantiate() as Unit
	unit.name = str(HUNTER_PEER) ## Unit reads its peer id from the node name.
	_world.add_child(unit)
	unit.set_physics_process(false)
	await get_tree().physics_frame
	return unit


func _eq(actual: Variant, expected: Variant, message: String) -> void:
	if actual != expected:
		_failures.append("%s (got %s, expected %s)" % [message, actual, expected])


func _near(actual: float, expected: float, message: String) -> void:
	if not is_equal_approx(actual, expected):
		_failures.append("%s (got %s, expected %s)" % [message, actual, expected])


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)

extends Node
## WP-32 H-15 / H-16: the Hunter Item Shop on a real Hunter (offline peer = host): items with
## priced levels (prices from balance/shop/items/*.tres), two-stat items, the level cap, selling the last level for its
## price, and Siege Hammer's damage against structures.
##   godot --headless --path . res://tests/shop/item_shop_test.tscn

const HUNTER_SCENE := preload("res://src/units/hunter/hunter.tscn")
const WALL_SCENE := preload("res://src/buildings/wall.tscn")
const RUNNER_SCENE := preload("res://src/units/runner/runner.tscn")
const SHOP_SCENE := preload("res://src/buildings/item_shop/item_shop.tscn")
const HUNTER_PEER := 1
const BUDGET := 50000.0

var _failures: PackedStringArray = PackedStringArray()
var _world: Node2D


func _ready() -> void:
	GameManager.prepare_game_test()
	var entry: Dictionary = GameManager.players[HUNTER_PEER]
	entry["role"] = RoleConfig.Role.HUNTER
	entry["crystals"] = BUDGET
	GameManager.players[HUNTER_PEER] = entry
	GameManager._set_phase(GameManager.Phase.HUNTER_ACTIVE)
	_world = Node2D.new()
	add_child(_world)

	await _test_levels_and_cap()
	await _test_two_stat_items()
	await _test_sell_last_level()
	await _test_inventory_slots()
	await _test_growing_levels()
	await _test_tough_structures_pay_their_worth()
	await _test_siege_hammer_on_structures()
	await _test_sanctuary_regen()
	await _test_dealing_damage_pauses_regen()
	_test_sanctuary_blocks_building()
	await _test_right_click_intent_on_the_shop()
	await _test_reach_and_clicks()
	await _test_walks_to_the_shop_and_opens_it()
	if _failures.is_empty():
		print("PASS: item shop")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _test_levels_and_cap() -> void:
	var hunter := await _spawn()
	_set_crystals(BUDGET)
	_near(hunter.structure_damage_multiplier(), 1.0, "no structure bonus without the Siege Hammer")
	var hammer := ShopCatalog.item_by_id("shop_siege_hammer")
	var top := ShopCatalog.max_level_of(hammer)
	for level in top:
		var expected_price := ShopCatalog.cost_for(hammer, level)
		var before := GameManager.crystals_for(HUNTER_PEER)
		hunter._server_shop_buy("shop_siege_hammer")
		_near(before - GameManager.crystals_for(HUNTER_PEER), expected_price, "Siege Hammer level costs %d" % expected_price)
	_eq(ShopCatalog.level_of(hunter.shop_inventory, "shop_siege_hammer"), top, "every level bought")
	_near(hunter.structure_damage_multiplier(), 1.0 + float(ShopCatalog.total_bonuses(hammer, top)[0].value), "every level adds damage against structures")
	var before_cap := GameManager.crystals_for(HUNTER_PEER)
	hunter._server_shop_buy("shop_siege_hammer")
	_eq(ShopCatalog.level_of(hunter.shop_inventory, "shop_siege_hammer"), top, "no level above the top")
	_near(GameManager.crystals_for(HUNTER_PEER), before_cap, "a capped item costs nothing")
	var short := ShopCatalog.cost_for(ShopCatalog.item_by_id("shop_blade"), 0) - 1.0
	_set_crystals(short)
	hunter._server_shop_buy("shop_blade")
	_eq(ShopCatalog.level_of(hunter.shop_inventory, "shop_blade"), 0, "an unaffordable level is not bought")
	_near(GameManager.crystals_for(HUNTER_PEER), short, "and nothing is charged")
	hunter.free()


func _test_two_stat_items() -> void:
	var hunter := await _spawn()
	_set_crystals(BUDGET)
	var max_before := hunter.stats.final_value(StatBlock.Stat.MAX_HEALTH)
	var regen_before := hunter.stats.final_value(StatBlock.Stat.HEALTH_REGENERATION)
	var hp_before := hunter.health.current
	hunter._server_shop_buy("shop_vitality")
	_near(hunter.stats.final_value(StatBlock.Stat.MAX_HEALTH), max_before + float(ShopCatalog.item_by_id("shop_vitality").value), "Vitality: more Health")
	_near(hunter.stats.final_value(StatBlock.Stat.HEALTH_REGENERATION), regen_before + float(ShopCatalog.item_by_id("shop_vitality").secondary_value), "Vitality: regeneration")
	_near(hunter.health.current, hp_before + float(ShopCatalog.item_by_id("shop_vitality").value), "the bought Health arrives filled")
	var chance_before := hunter.stats.final_value(StatBlock.Stat.LIFESTEAL_CHANCE)
	var amount_before := hunter.stats.final_value(StatBlock.Stat.LIFESTEAL_AMOUNT)
	hunter._server_shop_buy("shop_bloodthirst")
	_near(hunter.stats.final_value(StatBlock.Stat.LIFESTEAL_CHANCE), chance_before + float(ShopCatalog.item_by_id("shop_bloodthirst").value), "Bloodthirst: lifesteal chance")
	_near(hunter.stats.final_value(StatBlock.Stat.LIFESTEAL_AMOUNT), amount_before + float(ShopCatalog.item_by_id("shop_bloodthirst").secondary_value), "Bloodthirst: lifesteal amount")
	var speed_before := hunter.stats.final_value(StatBlock.Stat.MOVEMENT_SPEED)
	hunter._server_shop_buy("shop_boots")
	_near(hunter.stats.final_value(StatBlock.Stat.MOVEMENT_SPEED), speed_before * (1.0 + float(ShopCatalog.item_by_id("shop_boots").value)), "Boots: movement speed")
	var attacks_before := hunter.stats.final_value(StatBlock.Stat.ATTACK_SPEED)
	hunter._server_shop_buy("shop_attack_speed")
	_near(hunter.stats.final_value(StatBlock.Stat.ATTACK_SPEED), attacks_before * (1.0 + float(ShopCatalog.item_by_id("shop_attack_speed").value)), "Swift Claws: attack speed")
	_near(hunter.attack.attack_interval, 1.0 / hunter.stats.final_value(StatBlock.Stat.ATTACK_SPEED), "he really swings faster")
	var crit_before := hunter.stats.final_value(StatBlock.Stat.CRITICAL_CHANCE)
	hunter._server_shop_buy("shop_crit")
	_near(hunter.stats.final_value(StatBlock.Stat.CRITICAL_CHANCE), crit_before + float(ShopCatalog.item_by_id("shop_crit").value), "Keen Eye: crit chance")
	## A client rebuilds the same modifiers from the replicated inventory.
	hunter._rebuild_shop_modifiers_from_inventory()
	_near(hunter.stats.final_value(StatBlock.Stat.MAX_HEALTH), max_before + float(ShopCatalog.item_by_id("shop_vitality").value), "rebuild keeps both Vitality bonuses")
	_near(hunter.stats.final_value(StatBlock.Stat.LIFESTEAL_AMOUNT), amount_before + float(ShopCatalog.item_by_id("shop_bloodthirst").secondary_value), "rebuild keeps both Bloodthirst bonuses")
	hunter.free()


func _test_sell_last_level() -> void:
	var hunter := await _spawn()
	_set_crystals(BUDGET)
	hunter._server_shop_buy("shop_armor")
	hunter._server_shop_buy("shop_blade")
	hunter._server_shop_buy("shop_armor")
	var defense := hunter.stats.final_value(StatBlock.Stat.DEFENSE)
	var before := GameManager.crystals_for(HUNTER_PEER)
	hunter._server_shop_sell(hunter.shop_inventory.rfind("shop_armor"))
	_near(GameManager.crystals_for(HUNTER_PEER) - before, ShopCatalog.cost_for(ShopCatalog.item_by_id("shop_armor"), 1),
		"selling Armor Lv 2 refunds the Lv 2 price")
	_eq(ShopCatalog.level_of(hunter.shop_inventory, "shop_armor"), 1, "Armor drops to Lv 1")
	_near(hunter.stats.final_value(StatBlock.Stat.DEFENSE), defense - float(ShopCatalog.bonuses(ShopCatalog.item_by_id("shop_armor"), 1)[0].value), "one level of Defense is gone")
	_set_crystals(10000.0)
	hunter._server_shop_buy("shop_armor")
	hunter._server_shop_sell(hunter.shop_inventory.rfind("shop_armor"))
	_near(GameManager.crystals_for(HUNTER_PEER), 10000.0, "buy -> sell is neutral")
	hunter.free()


## One slot per item, whatever its level; a full inventory takes no new item until one is sold.
func _test_inventory_slots() -> void:
	var hunter := await _spawn()
	_set_crystals(BUDGET)
	var items := ShopCatalog.items_for_role(RoleConfig.Role.HUNTER)
	var slots := ShopCatalog.slots_for_role(RoleConfig.Role.HUNTER)
	_check(items.size() > slots, "the shop sells more items than the inventory holds")
	for i in slots:
		hunter._server_shop_buy(str(items[i].id))
	_eq(ShopCatalog.slot_items(hunter.shop_inventory).size(), slots, "every slot holds an item")
	var extra := str(items[slots].id)
	var before := GameManager.crystals_for(HUNTER_PEER)
	hunter._server_shop_buy(extra)
	_eq(ShopCatalog.level_of(hunter.shop_inventory, extra), 0, "a full inventory takes no new item")
	_near(GameManager.crystals_for(HUNTER_PEER), before, "and charges nothing for it")
	var first := str(items[0].id)
	hunter._server_shop_buy(first)
	_eq(ShopCatalog.level_of(hunter.shop_inventory, first), 2, "an owned item still levels up")
	before = GameManager.crystals_for(HUNTER_PEER)
	hunter._server_shop_sell_item(first)
	_eq(ShopCatalog.level_of(hunter.shop_inventory, first), 0, "selling the item sells all of its levels")
	_near(GameManager.crystals_for(HUNTER_PEER) - before, ShopCatalog.cost_for(items[0], 0) + ShopCatalog.cost_for(items[0], 1),
		"for the price of all of them")
	hunter._server_shop_buy(extra)
	_eq(ShopCatalog.level_of(hunter.shop_inventory, extra), 1, "the free slot takes the new item")
	hunter.free()


## Later levels add more (value_growth), and buying one by one equals the rebuild of a client.
func _test_growing_levels() -> void:
	var hunter := await _spawn()
	_set_crystals(BUDGET)
	var claws := ShopCatalog.item_by_id("shop_attack_speed")
	var top := ShopCatalog.max_level_of(claws)
	_check(float(ShopCatalog.bonuses(claws, top - 1)[0].value) > float(ShopCatalog.bonuses(claws, 0)[0].value),
		"the last level of Swift Claws adds more than the first")
	var base := hunter.stats.final_value(StatBlock.Stat.ATTACK_SPEED)
	for level in top:
		hunter._server_shop_buy("shop_attack_speed")
	var expected := base * (1.0 + float(ShopCatalog.total_bonuses(claws, top)[0].value))
	_near(hunter.stats.final_value(StatBlock.Stat.ATTACK_SPEED), expected, "every level counts with its own bonus")
	hunter._rebuild_shop_modifiers_from_inventory()
	_near(hunter.stats.final_value(StatBlock.Stat.ATTACK_SPEED), expected, "a client rebuilds the same total")
	## Many swings a second keep their exact rate although the game ticks 60 times a second.
	hunter.attack._cooldown = 0.0
	var swings := 0
	for frame in 600:
		hunter.attack.tick(1.0 / 60.0)
		if hunter.attack.can_swing():
			hunter.attack.mark_swung()
			swings += 1
	_check(absf(swings - expected * 10.0) <= 2.0, "10 s at %.1f swings/s are %d swings" % [expected, swings])
	hunter.free()


## A late Wall holds far more HP than its price: damage on it pays the Hunter its worth only.
func _test_tough_structures_pay_their_worth() -> void:
	var hunter := await _spawn()
	_set_crystals(0.0)
	var wall := _wall("ToughWall")
	wall.level = wall.def.max_level
	wall.max_health = wall.def.hp_for_level(wall.level)
	wall.health.current = wall.max_health
	_check(wall.toughness() > 1.0, "the last Wall level is tougher than its price")
	var before := wall.health.current
	hunter._perform_melee_on_building(wall)
	var dealt := before - wall.health.current
	_near(GameManager.crystals_for(HUNTER_PEER), dealt / wall.toughness() * GameManager.economy_config.hunter_crystals_per_damage,
		"the hit pays damage / toughness")
	wall.free()
	hunter.free()


func _test_siege_hammer_on_structures() -> void:
	var hunter := await _spawn()
	_set_crystals(BUDGET)
	## No crits, so the hit is exactly the melee damage.
	var no_crit := StatModifier.new()
	no_crit.kind = StatModifier.Kind.FLAT
	no_crit.stat = StatBlock.Stat.CRITICAL_CHANCE
	no_crit.value = -1.0
	hunter.stats.add_modifier(no_crit)
	var damage := hunter.stats.final_value(StatBlock.Stat.MELEE_DAMAGE)
	var wall := _wall("PlainWall")
	var hp := wall.health.current
	hunter._perform_melee_on_building(wall)
	_near(hp - wall.health.current, damage, "a plain hit on a wall is the melee damage")
	hunter._server_shop_buy("shop_siege_hammer")
	var hammered := _wall("HammerWall")
	hp = hammered.health.current
	hunter.attack._cooldown = 0.0
	hunter._perform_melee_on_building(hammered)
	_near(hp - hammered.health.current, damage * (1.0 + float(ShopCatalog.item_by_id("shop_siege_hammer").value)), "Siege Hammer Lv 1: more damage against the wall")
	wall.free()
	hammered.free()
	hunter.free()


## WP-39: Hunter regen 6/s (Lv 1), ×10 inside the shop sanctuary once out of combat; a hit
## stops it for the normal 3 s delay; Runners get no bonus; no overheal. Injected delta.
func _test_sanctuary_regen() -> void:
	var shop := SHOP_SCENE.instantiate() as ItemShop
	_world.add_child(shop)
	shop.global_position = Vector2(2000.0, 0.0)
	var hunter := await _spawn()
	var maximum := hunter.stats.final_value(StatBlock.Stat.MAX_HEALTH)

	hunter.global_position = Vector2(-2000.0, 0.0)
	_set_out_of_combat_hp(hunter, 50.0, maximum)
	hunter._regen(1.0)
	_near(hunter.health.current, 56.0, "outside the sanctuary the Hunter regenerates 6 HP/s")

	hunter.global_position = shop.global_position + Vector2(ItemShop.SANCTUARY_RADIUS - 20.0, 0.0)
	_set_out_of_combat_hp(hunter, 50.0, maximum)
	hunter._regen(1.0)
	_near(hunter.health.current, 110.0, "inside the sanctuary the Hunter regenerates 60 HP/s")

	hunter.health.take_damage(10.0, maximum)
	var after_hit := hunter.health.current
	hunter._regen(2.9)
	_near(hunter.health.current, after_hit, "no regen (and no bonus) within 3 s of a hit")
	hunter._regen(0.2) ## crosses the delay; the delay tick itself heals nothing
	hunter._regen(1.0)
	_near(hunter.health.current, after_hit + 60.0, "the bonus returns once out of combat")

	hunter._regen(10.0)
	_near(hunter.health.current, maximum, "no overheal")

	var runner := RUNNER_SCENE.instantiate() as Unit
	runner.name = "2"
	_world.add_child(runner)
	runner.set_physics_process(false)
	await get_tree().physics_frame
	runner.global_position = shop.global_position
	_near(runner.sanctuary_regen_factor(), 1.0, "Runners get no sanctuary bonus")
	_near(hunter.sanctuary_regen_factor(), 10.0, "the Hunter gets the bonus in the sanctuary")
	runner.free()
	hunter.free()
	shop.free()


## Out of combat = no damage taken AND none dealt: a Hunter who hits a Runner or a structure
## without being hit back does not regenerate until the delay has passed since his last hit.
func _test_dealing_damage_pauses_regen() -> void:
	var hunter := await _spawn()
	hunter.global_position = Vector2(-2000.0, 0.0)
	var maximum := hunter.stats.final_value(StatBlock.Stat.MAX_HEALTH)
	var regen := hunter.stats.final_value(StatBlock.Stat.HEALTH_REGENERATION)
	var delay := hunter.config.regen_delay_after_damage
	_check(delay > 0.0, "the Hunter has an out-of-combat delay")
	var runner := RUNNER_SCENE.instantiate() as Unit
	runner.name = "2"
	_world.add_child(runner)
	runner.set_physics_process(false)
	await get_tree().physics_frame
	var wall := WALL_SCENE.instantiate() as Building
	wall.name = "RegenWall"
	wall.owner_peer_id = 2
	_world.add_child(wall)
	wall.state = Building.State.IDLE

	for target in [runner, wall]:
		var label := "a Runner" if target == runner else "a structure"
		_set_out_of_combat_hp(hunter, 50.0, maximum)
		var target_hp: float = target.health.current + (wall.shield.current if target == wall else 0.0)
		if target == runner:
			hunter._perform_melee_on_unit(runner)
		else:
			hunter._perform_melee_on_building(wall)
		var target_after: float = target.health.current + (wall.shield.current if target == wall else 0.0)
		_check(target_after < target_hp, "the Hunter's swing hits %s" % label)
		var hp := hunter.health.current ## lifesteal may have healed him; that is not regen
		hunter._regen(delay - 0.1)
		_near(hunter.health.current, hp, "no regen within the delay after hitting %s" % label)
		hunter._regen(0.2) ## crosses the delay; the delay tick itself heals nothing
		hunter._regen(1.0)
		_near(hunter.health.current, minf(hp + regen, maximum), "regen resumes once he stops hitting %s" % label)
	runner.free()
	wall.free()
	hunter.free()


## Sets HP without a combat delay (lowering HP counts as a hit and restarts the delay).
func _set_out_of_combat_hp(unit: Unit, value: float, maximum: float) -> void:
	unit.health.set_from_sync(value, maximum)
	unit._since_damage = unit.config.regen_delay_after_damage


## WP-39: no footprint may touch the sanctuary circle.
func _test_sanctuary_blocks_building() -> void:
	var grid := BuildGrid.new(64.0, Vector2(-1920.0, -1280.0), Rect2i(0, 0, 60, 40))
	var validator := PlacementValidator.new(grid)
	var centre := Vector2(0.0, 0.0)
	var zones: Array[Rect2] = [Rect2(centre, Vector2(ItemShop.SANCTUARY_RADIUS, ItemShop.SANCTUARY_RADIUS))]
	validator.no_build_zones = func() -> Array[Rect2]: return zones
	var cell_at := func(world: Vector2) -> Vector2i: return grid.world_to_cell(world)
	_eq(validator.can_place(cell_at.call(centre), Vector2i.ONE, null), false, "no Wall in the sanctuary centre")
	_eq(validator.can_place(cell_at.call(centre + Vector2(ItemShop.SANCTUARY_RADIUS - 10.0, 0.0)), Vector2i.ONE, null),
		false, "no Wall at the sanctuary edge")
	_eq(validator.can_place(cell_at.call(centre + Vector2(ItemShop.SANCTUARY_RADIUS + 70.0, 0.0)), Vector2i.ONE, null),
		true, "a Wall outside the sanctuary is allowed")


func _wall(node_name: String) -> Building:
	var wall := WALL_SCENE.instantiate() as Building
	wall.name = node_name
	wall.owner_peer_id = 2
	_world.add_child(wall)
	wall.state = Building.State.IDLE
	return wall


func _set_crystals(amount: float) -> void:
	var entry: Dictionary = GameManager.players[HUNTER_PEER]
	entry["crystals"] = amount
	GameManager.players[HUNTER_PEER] = entry


## Cursor / RMB (docs/controls.README.md §6): the shop is always the coin pouch; in reach the click
## opens it, from afar he walks there first.
func _test_right_click_intent_on_the_shop() -> void:
	var shop := SHOP_SCENE.instantiate() as ItemShop
	_world.add_child(shop)
	shop.global_position = Vector2(6000.0, 0.0)
	var hunter := await _spawn()
	hunter.global_position = shop.global_position + Vector2(ItemShop.interaction_reach() - 10.0, 0.0)
	var near := hunter.rmb_intent_at(shop.global_position)
	_eq(near["kind"], RmbIntent.Kind.SHOP, "RMB on the shop in reach opens it")
	_eq(near["enabled"], true, "the shop in reach is the full coin pouch")
	hunter.global_position = shop.global_position + Vector2(ItemShop.interaction_reach() + 200.0, 0.0)
	var far := hunter.rmb_intent_at(shop.global_position)
	_eq(far["kind"], RmbIntent.Kind.SHOP, "out of reach the cursor still names the shop")
	_eq(far["enabled"], true, "and the click works: he walks there and trades")
	_eq(hunter.rmb_intent_at(shop.global_position, true)["kind"], RmbIntent.Kind.MOVE,
		"Shift + RMB only queues moves / attacks, never the shop")
	_eq(CursorManager.cursor_for(near), "shop", "the shop intent shows the shop cursor")
	hunter.free()
	shop.free()


## The reach runs around the square shop: sides and corners work, whatever the unit's size.
func _test_reach_and_clicks() -> void:
	var shop := SHOP_SCENE.instantiate() as ItemShop
	_world.add_child(shop)
	shop.global_position = Vector2(8000.0, 0.0)
	var hunter := await _spawn()
	var rect := shop.world_rect()
	var body := hunter.config.body_radius
	for side: Vector2 in [Vector2(1, 0), Vector2(1, 1), Vector2(-1, 1), Vector2(0, -1), Vector2(-1, -1)]:
		## Touching: the body rests against the side or the corner.
		hunter.global_position = shop.global_position + side * rect.size * 0.5 + side.normalized() * body
		_check(hunter.in_shop_range(shop), "touching the shop at %s is in reach" % side)
		hunter.global_position += side.normalized() * (ItemShop.CAST_RANGE + 20.0)
		_check(not hunter.in_shop_range(shop), "too far away at %s" % side)
		_check(shop.in_reach(shop.approach_point(hunter.global_position, body), body), "he walks into reach from %s" % side)
	for corner: Vector2 in [rect.position, rect.end]:
		_eq(hunter._item_shop_at(corner), shop, "the corners of the shop are the shop")
	_eq(hunter._item_shop_at(rect.end + Vector2(80, 0)), null, "the ground next to it is not")
	## The host sells nothing to someone far away.
	_set_crystals(BUDGET)
	hunter.global_position = shop.global_position + Vector2(1500.0, 0.0)
	hunter._server_shop_buy("shop_blade")
	_eq(hunter.shop_inventory.size(), 0, "no purchase from across the map")
	hunter.free()
	shop.free()


## Stands in for the shop panel: remembers whether the shop was opened.
class FakeShopUi extends Node:
	var opened := false

	func open_shop() -> void:
		opened = true

	func is_open() -> bool:
		return opened


func _test_walks_to_the_shop_and_opens_it() -> void:
	var shop := SHOP_SCENE.instantiate() as ItemShop
	_world.add_child(shop)
	shop.global_position = Vector2(1000.0, 0.0)
	var ui := FakeShopUi.new()
	ui.add_to_group("item_shop_ui")
	add_child(ui)
	var hunter := await _spawn()
	hunter.set_physics_process(true)
	hunter.global_position = shop.global_position + Vector2(500.0, 500.0)
	hunter._visit_item_shop(shop)
	_check(not ui.opened, "from afar the shop does not open at once")
	for frame in 240:
		if ui.opened:
			break
		await get_tree().physics_frame
	_check(ui.opened, "he walks to the shop and it opens on arrival")
	ui.opened = false
	hunter.global_position = shop.global_position + Vector2(500.0, 500.0)
	hunter._visit_item_shop(shop)
	hunter.issue_move(shop.global_position + Vector2(130.0, 200.0))
	for frame in 240:
		await get_tree().physics_frame
	_check(not ui.opened, "another command on the way drops the visit")
	ui.free()
	hunter.free()
	shop.free()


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

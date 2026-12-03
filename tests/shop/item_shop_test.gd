extends Node
## WP-32 H-15 / H-16: the Hunter Item Shop on a real Hunter (offline peer = host): six items with
## three levels at 1000 / 5000 / 25000 (H-23, Crystal numbers x10 since 2026-12-02), two-stat items, the level cap, selling the last level for its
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
	await _test_siege_hammer_on_structures()
	await _test_sanctuary_regen()
	_test_sanctuary_blocks_building()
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
	for expected_price in [1000.0, 5000.0, 25000.0]:
		var before := GameManager.crystals_for(HUNTER_PEER)
		hunter._server_shop_buy("shop_siege_hammer")
		_near(before - GameManager.crystals_for(HUNTER_PEER), expected_price, "Siege Hammer level costs %d" % expected_price)
	_eq(ShopCatalog.level_of(hunter.shop_inventory, "shop_siege_hammer"), 3, "three levels bought")
	_near(hunter.structure_damage_multiplier(), 1.6, "+20% per level against structures")
	var before_cap := GameManager.crystals_for(HUNTER_PEER)
	hunter._server_shop_buy("shop_siege_hammer")
	_eq(ShopCatalog.level_of(hunter.shop_inventory, "shop_siege_hammer"), 3, "no fourth level")
	_near(GameManager.crystals_for(HUNTER_PEER), before_cap, "a capped item costs nothing")
	_set_crystals(500.0)
	hunter._server_shop_buy("shop_blade")
	_eq(ShopCatalog.level_of(hunter.shop_inventory, "shop_blade"), 0, "an unaffordable level is not bought")
	_near(GameManager.crystals_for(HUNTER_PEER), 500.0, "and nothing is charged")
	hunter.free()


func _test_two_stat_items() -> void:
	var hunter := await _spawn()
	_set_crystals(BUDGET)
	var max_before := hunter.stats.final_value(StatBlock.Stat.MAX_HEALTH)
	var regen_before := hunter.stats.final_value(StatBlock.Stat.HEALTH_REGENERATION)
	var hp_before := hunter.health.current
	hunter._server_shop_buy("shop_vitality")
	_near(hunter.stats.final_value(StatBlock.Stat.MAX_HEALTH), max_before + 60.0, "Vitality: +60 Health")
	_near(hunter.stats.final_value(StatBlock.Stat.HEALTH_REGENERATION), regen_before + 1.0, "Vitality: +1 regeneration")
	_near(hunter.health.current, hp_before + 60.0, "the bought Health arrives filled")
	var chance_before := hunter.stats.final_value(StatBlock.Stat.LIFESTEAL_CHANCE)
	var amount_before := hunter.stats.final_value(StatBlock.Stat.LIFESTEAL_AMOUNT)
	hunter._server_shop_buy("shop_bloodthirst")
	_near(hunter.stats.final_value(StatBlock.Stat.LIFESTEAL_CHANCE), chance_before + 0.1, "Bloodthirst: +10% lifesteal chance")
	_near(hunter.stats.final_value(StatBlock.Stat.LIFESTEAL_AMOUNT), amount_before + 3.0, "Bloodthirst: +3 lifesteal amount")
	var speed_before := hunter.stats.final_value(StatBlock.Stat.MOVEMENT_SPEED)
	hunter._server_shop_buy("shop_boots")
	_near(hunter.stats.final_value(StatBlock.Stat.MOVEMENT_SPEED), speed_before * 1.05, "Boots: +5% movement speed")
	## A client rebuilds the same modifiers from the replicated inventory.
	hunter._rebuild_shop_modifiers_from_inventory()
	_near(hunter.stats.final_value(StatBlock.Stat.MAX_HEALTH), max_before + 60.0, "rebuild keeps both Vitality bonuses")
	_near(hunter.stats.final_value(StatBlock.Stat.LIFESTEAL_AMOUNT), amount_before + 3.0, "rebuild keeps both Bloodthirst bonuses")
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
	_near(GameManager.crystals_for(HUNTER_PEER) - before, 5000.0, "selling Armor Lv 2 refunds the Lv 2 price")
	_eq(ShopCatalog.level_of(hunter.shop_inventory, "shop_armor"), 1, "Armor drops to Lv 1")
	_near(hunter.stats.final_value(StatBlock.Stat.DEFENSE), defense - 10.0, "one level of Defense is gone")
	_set_crystals(10000.0)
	hunter._server_shop_buy("shop_armor")
	hunter._server_shop_sell(hunter.shop_inventory.rfind("shop_armor"))
	_near(GameManager.crystals_for(HUNTER_PEER), 10000.0, "buy -> sell is neutral")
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
	_near(hp - hammered.health.current, damage * 1.2, "Siege Hammer Lv 1: +20% against the wall")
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

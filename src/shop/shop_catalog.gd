class_name ShopCatalog
extends RefCounted
## Fixed Hunter shop items (Crystal spend → StatModifier). Runner catalog empty in v1.
## Price scales per owned copy: cost_for(entry, level) = round(cost * cost_growth^level),
## level = copies of that id already in Unit.shop_inventory (docs/economy.README.md §4).

## Used when an entry has no "cost_growth" key.
const DEFAULT_COST_GROWTH := 1.35

const ITEMS: Array[Dictionary] = [
	{
		"id": "shop_max_health",
		"stat": StatBlock.Stat.MAX_HEALTH,
		"value": 25.0,
		"percent": false,
		"cost": 40.0,
		"cost_growth": 1.35,
	},
	{
		"id": "shop_hp_regen",
		"stat": StatBlock.Stat.HEALTH_REGENERATION,
		"value": 1.0,
		"percent": false,
		"cost": 35.0,
		"cost_growth": 1.35,
	},
	{
		"id": "shop_defense",
		"stat": StatBlock.Stat.DEFENSE,
		"value": 4.0,
		"percent": false,
		"cost": 35.0,
		"cost_growth": 1.35,
	},
	{
		"id": "shop_move",
		"stat": StatBlock.Stat.MOVEMENT_SPEED,
		"value": 0.05,
		"percent": true,
		"cost": 45.0,
		"cost_growth": 1.35,
	},
	{
		"id": "shop_melee",
		"stat": StatBlock.Stat.MELEE_DAMAGE,
		"value": 0.08,
		"percent": true,
		"cost": 50.0,
		"cost_growth": 1.35,
	},
	{
		"id": "shop_attack_speed",
		"stat": StatBlock.Stat.ATTACK_SPEED,
		"value": 0.06,
		"percent": true,
		"cost": 45.0,
		"cost_growth": 1.35,
	},
	{
		"id": "shop_crit",
		"stat": StatBlock.Stat.CRITICAL_CHANCE,
		"value": 0.03,
		"percent": false,
		"cost": 40.0,
		"cost_growth": 1.35,
	},
	{
		"id": "shop_lifesteal",
		"stat": StatBlock.Stat.LIFESTEAL_CHANCE,
		"value": 0.03,
		"percent": false,
		"cost": 40.0,
		"cost_growth": 1.35,
	},
]


static func items_for_role(role: int) -> Array[Dictionary]:
	if role != RoleConfig.Role.HUNTER:
		return []
	return ITEMS.duplicate(true)


static func item_by_id(item_id: String) -> Dictionary:
	for entry in ITEMS:
		if str(entry.get("id", "")) == item_id:
			return entry
	return {}


## Current level of an item = how many copies of that id the inventory holds.
static func level_of(inventory: PackedStringArray, item_id: String) -> int:
	var level := 0
	for owned in inventory:
		if str(owned) == item_id:
			level += 1
	return level


static func cost_growth_of(entry: Dictionary) -> float:
	return float(entry.get("cost_growth", DEFAULT_COST_GROWTH))


## Price of buying the next copy when `level` copies are already owned.
static func cost_for(entry: Dictionary, level: int) -> float:
	if entry.is_empty():
		return 0.0
	var base := float(entry.get("cost", 0.0))
	return roundf(base * pow(cost_growth_of(entry), float(maxi(level, 0))))


## Refund for selling one copy when `level` copies are owned (before the sale):
## the price paid for the last level, so buy -> sell is neutral.
static func refund_for(entry: Dictionary, level: int) -> float:
	if level <= 0:
		return 0.0
	return cost_for(entry, level - 1)


static func format_bonus(entry: Dictionary) -> String:
	if entry.is_empty():
		return ""
	return StatIcons.format_bonus(
		int(entry.get("stat", 0)), float(entry.get("value", 0.0)), bool(entry.get("percent", false))
	)


static func make_modifier(entry: Dictionary) -> StatModifier:
	var modifier := StatModifier.new()
	modifier.stat = int(entry.get("stat", 0))
	modifier.value = float(entry.get("value", 0.0))
	modifier.kind = StatModifier.Kind.PERCENT if bool(entry.get("percent", false)) \
			else StatModifier.Kind.FLAT
	var item_id := str(entry.get("id", ""))
	if not item_id.is_empty():
		modifier.source = "shop:%s" % item_id
	return modifier

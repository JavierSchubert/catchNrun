class_name ShopCatalog
extends RefCounted
## Hunter shop items (Crystal spend -> StatModifiers). Runner catalog empty in v1.
## The items are data: balance/shop/hunter_shop.tres lists balance/shop/items/<id>.tres.
## Since WP-32 every item has a few levels (H-15): level = copies of that id already in
## Unit.shop_inventory, price of the next level = cost_for(entry, level) = level_costs[level]
## (fallback round(cost * cost_growth^level) for an item without a table). Selling refunds the
## price of the last level, so buy -> sell stays neutral (docs/economy.README.md §4).

## Used when an entry has no "cost_growth" key.
const DEFAULT_COST_GROWTH := 1.35

static var HUNTER_CATALOG: ShopCatalogDef = load("res://balance/shop/hunter_shop.tres")


## Every Hunter item as the Dictionary shape the UI and Unit use.
static func all_items() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	if HUNTER_CATALOG == null:
		return entries
	for item in HUNTER_CATALOG.items:
		if item != null:
			entries.append(item.to_entry())
	return entries


static func items_for_role(role: int) -> Array[Dictionary]:
	if HUNTER_CATALOG == null or role != HUNTER_CATALOG.role:
		return []
	return all_items()


static func item_by_id(item_id: String) -> Dictionary:
	for entry in all_items():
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


## The items in the inventory in the order they were first bought: one slot each.
static func slot_items(inventory: PackedStringArray) -> PackedStringArray:
	var result: PackedStringArray = []
	for owned in inventory:
		if not result.has(str(owned)):
			result.append(str(owned))
	return result


## Inventory slots of the role (0 = it has no inventory).
static func slots_for_role(role: int) -> int:
	return HUNTER_CATALOG.slots if HUNTER_CATALOG != null and role == HUNTER_CATALOG.role else 0


## True when `item_id` can go into the inventory: it is there already or a slot is free.
static func has_room(inventory: PackedStringArray, item_id: String) -> bool:
	var used := slot_items(inventory)
	return used.has(item_id) or HUNTER_CATALOG == null or used.size() < HUNTER_CATALOG.slots


## Highest level of the item (0 = no limit).
static func max_level_of(entry: Dictionary) -> int:
	return int(entry.get("max_level", 0))


static func is_max_level(entry: Dictionary, level: int) -> bool:
	var top := max_level_of(entry)
	return top > 0 and level >= top


static func cost_growth_of(entry: Dictionary) -> float:
	return float(entry.get("cost_growth", DEFAULT_COST_GROWTH))


## Price of buying the next level when `level` levels are already owned.
static func cost_for(entry: Dictionary, level: int) -> float:
	if entry.is_empty():
		return 0.0
	var table: PackedFloat64Array = entry.get("level_costs", PackedFloat64Array())
	if not table.is_empty():
		return table[clampi(level, 0, table.size() - 1)]
	var base := float(entry.get("cost", 0.0))
	return roundf(base * pow(cost_growth_of(entry), float(maxi(level, 0))))


## Refund for selling one level when `level` levels are owned (before the sale):
## the price paid for the last level, so buy -> sell is neutral.
static func refund_for(entry: Dictionary, level: int) -> float:
	if level <= 0:
		return 0.0
	return cost_for(entry, level - 1)


## Refund for selling the whole item: the prices of all its levels.
static func refund_all(entry: Dictionary, level: int) -> float:
	var total := 0.0
	for owned in range(1, level + 1):
		total += refund_for(entry, owned)
	return total


## The stat bonuses the next level adds when `owned` levels are already there:
## [{stat, value, percent}, ...] (main bonus first).
static func bonuses(entry: Dictionary, owned := 0) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	if entry.is_empty():
		return list
	list.append({
		"stat": int(entry.get("stat", 0)),
		"value": _grown(entry, "value", "value_growth", "percent", owned),
		"percent": bool(entry.get("percent", false)),
	})
	var second := int(entry.get("secondary_stat", -1))
	if second >= 0:
		list.append({
			"stat": second,
			"value": _grown(entry, "secondary_value", "secondary_growth", "secondary_percent", owned),
			"percent": bool(entry.get("secondary_percent", false)),
		})
	return list


static func icon_of(entry: Dictionary) -> Texture2D:
	return StatIcons.icon_large(int(entry.get("stat", 0)))


## Crit Chance and Crit Damage share one picture; the second item wears it in red.
static func icon_tint(entry: Dictionary) -> Color:
	return Color(1.0, 0.45, 0.4) if int(entry.get("stat", -1)) == StatBlock.Stat.CRITICAL_DAMAGE_MULTIPLIER else Color.WHITE


## What `level` levels add together, in the shape of bonuses().
static func total_bonuses(entry: Dictionary, level: int) -> Array[Dictionary]:
	var totals := bonuses(entry)
	for bonus in totals:
		bonus.value = 0.0
	for owned in level:
		var step := bonuses(entry, owned)
		for i in totals.size():
			totals[i].value += step[i].value
	return totals


## The first level adds exactly the value of the .tres; later ones are rounded to readable steps
## (whole percent, half points).
static func _grown(entry: Dictionary, value_key: String, growth_key: String, percent_key: String, owned: int) -> float:
	var first := float(entry.get(value_key, 0.0))
	var growth := float(entry.get(growth_key, 1.0))
	if owned <= 0 or growth == 1.0:
		return first
	var fraction := bool(entry.get(percent_key, false)) or absf(first) < 0.5
	return snappedf(first * pow(growth, owned), 0.01 if fraction else 0.5)


static func display_name(entry: Dictionary) -> String:
	var shown := str(entry.get("name", ""))
	return shown if not shown.is_empty() else str(entry.get("id", "?"))


## "+10% Lifesteal Chance, +3 Lifesteal Amount" — what the next level adds.
static func format_bonus(entry: Dictionary, owned := 0) -> String:
	var parts: PackedStringArray = []
	for bonus in bonuses(entry, owned):
		parts.append(StatIcons.format_bonus(int(bonus.stat), float(bonus.value), bool(bonus.percent)))
	return ", ".join(parts)


## What `level` levels add together ("+30% Damage vs Structures").
static func format_total(entry: Dictionary, level: int) -> String:
	var parts: PackedStringArray = []
	for bonus in total_bonuses(entry, level):
		parts.append(StatIcons.format_bonus(int(bonus.stat), float(bonus.value), bool(bonus.percent)))
	return ", ".join(parts)


## One StatModifier per bonus of the level bought when `owned` levels were already there.
static func make_modifiers(entry: Dictionary, owned := 0) -> Array[StatModifier]:
	var modifiers: Array[StatModifier] = []
	var item_id := str(entry.get("id", ""))
	for bonus in bonuses(entry, owned):
		var modifier := StatModifier.new()
		modifier.stat = int(bonus.stat) as StatBlock.Stat
		modifier.value = float(bonus.value)
		modifier.kind = StatModifier.Kind.PERCENT if bool(bonus.percent) else StatModifier.Kind.FLAT
		if not item_id.is_empty():
			modifier.source = "shop:%s" % item_id
		modifiers.append(modifier)
	return modifiers

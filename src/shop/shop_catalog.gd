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


## The stat bonuses one level adds: [{stat, value, percent}, ...] (main bonus first).
static func bonuses(entry: Dictionary) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	if entry.is_empty():
		return list
	list.append({
		"stat": int(entry.get("stat", 0)),
		"value": float(entry.get("value", 0.0)),
		"percent": bool(entry.get("percent", false)),
	})
	var second := int(entry.get("secondary_stat", -1))
	if second >= 0:
		list.append({
			"stat": second,
			"value": float(entry.get("secondary_value", 0.0)),
			"percent": bool(entry.get("secondary_percent", false)),
		})
	return list


static func display_name(entry: Dictionary) -> String:
	var shown := str(entry.get("name", ""))
	return shown if not shown.is_empty() else str(entry.get("id", "?"))


## "+10% Lifesteal Chance, +3 Lifesteal Amount" — what one level adds.
static func format_bonus(entry: Dictionary) -> String:
	var parts: PackedStringArray = []
	for bonus in bonuses(entry):
		parts.append(StatIcons.format_bonus(int(bonus.stat), float(bonus.value), bool(bonus.percent)))
	return ", ".join(parts)


## What `level` levels add together ("+30% Damage vs Structures").
static func format_total(entry: Dictionary, level: int) -> String:
	var parts: PackedStringArray = []
	for bonus in bonuses(entry):
		parts.append(StatIcons.format_bonus(int(bonus.stat), float(bonus.value) * level, bool(bonus.percent)))
	return ", ".join(parts)


## One StatModifier per bonus of one level.
static func make_modifiers(entry: Dictionary) -> Array[StatModifier]:
	var modifiers: Array[StatModifier] = []
	var item_id := str(entry.get("id", ""))
	for bonus in bonuses(entry):
		var modifier := StatModifier.new()
		modifier.stat = int(bonus.stat) as StatBlock.Stat
		modifier.value = float(bonus.value)
		modifier.kind = StatModifier.Kind.PERCENT if bool(bonus.percent) else StatModifier.Kind.FLAT
		if not item_id.is_empty():
			modifier.source = "shop:%s" % item_id
		modifiers.append(modifier)
	return modifiers

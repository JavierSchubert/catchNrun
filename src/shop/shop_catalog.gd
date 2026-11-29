class_name ShopCatalog
extends RefCounted
## Hunter shop items (Crystal spend -> StatModifier). Runner catalog empty in v1.
## The items are data: balance/shop/hunter_shop.tres lists balance/shop/items/<id>.tres.
## Price scales per owned copy: cost_for(entry, level) = round(cost * cost_growth^level),
## level = copies of that id already in Unit.shop_inventory (docs/economy.README.md §4).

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
	modifier.stat = int(entry.get("stat", 0)) as StatBlock.Stat
	modifier.value = float(entry.get("value", 0.0))
	modifier.kind = StatModifier.Kind.PERCENT if bool(entry.get("percent", false)) \
			else StatModifier.Kind.FLAT
	var item_id := str(entry.get("id", ""))
	if not item_id.is_empty():
		modifier.source = "shop:%s" % item_id
	return modifier

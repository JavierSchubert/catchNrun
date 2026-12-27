class_name ShopItemDef
extends Resource
## One Item Shop item (WP-32 H-15, docs/progression_rework.README.md §3.3): a distinct item with
## a few levels; every level adds a bonus (one or two stats) for its own price. With value_growth
## above 1 each level adds more than the one before, so the last levels are the big ones.
## Balance lives in balance/shop/items/<id>.tres; the catalog in balance/shop/<role>_shop.tres.
## Level = copies of the id in Unit.shop_inventory. Price of the next level = level_costs[level]
## (fallback without a table: round(cost * cost_growth^level), docs/economy.README.md §4).

## Unique id. Stored in Unit.shop_inventory and sent in buy / sell RPCs, so renaming it
## breaks saved inventories. The .tres file carries the same name.
@export var id := ""
@export var display_name := ""
## Main bonus per level. A fraction (0.05 = +5 %) when percent is true, a flat amount otherwise.
@export var stat: StatBlock.Stat = StatBlock.Stat.MAX_HEALTH
@export var value := 0.0
@export var percent := false
## Level L adds value × value_growth^(L - 1), rounded (ShopCatalog.bonuses). 1 = always the same.
@export var value_growth := 1.0
## Optional second bonus per level (-1 = none), e.g. Bloodthirst's lifesteal amount.
@export var secondary_stat := -1
@export var secondary_value := 0.0
@export var secondary_percent := false
@export var secondary_growth := 1.0
## Highest level (0 = no limit, legacy stackable items).
@export var max_level := 3
## Crystals for level 1, 2, 3 … (index = levels already owned).
@export var level_costs: PackedFloat64Array
## Fallback price model when level_costs is empty.
@export var cost := 40.0
@export var cost_growth := 1.35


## The Dictionary shape ShopCatalog hands to the UI and Unit.
func to_entry() -> Dictionary:
	return {
		"id": id,
		"name": display_name,
		"stat": int(stat),
		"value": value,
		"percent": percent,
		"value_growth": value_growth,
		"secondary_stat": secondary_stat,
		"secondary_value": secondary_value,
		"secondary_percent": secondary_percent,
		"secondary_growth": secondary_growth,
		"max_level": max_level,
		"level_costs": level_costs,
		"cost": cost,
		"cost_growth": cost_growth,
	}

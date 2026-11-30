class_name ShopItemDef
extends Resource
## One buyable shop item: Crystals -> one StatModifier per copy.
## Balance lives in balance/shop/items/<id>.tres; the catalog in balance/shop/<role>_shop.tres.
## Price of the next copy = round(cost * cost_growth^owned_copies) (docs/economy.README.md §4).

## Unique id. Stored in Unit.shop_inventory and sent in buy / sell RPCs, so renaming it
## breaks saved inventories. The .tres file carries the same name.
@export var id := ""
@export var stat: StatBlock.Stat = StatBlock.Stat.MAX_HEALTH
## Bonus per copy. A fraction (0.05 = +5 %) when percent is true, a flat amount otherwise.
@export var value := 0.0
@export var percent := false
## Crystals for the first copy.
@export var cost := 40.0
## Price multiplier per copy already owned.
@export var cost_growth := 1.35


## The Dictionary shape ShopCatalog has always handed to the UI and Unit.
func to_entry() -> Dictionary:
	return {
		"id": id,
		"stat": int(stat),
		"value": value,
		"percent": percent,
		"cost": cost,
		"cost_growth": cost_growth,
	}

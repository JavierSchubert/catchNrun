class_name ShopCatalogDef
extends Resource
## The items one role can buy. Edit balance/shop/<role>_shop.tres to add, remove or reorder
## items (the order is the order of the shop buttons).

@export var role: RoleConfig.Role = RoleConfig.Role.HUNTER
@export var items: Array[ShopItemDef] = []
## Different items the inventory holds; each takes one slot, whatever its level.
@export var slots := 6

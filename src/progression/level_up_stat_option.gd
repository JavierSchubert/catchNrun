class_name LevelUpStatOption
extends Resource
## One stat a Hunter level-up card can offer, with its Basic-rarity reward range.
## Higher rarities multiply the range by LevelUpRarity.value_multiplier.

@export var stat: StatBlock.Stat = StatBlock.Stat.MAX_HEALTH
@export var min_value := 0.0
@export var max_value := 0.0
## true: the value is a fraction of the base (0.04 = +4 %); false: a flat amount.
@export var percent := false

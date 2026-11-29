class_name HunterLevelUpConfig
extends Resource
## Hunter level-up card balance. Edit balance/progression/hunter_level_up.tres.
## Read by HunterUpgradeProgression.

## Cards offered per level-up (never more than stat_options.size()).
@export var choice_count := 3
## Stats that can appear on a card. Each card shows a different stat.
@export var stat_options: Array[LevelUpStatOption] = []
## Exactly one entry per HunterUpgradeProgression.Rarity, in that order
## (Basic, Advanced, Rare, Legendary).
@export var rarities: Array[LevelUpRarity] = []

class_name LevelUpRarity
extends Resource
## One rarity tier of the Hunter level-up cards.
## Roll weight = weight + weight_per_luck * luck (luck is clamped to 0..1).

@export var display_name := ""
@export var color := Color.WHITE ## Card border / glow colour.
@export var value_multiplier := 1.0 ## Scales every LevelUpStatOption range.
@export var weight := 1.0
@export var weight_per_luck := 0.0

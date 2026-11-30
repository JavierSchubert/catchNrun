class_name CombatConfig
extends Resource
## Match-wide combat balance. Edit balance/rules/combat.tres to change values.
## Read by CombatDamage; falls back to the defaults below if the .tres cannot be loaded.

## Diminishing-returns defense constant K: damage = raw * K / (K + defense).
## With K = 100: 100 defense = -50 %, 300 defense = -75 %, never 0 (docs/stats.README.md).
## Negative defense is clamped to 0 (no damage amplification).
@export var defense_constant := 100.0

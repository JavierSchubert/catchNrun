class_name XpCurveConfig
extends Resource
## Hunter XP curve. Edit balance/progression/xp_curve.tres.
## Level N -> N+1 needs base_xp * growth^(N-1) XP, unless xp_per_level has an entry for
## level N (entry [0] = XP to go from level 1 to 2). The Hunter earns 1 XP per point of
## damage applied.

@export var xp_per_level: PackedFloat64Array
@export var base_xp := 100.0
@export var growth := 1.35

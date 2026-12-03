class_name XpCurveConfig
extends Resource
## Hunter XP curve. Edit balance/progression/xp_curve.tres.
## Level N -> N+1 needs base_xp * growth^(N-1) XP, unless xp_per_level has an entry for
## level N (entry [0] = XP to go from level 1 to 2). The Hunter stops at max_level.
## XP comes from damage the Hunter applies: hunting Runners pays more than farming structures
## (docs/progression_rework.README.md H-2), so farming Walls cannot level him to the maximum
## within minutes.

@export var xp_per_level: PackedFloat64Array
@export var base_xp := 100.0
@export var growth := 1.35
@export var max_level := 18
## XP per point of damage applied to a Runner (or any unit).
@export var xp_per_damage_unit := 1.0
## XP per point of damage applied to a structure.
@export var xp_per_damage_structure := 1.0

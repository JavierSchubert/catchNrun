class_name RoleConfig
extends Resource
## Placeholder configuration for one role. Lives next to the unit it configures.

enum Role { HUNTER, RUNNER }

@export var role: Role = Role.RUNNER
@export var display_name := ""
@export var color := Color.WHITE ## Tint of the placeholder icon.
@export var base_stats: StatBlock
@export var move_speed := 220.0 ## Used only when base_stats is empty. Pixels per second.
@export var attack_range := 64.0 ## Distance at which a melee swing can start.
## Collision radius in px (WP-38 base door): a Runner (22) fits through a one-cell (64 px) gap
## in a Wall row, the Hunter (40) does not. The height of name and health bar follows
## body_radius / 16 (the reference size of unit.tscn).
@export var body_radius := 16.0
@export var model_size := 1.0 ## Size of the 3D model compared to others of this role.
@export var acquisition_range := 900.0 ## Distance for automatic target acquisition.
@export var attack_interval := 0.8 ## Seconds between melee swings.
## Radius (pixels) of the circle this unit reveals for its team (docs/vision.README.md).
## Runner 450, Hunter 500 in the shipped configs.
@export var vision_range := 450.0
## Seconds out of combat (no damage taken AND none dealt) before HEALTH_REGENERATION ticks. 0 = regenerate always
## (while the regen stat is > 0). Uses real seconds, not physics ticks — same as wall
## shield_recharge_delay. Hunter default 3s: longer than a Tower shot (~1/s) so regen
## never ticks under fire, short enough to recover after disengaging.
@export var regen_delay_after_damage := 0.0
## Regeneration is multiplied by this inside the Item Shop sanctuary while out of combat
## (WP-39, docs/stats.README.md). 1 = no bonus (Runners); Hunter 10.
@export var sanctuary_regen_multiplier := 1.0

## Pixels per second of a jump up or down a cliff. 0 = the unit cannot climb and needs the ramps
## (Hunter); a Runner jumps wherever that is the shorter way (docs/controls.README.md §4.1).
@export var cliff_jump_speed := 0.0
## Seconds from one cliff jump to the next.
@export var cliff_jump_cooldown := 8.0

@export_group("Growth per level")
## Added to the base stats for every level above 1 (Hunter, WP-32 H-4). Runners stay level 1,
## so these do nothing for them. Fixed growth instead of random level-up cards.
@export var health_per_level := 0.0
@export var melee_damage_per_level := 0.0
@export var regen_per_level := 0.0
@export_group("")

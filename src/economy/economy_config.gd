class_name EconomyConfig
extends Resource
## Match-wide Crystal economy balance. Edit balance/rules/economy.tres to change values.
## Per-building cost/HP/build-time scaling lives in BuildingDef instead (docs/economy.README.md §5).

## Crystals a Runner starts a match with (pays the opening Mine / Wall build-up).
@export var runner_starting_crystals := 200.0
## Crystals the Hunter starts a match with: he earns his income by dealing damage.
@export var hunter_starting_crystals := 0.0


## Starting Crystals for a role (RoleConfig.Role): the Hunter's value, every other role a Runner's.
func starting_crystals_for(role: int) -> float:
	return hunter_starting_crystals if role == RoleConfig.Role.HUNTER else runner_starting_crystals

## Crystals the Hunter earns per point of damage actually applied to a target.
## 1.0 means a 22.5-damage swing pays 22.5 Crystals (docs/economy.README.md §3.1). The default is
## the real rate: the editor leaves values that equal the default out of the .tres.
## The conversion lives in GameManager.award_damage_crystals(), never at the combat call site.
@export var hunter_crystals_per_damage := 1.0
## Share of the Hunter's Crystals (damage and structure bounty) a Catcher gets for the same hit.
@export_range(0.0, 1.0, 0.05) var catcher_income_share := 0.5

## Minerals (docs/economy.README.md §2.3): what a Runner digs out of the deposits in the lowland
## once "mineral_mining" is researched (balance/research/mineral_mining.tres holds the yield).
@export var runner_starting_minerals := 0.0
## Seconds of standing still for one load of Minerals.
@export var mineral_dig_seconds := 4.0
## Minerals in a fresh deposit.
@export var mineral_deposit_size := 1000.0
## Deposits on the map at the same time; the other places wait their turn.
@export var mineral_deposit_count := 4
## Seconds after a deposit ran dry until another one appears elsewhere.
@export var mineral_respawn_seconds := 45.0

## Structure bounty (WP-32 H-22): when the Hunter destroys a structure he gets
## hunter_structure_bounty_base + hunter_structure_bounty_share x the Crystals invested in it
## (every level, plus a running upgrade). Paid once per structure, in
## GameManager.award_structure_bounty(); repair / heal / shields only delay it. The base makes
## early kills count too (a Lv 1 Wall cost only 8).
@export_range(0.0, 1.0, 0.01) var hunter_structure_bounty_share := 0.3
@export var hunter_structure_bounty_base := 15.0
## Seconds after the Hunter's last hit during which the owner's own demolish still pays the
## Hunter his bounty, so demolishing a dying structure never denies it.
@export var bounty_deny_window := 10.0

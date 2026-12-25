class_name BuildingRequirement
extends Resource
## "From level N on, this structure needs that building": one line of
## BuildingDef.upgrade_requirements (docs/construction.README.md §3.1). The building must belong to
## the same player and be finished; losing it blocks further upgrades, never the levels reached.

## Gates the upgrade into this level and every later one.
@export var from_level := 2
## The building the player must own.
@export var needs: BuildingDef.Kind = BuildingDef.Kind.RESEARCH_CENTER
## Lowest level that building must have.
@export var needs_level := 1


## "Research Center Lv 2"
func label() -> String:
	var def := ConstructionManager.def_for(BuildingIcons.key_for_kind(needs))
	var building_name := def.display_name if def != null else "?"
	return building_name if needs_level <= 1 else "%s Lv %d" % [building_name, needs_level]

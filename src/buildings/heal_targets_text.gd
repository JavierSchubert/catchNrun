class_name HealTargetsText
extends RefCounted
## Shared Heal Tower radius / target-count text for the BuildingPanel and the SelectionPanel.


## "220 · 1 target" / "220 · 2 targets".
static func radius_and_targets(building: Building) -> String:
	if building == null or building.def == null:
		return "—"
	var count := building.heal_target_count()
	return "%s · %d target%s" % [
		StatIcons.short_number(building.def.heal_radius), count, "" if count == 1 else "s"
	]


## "Heal radius · heals the nearest damaged own structure in range per pulse · RMB to focus".
## One target per pulse since WP-33 (R-4); a level adds +15 % heal instead.
static func tooltip(building: Building) -> String:
	if building == null or building.def == null:
		return "Heal radius"
	var text := "Heal radius · heals ONE damaged own structure in range per pulse (the nearest)"
	var focus := building.heal_focus()
	if focus != null:
		text += " · focus: the marked structure first (RMB the ground to reset)"
	else:
		text += " · right-click an own structure in range to heal it first"
	return text

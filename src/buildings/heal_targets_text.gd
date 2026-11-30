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


## "Heal radius · heals the nearest damaged structure … (2 from Lv 10) · RMB to focus".
static func tooltip(building: Building) -> String:
	if building == null or building.def == null:
		return "Heal radius"
	var count := building.heal_target_count()
	var text := "Heal radius · heals the %d nearest damaged own structure%s in range per pulse" % [
		count, "" if count == 1 else "s"
	]
	var next_level := building.def.next_heal_target_level(building.level)
	if next_level > 0:
		text += " (%d from Lv %d)" % [count + 1, next_level]
	var focus := building.heal_focus()
	if focus != null:
		text += " · focus: the marked structure first (RMB the ground to reset)"
	else:
		text += " · right-click an own structure in range to heal it first"
	return text

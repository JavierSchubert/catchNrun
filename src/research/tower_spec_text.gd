extends RefCounted
## Display text for a Tower's specialization (WP-27 U-5): what the chosen spec does right now,
## with the owner's research level and value, for the selection panel stat row and the building
## panel. Mirrors HealTargetsText. Presentation only; the numbers come from
## balance/research/tower_*.tres through ResearchPanel.effect_parts, the same lines the
## research dock shows.
##
## No class_name on purpose: callers preload this script (no global class cache dependency).


## "Frost -20 % speed" for `tower`'s spec at its owner's research level; "No spec" without one.
static func stat_line(tower: Building) -> String:
	if tower == null or tower.tower_spec < 0:
		return "No spec"
	var spec_name := BuildingPanel.spec_name(tower.tower_spec)
	var level := TowerSpecialization.level_for(tower.tower_spec, tower.owner_peer_id)
	var def := TowerSpecialization.def_for(tower.tower_spec)
	if def == null or level <= 0:
		return spec_name
	return "%s %s" % [spec_name, ResearchPanel.effect_text(def, level)]


## Icon stat of the spec's research (falls back to magic damage without a spec).
static func icon_stat(tower: Building) -> StatBlock.Stat:
	var def := TowerSpecialization.def_for(tower.tower_spec) if tower != null and tower.tower_spec >= 0 else null
	return def.icon_stat if def != null else StatBlock.Stat.MAGIC_DAMAGE


## Full explanation with level, value and duration ("Frost Lv 2: each hit slows …").
static func tooltip(tower: Building) -> String:
	if tower == null or tower.tower_spec < 0:
		return "Specialization (Research Center, chosen once)"
	var spec := tower.tower_spec
	var spec_name := BuildingPanel.spec_name(spec)
	var level := TowerSpecialization.level_for(spec, tower.owner_peer_id)
	var def := TowerSpecialization.def_for(spec)
	if def == null or level <= 0:
		return "%s — not researched" % spec_name
	var pct := StatIcons.short_number(def.value(level) * 100.0)
	var effect := ""
	match spec:
		BuildingDef.TowerSpec.FOCUS:
			effect = "damage +%s %% per second on the same Hunter, up to +%s %%; resets on a new target" % [
				StatIcons.short_number(def.secondary(level) * 100.0), pct,
			]
		BuildingDef.TowerSpec.FROST:
			effect = "each hit slows the Hunter's movement and attacks by %s %% for %s s" % [
				pct, StatIcons.short_number(def.duration),
			]
		BuildingDef.TowerSpec.WOUND:
			effect = "each hit cuts the Hunter's regeneration and lifesteal chance by %s %% for %s s" % [
				pct, StatIcons.short_number(def.duration),
			]
		BuildingDef.TowerSpec.WARDEN:
			effect = "attack range +%s %% (already in the range stat)" % pct
	var lines := PackedStringArray(["%s Lv %d / %d: %s" % [spec_name, level, def.max_level, effect]])
	if level < def.max_level:
		lines.append("Next research level: %s" % ResearchPanel.effect_text(def, level + 1))
	lines.append("Chosen once, never switched; the strength follows your research level.")
	return "\n".join(lines)

class_name ResearchCatalog
extends RefCounted
## Every research the Research Center offers, in button order (hotkeys 1 … n), and the rules
## that decide whether a player may start one (WP-27, docs/research.README.md).
## Research levels are per player and live in GameManager.players[peer]["research"].

const TOWER_FOCUS := "tower_focus"
const TOWER_FROST := "tower_frost"
const TOWER_WOUND := "tower_wound"
const TOWER_WARDEN := "tower_warden"
const WALL_SHIELD := "wall_shield"
const HEAL_EMERGENCY := "heal_emergency"
const HEAL_SHIELD := "heal_shield"
const REPAIR_EFFICIENCY := "repair_efficiency"
const TOUGHNESS := "toughness"
const FIRST_AID := "first_aid"
const LIGHT_FEET := "light_feet"
const DODGE_ROLL := "dodge_roll"
const MINERAL_MINING := "mineral_mining"
const CRYSTAL_EXTRACTORS := "crystal_extractors"
const MINERAL_COLLECTORS := "mineral_collectors"

## The 12 research of Lastenheft §5.2 and the economy research (Mineral Mining, Crystal Extractors, Mineral Collectors), grouped by tab (ResearchDef.tab: Tower, Base, Character),
## tier 1 first inside each tab, so the cheap answers to an early Hunter come first.
const DEFS: Array[ResearchDef] = [
	preload("res://balance/research/tower_focus.tres"),
	preload("res://balance/research/tower_frost.tres"),
	preload("res://balance/research/tower_wound.tres"),
	preload("res://balance/research/tower_warden.tres"),
	preload("res://balance/research/repair_efficiency.tres"),
	preload("res://balance/research/mineral_mining.tres"),
	preload("res://balance/research/wall_shield.tres"),
	preload("res://balance/research/crystal_extractors.tres"),
	preload("res://balance/research/heal_emergency.tres"),
	preload("res://balance/research/heal_shield.tres"),
	preload("res://balance/research/mineral_collectors.tres"),
	preload("res://balance/research/toughness.tres"),
	preload("res://balance/research/first_aid.tres"),
	preload("res://balance/research/light_feet.tres"),
	preload("res://balance/research/dodge_roll.tres"),
]

## Research id behind each BuildingDef.TowerSpec, indexed by the spec value.
const SPEC_RESEARCH := [TOWER_FOCUS, TOWER_FROST, TOWER_WOUND, TOWER_WARDEN]

## Why a research cannot be started right now (Status.OK = it can).
enum Status { OK, UNKNOWN, MAXED, NEEDS_TIER, NEEDS_REQUIREMENT, BUSY, NOT_READY, NEEDS_TOTAL }


static func all() -> Array[ResearchDef]:
	return DEFS


## The research of one panel tab, in DEFS order.
static func in_tab(tab: ResearchDef.Tab) -> Array[ResearchDef]:
	var list: Array[ResearchDef] = []
	for def in DEFS:
		if def.tab == tab:
			list.append(def)
	return list


static func get_def(research_id: String) -> ResearchDef:
	for def in DEFS:
		if def.id == research_id:
			return def
	return null


static func index_of(research_id: String) -> int:
	for i in DEFS.size():
		if DEFS[i].id == research_id:
			return i
	return -1


## Research id that unlocks `spec` (BuildingDef.TowerSpec), or "" for an invalid spec.
static func research_for_spec(spec: int) -> String:
	if spec < 0 or spec >= SPEC_RESEARCH.size():
		return ""
	return SPEC_RESEARCH[spec]


## Research level of `peer_id`, read from a roster entry's "research" dictionary.
static func level_in(entry: Dictionary, research_id: String) -> int:
	var research: Variant = entry.get("research", {})
	if research is Dictionary:
		return int((research as Dictionary).get(research_id, 0))
	return 0


## All finished research levels of a player together.
static func total_levels(levels: Dictionary) -> int:
	var total := 0
	for level: int in levels.values():
		total += level
	return total


## Pure rule check used by the host (ConstructionManager) and the panel alike.
##   levels       research id -> level of the player
##   center_level the Research Center's level (gates the tier)
##   busy         the center is already researching or still under construction
static func start_status(research_id: String, levels: Dictionary, center_level: int, busy: bool) -> Status:
	var def := get_def(research_id)
	if def == null:
		return Status.UNKNOWN
	var current := int(levels.get(research_id, 0))
	if current >= def.max_level:
		return Status.MAXED
	if def.tier_for_level(current + 1) > center_level:
		return Status.NEEDS_TIER
	if not def.requires.is_empty() and int(levels.get(def.requires, 0)) < 1:
		return Status.NEEDS_REQUIREMENT
	if total_levels(levels) < def.requires_total:
		return Status.NEEDS_TOTAL
	if busy:
		return Status.BUSY
	return Status.OK


## Short reason for a locked research button ("" when it can be started).
## `level` is the research level that would be started (tiers may rise with it).
static func status_text(research_id: String, status: Status, level := 1) -> String:
	var def := get_def(research_id)
	match status:
		Status.MAXED:
			return "Max level"
		Status.NEEDS_TIER:
			return "Needs Research Center Lv %d" % (def.tier_for_level(level) if def != null else 1)
		Status.NEEDS_REQUIREMENT:
			var required := get_def(def.requires) if def != null else null
			return "Needs research: %s" % (required.display_name if required != null else "?")
		Status.NEEDS_TOTAL:
			return "Needs %d finished research levels first" % (def.requires_total if def != null else 0)
		Status.BUSY:
			return "Another research is running"
		Status.NOT_READY:
			return "Research Center is still being built"
		Status.UNKNOWN:
			return "Unknown research"
	return ""

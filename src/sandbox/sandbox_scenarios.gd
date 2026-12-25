class_name SandboxScenarios
extends RefCounted
## Catalog of the start-menu sandbox scenarios (docs/sandbox.README.md).
##
## A scenario is pure data: it only says how GameManager.prepare_sandbox() sets up the roster
## (Crystals, head start, which of the two characters the player steers) and whether the match
## scene adds a training-dummy field. No scenario owns gameplay rules — match flow, economy and
## combat stay exactly as in a real match, which is the point: what you measure in the sandbox
## has to be what a match does.
##
## Deliberately free of GameManager / autoload references so it stays a plain data table that
## tests can read headless. The match phase follows from `prepares`: a scenario that prepares
## opens in RUNNER_PREPARATION, every other one in HUNTER_ACTIVE.
##
## Adding one: append a Dictionary to DEFS with the same keys. Everything else (lobby picker,
## in-match switcher, --sandbox-scenario=ID) is driven by this list.

## Scenario ids. Stored in GameManager.sandbox_scenario, accepted by --sandbox-scenario.
const FREE := "free"
const HUNTER_DUMMY := "hunter_dummy"
const EARLY_GAME := "early_game"

## "Both characters are rich": every build, upgrade and shop level can be tried at once.
const TEST_CRYSTALS := 1000000.0
const TEST_MINERALS := 10000.0
## A `crystals` / `head_start` of MATCH_VALUE means "take the real balance value".
const MATCH_VALUE := -1.0

## active:    which character the player starts on (RoleConfig.Role).
## prepares:  true = open in the Runner preparation phase, false = Hunter phase already open.
## head_start: Runner preparation seconds, or MATCH_VALUE for balance/rules/match.tres.
## crystals:  Crystals both characters start with, or MATCH_VALUE for each role's value in
##            balance/rules/economy.tres (Runner / Hunter starting Crystals).
## dummies:   training dummies placed around the Hunter spawn (0 = none).
const DEFS: Array[Dictionary] = [
	{
		"id": FREE,
		"title": "Free play",
		"summary": "Both characters, Hunter phase already open, the match's starting Crystals (adjustable in the sandbox panel). Switch sides at any time.",
		"active": RoleConfig.Role.RUNNER,
		"prepares": false,
		"head_start": 0.0,
		"crystals": MATCH_VALUE,
		"dummies": 0,
	},
	{
		"id": HUNTER_DUMMY,
		"title": "Hunter training ground",
		"summary": "Play the Hunter against training dummies that take damage and reset. Try skills, items and levels with a live DPS readout.",
		"active": RoleConfig.Role.HUNTER,
		"prepares": false,
		"head_start": 0.0,
		"crystals": TEST_CRYSTALS,
		"dummies": 3,
	},
	{
		"id": EARLY_GAME,
		"title": "Early game",
		"summary": "A real match opening: the Runner's starting Crystals and the full preparation timer. The Hunter spawns when it runs out.",
		"active": RoleConfig.Role.RUNNER,
		"prepares": true,
		"head_start": MATCH_VALUE,
		"crystals": MATCH_VALUE,
		"dummies": 0,
	},
]


static func default_id() -> String:
	return FREE


static func ids() -> PackedStringArray:
	var result := PackedStringArray()
	for entry in DEFS:
		result.append(str(entry["id"]))
	return result


static func has(scenario_id: String) -> bool:
	return ids().has(scenario_id)


## The scenario definition; the default one for an unknown id (never empty).
static func get_def(scenario_id: String) -> Dictionary:
	for entry in DEFS:
		if str(entry["id"]) == scenario_id:
			return entry
	for entry in DEFS:
		if str(entry["id"]) == default_id():
			return entry
	return DEFS[0]


## `scenario_id` itself when it exists, otherwise the default id.
static func sanitize(scenario_id: String) -> String:
	return str(get_def(scenario_id)["id"])


static func title_of(scenario_id: String) -> String:
	return str(get_def(scenario_id).get("title", scenario_id))


static func summary_of(scenario_id: String) -> String:
	return str(get_def(scenario_id).get("summary", ""))


## Which character the player steers at the start (RoleConfig.Role).
static func active_role(scenario_id: String) -> int:
	return int(get_def(scenario_id).get("active", RoleConfig.Role.RUNNER))


## True = the sandbox opens in the Runner preparation phase (the Hunter is not on the map yet).
static func prepares(scenario_id: String) -> bool:
	return bool(get_def(scenario_id).get("prepares", false))


static func dummy_count(scenario_id: String) -> int:
	return maxi(int(get_def(scenario_id).get("dummies", 0)), 0)


## True when the scenario starts each character with its role's match value
## (EconomyConfig.runner_starting_crystals / hunter_starting_crystals).
static func uses_match_crystals(scenario_id: String) -> bool:
	return float(get_def(scenario_id).get("crystals", TEST_CRYSTALS)) < 0.0


## Crystals one sandbox character starts with. `match_starting` is that character's
## EconomyConfig.starting_crystals_for(role), used when the scenario asks for MATCH_VALUE.
static func crystals_for(scenario_id: String, match_starting: float) -> float:
	var value := float(get_def(scenario_id).get("crystals", TEST_CRYSTALS))
	return match_starting if value < 0.0 else value


## Minerals the Runner starts with: plenty where the Crystals are plenty too.
static func minerals_for(scenario_id: String, match_starting: float) -> float:
	return match_starting if uses_match_crystals(scenario_id) else TEST_MINERALS


## Runner preparation seconds. `match_head_start` is MatchConfig.runner_head_start_duration,
## used when the scenario asks for MATCH_VALUE. Always 0 for a scenario that does not prepare.
static func head_start_for(scenario_id: String, match_head_start: float) -> float:
	if not prepares(scenario_id):
		return 0.0
	var value := float(get_def(scenario_id).get("head_start", 0.0))
	return match_head_start if value < 0.0 else value

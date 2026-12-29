class_name ResearchLab
extends RefCounted
## The research a Research Center runs (WP-27, docs/research.README.md, Lastenheft F-2 … F-5).
## One lab per Research Center building (Building creates it in _ready); one research at a
## time. Host-authoritative: start / tick / finish / cancel run on the host only; the running
## research (id, seconds left, total) lives on the building and is replicated through
## building.tscn, so every peer can show its progress. Finished levels live in the PLAYER entry
## (GameManager.set_research_level), so they survive the center's destruction.
##
## Requests reach the lab through ConstructionManager (request_start_research /
## request_cancel_research); the building calls server_tick() and server_on_removed().

var center: Building


func _init(p_center: Building) -> void:
	center = p_center


func owner_id() -> int:
	return center.owner_peer_id if center != null else -1


func is_running() -> bool:
	return center != null and not center.research_id.is_empty()


## Research levels of the center's owner ({id -> level}).
func levels() -> Dictionary:
	return GameManager.research_levels(owner_id())


## Level the next research of `research_id` reaches (current + 1).
static func next_level(levels: Dictionary, research_id: String) -> int:
	return int(levels.get(research_id, 0)) + 1


## Crystals the next level of `research_id` costs for this center's owner.
func cost_of_next(research_id: String) -> float:
	var def := ResearchCatalog.get_def(research_id)
	return def.cost_for_level(next_level(levels(), research_id)) if def != null else 0.0


## Seconds the next level of `research_id` takes (0 with the sandbox "Instant build" switch).
func seconds_of_next(research_id: String) -> float:
	var def := ResearchCatalog.get_def(research_id)
	if def == null or GameManager.debug_instant_build:
		return 0.0
	return def.seconds_for_level(next_level(levels(), research_id))


## Whether `research_id` can be started here now. An unfinished center is NOT_READY; the tier
## gate uses the center's current level (an upgrade counts once it is finished).
func start_status(research_id: String) -> ResearchCatalog.Status:
	if ResearchCatalog.get_def(research_id) == null:
		return ResearchCatalog.Status.UNKNOWN
	if center == null or center.def == null or not center.is_attackable() \
			or center.state == Building.State.UNDER_CONSTRUCTION:
		return ResearchCatalog.Status.NOT_READY
	return ResearchCatalog.start_status(research_id, levels(), center.level, is_running())


## 0 … 1 progress of the running research (replicated values: works on every peer).
func progress() -> float:
	if not is_running():
		return 0.0
	if center.research_total <= 0.0:
		return 1.0
	return clampf(1.0 - center.research_left / center.research_total, 0.0, 1.0)


## Host-only. Starts the next level of `research_id`: checks the rules, charges its cost.
## Returns true when the research runs.
func server_start(research_id: String) -> bool:
	if not _is_server() or start_status(research_id) != ResearchCatalog.Status.OK:
		return false
	var cost := cost_of_next(research_id)
	if not GameManager.try_spend_crystals(owner_id(), cost):
		return false
	var seconds := seconds_of_next(research_id)
	center.research_id = research_id
	center.research_total = seconds
	center.research_left = seconds
	GameLog.info("RESEARCH", "peer %d started %s Lv %d (%d Crystals, %.0f s)" % [
		owner_id(), research_id, next_level(levels(), research_id), int(cost), seconds,
	])
	return true


## Host-only, from Building.server_tick (IDLE and UPGRADING: an upgrade does not pause it).
func server_tick(delta: float) -> void:
	if not is_running() or not _is_server():
		return
	center.research_left = maxf(center.research_left - delta, 0.0)
	if center.research_left <= 0.0:
		_finish()


## Host-only. The owner cancels the running research: refunds research_cancel_refund of the
## price it paid. Returns the refund (0 when nothing runs).
func server_cancel() -> float:
	if not is_running() or not _is_server():
		return 0.0
	var research_id := center.research_id
	var share := center.def.research_cancel_refund if center.def != null else 0.0
	var refund := roundf(cost_of_next(research_id) * share)
	_clear()
	if refund > 0.0:
		GameManager.grant_crystals(owner_id(), refund, false)
	GameLog.info("RESEARCH", "peer %d cancelled %s (refund %d)" % [owner_id(), research_id, int(refund)])
	return refund


## Host-only. The center is destroyed or demolished: a running research is cancelled with the
## same refund. Finished research is never lost (it lives in the player entry).
func server_on_removed() -> float:
	return server_cancel()


func _finish() -> void:
	var research_id := center.research_id
	var level := next_level(levels(), research_id)
	_clear()
	GameManager.set_research_level(owner_id(), research_id, level)
	GameLog.info("RESEARCH", "peer %d finished %s Lv %d" % [owner_id(), research_id, level])


func _clear() -> void:
	center.research_id = ""
	center.research_left = 0.0
	center.research_total = 0.0


func _is_server() -> bool:
	return center != null and center.is_inside_tree() and center.multiplayer != null \
		and center.multiplayer.is_server()

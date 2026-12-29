class_name MatchFeedback
extends Node
## Sounds and warnings of a match for the local player: combat, building, the alarm when the own
## base is attacked, the heartbeat when the Hunter is close, the horn when he arrives.
##
## It only watches what is replicated anyway (health, levels, states) and sends nothing. What the
## player cannot see through the fog stays silent, except the heartbeat, which is meant as a
## warning (MatchConfig.heartbeat_range).

## A warning for the player. `place` = Vector2.INF: nowhere in particular.
signal warned(message: String, place: Vector2, danger: bool)
## An own structure is being hit there (minimap ping).
signal pinged(place: Vector2)

const WATCH_SECONDS := 0.1
## The alarm sounds again when the base was left alone this long, or for a place further away
## than ALARM_DISTANCE from the last one.
const ALARM_QUIET_SECONDS := 10.0
const ALARM_DISTANCE := 700.0
## A structure that vanishes this soon after a hit was destroyed, not demolished by its owner.
const DESTROYED_SECONDS := 1.5
const PING_SECONDS := 2.0
const TICK_FROM := 5
## Seconds between two heartbeats: next to the Hunter, and at the edge of heartbeat_range.
const HEARTBEAT_NEAR := 0.5
const HEARTBEAT_FAR := 1.5

var _wait := 0.0
var _clock := 0.0
## instance id -> last seen values of a structure / unit (see _watch_buildings, _watch_units).
var _buildings := {}
var _units := {}
var _alive_runners := {}
var _last_attack := -INF
var _last_attack_place := Vector2.INF
var _last_ping := -INF
var _heartbeat_wait := 0.0
var _shown_second := -1


func _ready() -> void:
	name = "MatchFeedback"
	GameManager.phase_changed.connect(_on_phase_changed)
	GameManager.match_finished.connect(_on_match_finished)
	GameManager.players_changed.connect(_watch_roster)
	GameManager.bounty_paid.connect(func(peer_id: int, _amount: float) -> void:
		if peer_id == GameManager.local_peer_id():
			SoundManager.play_sound(SoundManager.Sound.COIN_DROP)
	)
	_watch_roster()


func _process(delta: float) -> void:
	_clock += delta
	_tick_countdown()
	_tick_heartbeat(delta)
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = WATCH_SECONDS
	_watch_units()
	_watch_buildings()


## --- Match flow -------------------------------------------------------------------------

func _tick_countdown() -> void:
	if GameManager.phase != GameManager.Phase.RUNNER_PREPARATION:
		return
	var second := ceili(GameManager.time_left)
	if second != _shown_second and second > 0 and second <= TICK_FROM:
		SoundManager.play_sound(SoundManager.Sound.TICK, 0.0)
	_shown_second = second


func _on_phase_changed(phase: GameManager.Phase) -> void:
	if phase != GameManager.Phase.HUNTER_ACTIVE:
		return
	SoundManager.play_sound(SoundManager.Sound.HUNTER_HORN, 0.0)
	if _local_role() == RoleConfig.Role.RUNNER:
		warned.emit("The Hunter is here", Vector2.INF, true)


func _on_match_finished(_winner: String) -> void:
	var lost: bool = bool(GameManager.last_result.get("playing", false)) \
		and not bool(GameManager.last_result.get("won", false))
	SoundManager.play_sound(SoundManager.Sound.DEFEAT if lost else SoundManager.Sound.VICTORY, 0.0)


## Tells everybody when a Runner falls (the host's player_eliminated never reaches the clients).
func _watch_roster() -> void:
	for peer_id: int in GameManager.players:
		var entry: Dictionary = GameManager.players[peer_id]
		if bool(entry.get("catcher", false)) and _alive_runners.has(peer_id):
			_alive_runners.erase(peer_id)
			_announce_catcher(peer_id, str(entry.get("name", "A Runner")))
		if int(entry.get("role", RoleConfig.Role.RUNNER)) != RoleConfig.Role.RUNNER:
			continue
		var alive := not GameManager.is_eliminated(peer_id)
		if bool(_alive_runners.get(peer_id, false)) and not alive and peer_id != GameManager.local_peer_id():
			warned.emit("%s was caught" % str(entry.get("name", "A Runner")), Vector2.INF,
				_local_role() == RoleConfig.Role.RUNNER)
		_alive_runners[peer_id] = alive


func _announce_catcher(peer_id: int, who: String) -> void:
	if peer_id == GameManager.local_peer_id():
		SoundManager.play_sound(SoundManager.Sound.HUNTER_HORN, 0.0)
		warned.emit("You are a Catcher now", Vector2.INF, false)
	else:
		warned.emit("%s is a Catcher now" % who, Vector2.INF, _local_role() == RoleConfig.Role.RUNNER)


## --- Heartbeat --------------------------------------------------------------------------

## Seconds between two beats at this distance; INF = too far away, silent.
static func heartbeat_interval(distance: float, reach: float) -> float:
	if reach <= 0.0 or distance >= reach:
		return INF
	return lerpf(HEARTBEAT_NEAR, HEARTBEAT_FAR, clampf(distance / reach, 0.0, 1.0))


func _tick_heartbeat(delta: float) -> void:
	_heartbeat_wait -= delta
	if _heartbeat_wait > 0.0:
		return
	_heartbeat_wait = WATCH_SECONDS
	var own := SelectionQueries.unit_for_peer(get_tree(), GameManager.local_peer_id())
	if own == null or own.role() != RoleConfig.Role.RUNNER or GameManager.phase != GameManager.Phase.HUNTER_ACTIVE:
		return
	var nearest := INF
	for node in get_tree().get_nodes_in_group("units"):
		var unit := node as Unit
		if unit != null and unit.role() == RoleConfig.Role.HUNTER and unit.is_alive():
			nearest = minf(nearest, unit.global_position.distance_to(own.global_position))
	var reach := GameManager.config.heartbeat_range
	var interval := heartbeat_interval(nearest, reach)
	if interval == INF:
		return
	_heartbeat_wait = interval
	SoundManager.play_sound(SoundManager.Sound.HEARTBEAT, 0.0, lerpf(0.0, -10.0, nearest / reach))


## --- Units ------------------------------------------------------------------------------

func _watch_units() -> void:
	var local_id := GameManager.local_peer_id()
	for node in get_tree().get_nodes_in_group("units"):
		var unit := node as Unit
		if unit == null:
			continue
		var id := unit.get_instance_id()
		var active := _active_slots(unit)
		if not _units.has(id):
			unit.swung.connect(_on_swung.bind(unit))
			unit.jumped.connect(_on_jumped.bind(unit))
			unit.tree_exited.connect(func() -> void: _units.erase(id))
			_units[id] = {"health": unit.health.current, "level": unit.level, "active": active}
			continue
		var before: Dictionary = _units[id]
		var own := unit.peer_id == local_id
		if unit.health.current < float(before.health) - 0.01 and _audible(unit):
			if own and unit.role() == RoleConfig.Role.RUNNER:
				SoundManager.play_sound(SoundManager.Sound.RUNNER_HURT)
			else:
				SoundManager.play_sound_at(SoundManager.Sound.ENEMY_HIT, unit.global_position)
		if own and unit.level > int(before.level):
			SoundManager.play_sound(SoundManager.Sound.LEVEL_UP, 0.0)
		if active & ~int(before.active) != 0 and _audible(unit):
			SoundManager.play_sound_at(SoundManager.Sound.SKILL_CAST, unit.global_position)
		_units[id] = {"health": unit.health.current, "level": unit.level, "active": active}


## Bit per skill slot whose effect runs.
static func _active_slots(unit: Unit) -> int:
	var bits := 0
	for slot in unit.skill_active.size():
		if unit.skill_active[slot] > 0.0:
			bits |= 1 << slot
	return bits


func _on_swung(_target: Vector2, _duration: float, unit: Unit) -> void:
	if _audible(unit):
		SoundManager.play_sound_at(SoundManager.Sound.BLADE_SWING, unit.global_position)


func _on_jumped(_from: Vector2, _to: Vector2, _seconds: float, unit: Unit) -> void:
	if _audible(unit):
		SoundManager.play_sound_at(SoundManager.Sound.JUMP, unit.global_position)


## --- Structures -------------------------------------------------------------------------

func _watch_buildings() -> void:
	var local_id := GameManager.local_peer_id()
	var here := {}
	for node in get_tree().get_nodes_in_group("buildings"):
		var building := node as Building
		if building == null or building.def == null or building.is_queued_for_deletion():
			continue
		var id := building.get_instance_id()
		here[id] = true
		var strength := building.health.current + building.shield.current
		var finished := building.state == Building.State.IDLE
		if not _buildings.has(id):
			building.fired.connect(_on_fired.bind(building))
			_buildings[id] = {
				"name": building.display_name, "place": building.global_position,
				"own": building.owner_peer_id == local_id, "strength": strength,
				"hit_at": -INF, "finished": finished, "visible": building.visible,
			}
			continue
		var known: Dictionary = _buildings[id]
		known.own = building.owner_peer_id == local_id
		known.visible = building.visible
		if strength < float(known.strength) - 0.01:
			known.hit_at = _clock
			if building.visible:
				SoundManager.play_sound_at(SoundManager.Sound.STONE_HIT, known.place)
			if known.own:
				_own_structure_hit(known)
		known.strength = strength
		if known.own and finished and not known.finished:
			SoundManager.play_sound_at(SoundManager.Sound.BUILD_DONE, known.place)
		known.finished = finished
	for id: int in _buildings.keys():
		if not here.has(id):
			_structure_gone(_buildings[id])
			_buildings.erase(id)


func _own_structure_hit(known: Dictionary) -> void:
	var place: Vector2 = known.place
	if _clock - _last_ping >= PING_SECONDS:
		_last_ping = _clock
		pinged.emit(place)
	var elsewhere := _last_attack_place == Vector2.INF or _last_attack_place.distance_to(place) > ALARM_DISTANCE
	var quiet := _clock - _last_attack >= ALARM_QUIET_SECONDS
	_last_attack = _clock
	_last_attack_place = place
	## Whoever is watching the fight needs no alarm.
	if not (quiet or elsewhere) or _on_screen(place):
		return
	SoundManager.play_sound(SoundManager.Sound.ALARM, 0.0)
	warned.emit("Your %s is under attack" % str(known.name), place, true)


func _structure_gone(known: Dictionary) -> void:
	var destroyed := _clock - float(known.hit_at) <= DESTROYED_SECONDS
	if known.visible:
		SoundManager.play_sound_at(SoundManager.Sound.COLLAPSE, known.place)
	if known.own and destroyed and not _on_screen(known.place):
		SoundManager.play_sound(SoundManager.Sound.ALARM, 0.0)
		warned.emit("Your %s was destroyed" % str(known.name), known.place, true)


func _on_fired(_target: Node2D, building: Building) -> void:
	if building.visible:
		SoundManager.play_sound_at(SoundManager.Sound.TOWER_SHOT, building.global_position)


## --- Helpers ----------------------------------------------------------------------------

## The fog hides units the player must not know about (EntityVisionPresenter).
static func _audible(unit: Unit) -> bool:
	return unit.visible or unit.is_local_controllable(GameManager.local_peer_id())


func _on_screen(place: Vector2) -> bool:
	var viewport := get_viewport()
	if viewport.get_camera_2d() == null:
		return false
	return viewport.get_visible_rect().has_point(WorldView.world_to_screen(viewport, place))


static func _local_role() -> int:
	var entry: Dictionary = GameManager.players.get(GameManager.local_peer_id(), {})
	return int(entry.get("role", GameManager.ANY_ROLE))

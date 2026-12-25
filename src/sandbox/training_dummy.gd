class_name TrainingDummy
extends Building
## Sandbox training dummy (docs/sandbox.README.md): a structure that exists to be hit.
##
## It IS a Building on purpose. Target acquisition, attack-move, right-click attack, melee and
## projectile damage, crit / lifesteal rolls, floating numbers, health bars and the Hunter's
## damage XP all already work against structures — reusing Building means the dummy measures
## the real damage pipeline instead of a parallel one that could drift from it.
##
## What it changes versus a normal structure:
##   * its BuildingDef is built in code (dummy_def()), so balance/buildings/ keeps exactly one
##     .tres per real BuildingDef.Kind and tests/balance/balance_data_test stays meaningful;
##   * it is built instantly, cannot be upgraded and is worth no bounty (invested_crystals() 0),
##     so hitting it never distorts the Crystal economy you are trying to measure;
##   * it does not die: at 0 HP it goes down for `reset_delay` seconds and comes back full;
##   * it records damage, so the sandbox can show total damage and a rolling DPS.
##
## The settings are static on purpose: they are a sandbox dial, not match balance, and they
## survive a sandbox restart (which reloads the match scene).

const GROUP := "training_dummy"
## Seconds of the rolling window the `dps()` readout averages over.
const DPS_WINDOW := 5.0
## Grid cells the dummy covers. 2x2 at 64 px/cell is a body you cannot miss.
const FOOTPRINT := Vector2i(2, 2)

## Sandbox dials, shared by every dummy (set from the sandbox Test panel).
static var max_health_setting := 5000.0
## Seconds a dummy stays down after reaching 0 HP before it comes back at full health.
static var reset_delay := 2.0
## True = never goes down. For sustained-DPS measurements that must not be cut by a reset.
static var invincible := false

## Damage taken since the last reset_stats(), across downs. The readout's "total".
var total_damage := 0.0
## Seconds the dummy has been taking damage since the last reset_stats() (for average DPS).
var measured_seconds := 0.0
var _hits: Array[Vector2] = [] ## [seconds since start, damage] inside the DPS window.
var _clock := 0.0
var _down_left := 0.0


## The shared BuildingDef of every dummy. Kind WALL so Building._tick_active does nothing:
## a dummy mines nothing, shoots nothing and heals nothing.
static func dummy_def() -> BuildingDef:
	var def := BuildingDef.new()
	def.kind = BuildingDef.Kind.WALL
	def.id = "training_dummy"
	def.display_name = "Training dummy"
	def.footprint = FOOTPRINT
	def.max_level = 1
	def.vision_range = 320.0
	def.base_hp = maxf(max_health_setting, 1.0)
	def.base_cost = 0.0
	def.base_build_seconds = 0.0
	return def


func _enter_tree() -> void:
	## Building._ready needs a def; building it here keeps it out of balance/buildings/.
	if def == null:
		def = dummy_def()
	super()


func _ready() -> void:
	super()
	add_to_group(GROUP)
	display_name = "Training dummy"
	if health_bar != null:
		## A dummy's bar is the readout — it stays up even at full health.
		health_bar.show_when_full = true
	if progress_bar != null:
		progress_bar.visible = false


## No Crystals were ever invested, so destroying a dummy pays the Hunter no bounty
## (GameManager.award_structure_bounty ignores 0) and the economy stays clean.
func invested_crystals() -> float:
	return 0.0


func can_upgrade() -> bool:
	return false


## A dummy that is down is not a target; otherwise the normal structure rule applies.
func is_attackable() -> bool:
	return _down_left <= 0.0 and super()


func is_down() -> bool:
	return _down_left > 0.0


func seconds_until_reset() -> float:
	return _down_left


## Host-only, the single damage entry point for structures (Building.apply_damage). Records
## what was really applied — after shield, crit and every modifier — which is the number a DPS
## readout has to report. A killing blow is measured in full before _on_died reacts to it.
func apply_damage(amount: float, hunter_peer := -1) -> float:
	var applied := super(amount, hunter_peer)
	if applied <= 0.0:
		return applied
	total_damage += applied
	_hits.append(Vector2(_clock, applied))
	return applied


## Rolling damage per second over the last DPS_WINDOW seconds.
func dps() -> float:
	_drop_stale_hits()
	if _hits.is_empty():
		return 0.0
	var sum := 0.0
	for hit in _hits:
		sum += hit.y
	## At least one second, so a hit right after a reset (clock still 0) reads as DPS, not 0.
	var span := clampf(_clock, 1.0, DPS_WINDOW)
	return sum / span


## Damage per second averaged over every second in which this dummy was under fire.
func average_dps() -> float:
	return total_damage / measured_seconds if measured_seconds > 0.0 else 0.0


## Back to full health, counters cleared. Used by the sandbox "Reset dummies" button.
func reset_now() -> void:
	total_damage = 0.0
	measured_seconds = 0.0
	_hits.clear()
	_clock = 0.0
	_revive()


func reset_stats() -> void:
	total_damage = 0.0
	measured_seconds = 0.0
	_hits.clear()
	_clock = 0.0


## Applies a changed max_health_setting / def to a standing dummy without a scene reload.
func refresh_from_settings() -> void:
	def = dummy_def()
	max_health = def.hp_for_level(1)
	health.setup(max_health)
	sync_current_health = health.current


## Building.server_tick bails out on a non-attackable structure, so the down timer and the
## clock are driven here, before the normal structure tick.
func server_tick(delta: float) -> void:
	_clock += delta
	_drop_stale_hits()
	if not _hits.is_empty():
		measured_seconds += delta
	if _down_left > 0.0:
		_down_left = maxf(_down_left - delta, 0.0)
		if _down_left <= 0.0:
			_revive()
		return
	super(delta)


## A dummy is never removed: it goes down for reset_delay seconds, then comes back full.
## Overrides Building._on_died, which frees the node and pays the structure bounty.
## `invincible` revives it inside the same hit, so a sustained-DPS run is never interrupted —
## the killing blow still counted in full, because apply_damage measured it first.
func _on_died() -> void:
	if invincible:
		_revive()
		return
	_notify_selection_cleared()
	_down_left = maxf(reset_delay, 0.05)
	_set_down_visuals(true)
	GameLog.info("SANDBOX", "%s down, back in %.1f s (%.0f damage total)" % [
		name, _down_left, total_damage
	])


func _revive() -> void:
	_down_left = 0.0
	max_health = def.hp_for_level(1) if def != null else max_health
	health.setup(max_health)
	sync_current_health = health.current
	shield.setup(0.0, 0.0, 0.0)
	sync_current_shield = shield.current
	_set_down_visuals(false)


## Only the picture goes away while a dummy is down. The collision shape stays on purpose:
## is_attackable() already takes the dummy out of target acquisition and refuses damage, and
## keeping the body means the footprint stays reserved and nothing can be built into the spot
## a dummy is about to return to. It also avoids toggling a collision shape from inside a
## physics callback, which is where _on_died runs.
func _set_down_visuals(down: bool) -> void:
	visible = not down


func _drop_stale_hits() -> void:
	var cutoff := _clock - DPS_WINDOW
	while not _hits.is_empty() and _hits[0].x < cutoff:
		_hits.remove_at(0)

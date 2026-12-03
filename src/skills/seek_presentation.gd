class_name SeekPresentation
extends RefCounted
## Local-only Seek state for the casting Hunter (WP-43). Host/client Unit RPCs write the reveal
## here; VisionSystem turns it into a temporary vision source, SeekOverlay / minimap_dots draw
## its ring. No replication: only `caster_peer_id`'s machine ever has an active reveal, so
## Runners and spectators never see it.
##
## Aiming: Q (or the skill slot) only arms Seek; the next LMB on the world or minimap picks the
## spot (SelectionManager / MatchMinimap call cast_at), RMB / Esc cancel.

static var active := false
static var caster_peer_id := -1
## World centre and radius of the revealed area.
static var reveal_center := Vector2.ZERO
static var reveal_radius := 0.0
## Client-side timers so the skill button can show CD / active without waiting on sync.
static var cooldown_left := 0.0
static var active_left := 0.0
## True while the local Hunter is choosing where to cast.
static var aiming := false
## Radius previewed at the cursor while aiming (the rank's reveal radius).
static var aim_radius := 0.0


static func begin(duration: float, cooldown: float, caster: int, center: Vector2, radius: float) -> void:
	active = true
	caster_peer_id = caster
	active_left = maxf(duration, 0.0)
	cooldown_left = maxf(cooldown, 0.0)
	reveal_center = center
	reveal_radius = maxf(radius, 0.0)
	aiming = false


static func end_active() -> void:
	active = false
	caster_peer_id = -1
	active_left = 0.0
	reveal_radius = 0.0


static func tick(delta: float) -> void:
	if cooldown_left > 0.0:
		cooldown_left = maxf(cooldown_left - delta, 0.0)
	if active_left > 0.0:
		active_left = maxf(active_left - delta, 0.0)
		if active_left <= 0.0:
			end_active()


static func is_ready() -> bool:
	return cooldown_left <= 0.0


## The reveal to draw / see on this machine: only the casting Hunter's own peer.
static func reveal_visible_for_local_peer() -> bool:
	return active and reveal_radius > 0.0 and caster_peer_id == GameManager.local_peer_id()


static func begin_aiming(radius: float) -> void:
	aiming = true
	aim_radius = maxf(radius, 0.0)


static func cancel_aiming() -> void:
	aiming = false


## LMB while aiming: the local Hunter casts Seek at `world`. Returns true when it was aiming
## (the click is consumed either way).
static func cast_at(tree: SceneTree, world: Vector2) -> bool:
	if not aiming:
		return false
	aiming = false
	var hunter := SelectionQueries.unit_for_peer(tree, GameManager.local_peer_id(), false)
	if hunter != null and hunter.role() == RoleConfig.Role.HUNTER and hunter.seek_is_ready():
		hunter.request_seek(world)
	return true


## Clears everything (role switch, match reset).
static func reset() -> void:
	end_active()
	aiming = false
	cooldown_left = 0.0

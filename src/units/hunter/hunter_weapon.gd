class_name HunterWeapon
extends Node2D
## Cosmetic Hunter sword (WP-11). Lives as `WeaponPivot` in hunter.tscn; the child `Sword`
## Sprite2D is offset so its grip sits on this pivot. `play_swing` rotates the pivot through
## an arc centred on the target direction with a Tween. Pure presentation: damage timing and
## authority stay in Unit._perform_melee (host). Units without this node never swing.

## Upper bound for one swing; the caller also caps it at the unit's attack interval.
const SWING_MAX_SECONDS := 0.2
## Half of the swing arc (radians) — the blade sweeps from -ARC to +ARC around the aim.
const SWING_HALF_ARC := 1.1
## Resting pose: blade held low and to the right of the body.
const REST_ROTATION := 0.9

var _tween: Tween


func _ready() -> void:
	rotation = REST_ROTATION


## Sweep the sword toward `target_global` over `duration` seconds (clamped to
## (0, SWING_MAX_SECONDS]), then return to the resting pose.
func play_swing(target_global: Vector2, duration: float) -> void:
	if not is_inside_tree():
		return
	var total := clampf(duration, 0.01, SWING_MAX_SECONDS)
	var to_target := target_global - global_position
	var aim := to_target.angle() if to_target.length_squared() > 0.0001 else rotation
	if _tween != null and _tween.is_valid():
		_tween.kill()
	var swing_end := aim + SWING_HALF_ARC
	## Return along the shortest way to the resting pose (no full spins).
	var rest_target := swing_end + wrapf(REST_ROTATION - swing_end, -PI, PI)
	rotation = aim - SWING_HALF_ARC
	_tween = create_tween()
	_tween.tween_property(self, "rotation", swing_end, total * 0.7) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "rotation", rest_target, total * 0.3) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_callback(_settle_at_rest)


func _settle_at_rest() -> void:
	rotation = REST_ROTATION


func is_swinging() -> bool:
	return _tween != null and _tween.is_valid() and _tween.is_running()

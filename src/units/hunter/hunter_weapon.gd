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
## Breaker armed (WP-32, SkillEffects): a pulsing orange glow laid additively over the blade.
const GLOW_COLOR := Color(1.0, 0.5, 0.1, 1.0)
const GLOW_FROM := 10.0
const GLOW_TO := 34.0
const GLOW_WIDTH := 7.0

## A swing starts, on every peer (the 3D model attacks with it).
signal swung(target_global: Vector2, duration: float)

var _tween: Tween
var _glow_layer: GlowLayer


func _ready() -> void:
	rotation = REST_ROTATION


## Breaker armed: glow until the strike is used. Presentation only.
func set_glow(on: bool) -> void:
	if on == is_glowing():
		return
	if _glow_layer == null:
		_glow_layer = GlowLayer.new()
		_glow_layer.name = "BreakerGlow"
		var additive := CanvasItemMaterial.new()
		additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_glow_layer.material = additive
		add_child(_glow_layer) ## after Sword, so it draws on top of the blade
	_glow_layer.visible = on
	_glow_layer.set_process(on)


func is_glowing() -> bool:
	return _glow_layer != null and _glow_layer.visible


## Pulsing glow along the blade (child of the pivot, so it follows every swing).
class GlowLayer:
	extends Node2D

	var _time := 0.0

	func _process(delta: float) -> void:
		_time += delta
		queue_redraw()

	func _draw() -> void:
		var pulse := 0.5 + 0.5 * sin(_time * 10.0)
		var color := HunterWeapon.GLOW_COLOR
		draw_line(Vector2(HunterWeapon.GLOW_FROM, 0.0), Vector2(HunterWeapon.GLOW_TO, 0.0),
			Color(color, 0.35 + 0.25 * pulse), HunterWeapon.GLOW_WIDTH + 3.0 * pulse, true)
		draw_circle(Vector2(HunterWeapon.GLOW_TO, 0.0), 3.0 + 2.0 * pulse, Color(color, 0.55))


## Sweep the sword toward `target_global` over `duration` seconds (clamped to
## (0, SWING_MAX_SECONDS]), then return to the resting pose.
func play_swing(target_global: Vector2, duration: float) -> void:
	if not is_inside_tree():
		return
	swung.emit(target_global, duration)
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

class_name ShotModel
extends Node3D
## A Tower shot in 3D: a pair of plasma bolts, one from each barrel, that meet in the body of the
## target and burst there. Follows the 2D Projectile, which alone decides when the shot lands.

## The Tower's barrels: height above its ground, distance of their ends from its middle and from
## each other's middle line (cells; art/blender/buildings.py).
const GUN_HEIGHT := 1.52
const GUN_LENGTH := 1.15
const GUN_SIDE := 0.27
const COLOR := Color(0.12, 0.72, 1.0)
const TAIL := 0.95
## The bolts come this close to each other, and one flies this far ahead.
const CLOSE := 0.07
const AHEAD := 0.22
const MUZZLE_SECONDS := 0.12
const FLASH_SECONDS := 0.24
const FLASH_SIZE := 0.55
const SPARKS := 5

var projectile: Projectile

var _start := Vector2.ZERO
var _start_height := 0.0
## Height of the target's middle; kept when the target is gone.
var _end_height := 0.6
## Flight direction, on the ground.
var _way := Vector3.RIGHT
var _size := 1.0
var _light := 1.0
var _age := 0.0
var _bolts: Array[EnergyBeam] = []
var _muzzles: Array[EnergyBeam] = []
var _burst: Array[EnergyBeam] = []
var _flash_left := -1.0


## `power`: 0-1, a higher Tower level shoots bigger bolts.
func setup(p_projectile: Projectile, power := 0.0) -> void:
	projectile = p_projectile
	_size = lerpf(1.0, 1.45, power)
	_start = projectile.global_position
	_start_height = WorldView.height_at(_start) + GUN_HEIGHT
	for i in 2:
		var bolt := _beam(0.11 * _size, 0.27 * _size)
		bolt.pointed = true
		bolt.waving = 0.35
		_bolts.append(bolt)
		_muzzles.append(_beam(0.01, 0.34 * _size))


func _beam(width: float, end_glow: float) -> EnergyBeam:
	var beam := EnergyBeam.new()
	beam.width = width
	beam.start_glow = 0.0
	beam.end_glow = end_glow
	add_child(beam)
	return beam


## `target_middle`: height of the target model's middle, INF when it has none. `light`: fog.
func follow(delta: float, target_middle: float, light: float) -> void:
	if target_middle < INF:
		_end_height = target_middle
	_light = light
	_age += delta
	var place := projectile.global_position
	var goal := projectile.target.global_position if is_instance_valid(projectile.target) else place
	var all := (goal - _start).length() / ModelView.CELL
	if all > 0.01:
		_way = ModelView.to_world((goal - _start).normalized() * ModelView.CELL)
	## The shot starts at the ends of the barrels, not in the middle of the Tower.
	var gun := ModelView.to_world(_start, _start_height) + _way * minf(GUN_LENGTH, all * 0.5)
	var end := ModelView.to_world(goal, _end_height)
	var share := _share(place)
	position = gun.lerp(end, share)
	var side := _way.cross(Vector3.UP) * lerpf(GUN_SIDE, CLOSE, share)
	var line := (end - gun).normalized()
	var flown := gun.distance_to(position)
	for i in 2:
		var off := side * (1.0 if i == 0 else -1.0)
		var head := position + off - line * minf(AHEAD * i, flown)
		_bolts[i].draw_between(head - line * minf(TAIL * _size, maxf(flown - AHEAD * i, 0.0)), head, _color(1.0))
		var muzzle := gun + _way.cross(Vector3.UP) * GUN_SIDE * (1.0 if i == 0 else -1.0)
		_muzzles[i].draw_between(muzzle, muzzle, _color(maxf(1.0 - _age / MUZZLE_SECONDS, 0.0)))


func _color(strength: float) -> Color:
	return Color(COLOR.r * _light, COLOR.g * _light, COLOR.b * _light, strength)


## Share of the way flown at `place`.
func _share(place: Vector2) -> float:
	var flown := _start.distance_to(place)
	var left := place.distance_to(projectile.target.global_position) if is_instance_valid(projectile.target) else 0.0
	return flown / maxf(flown + left, 1.0)


## From the gun's height down (or up) to the target's middle, in step with the way flown.
func height_on_way(place: Vector2) -> float:
	return lerpf(_start_height, _end_height, _share(place))


## The shot is over: a burst of light and a few sparks that fly back from the target.
func land() -> void:
	_flash_left = FLASH_SECONDS
	for beam: EnergyBeam in _bolts + _muzzles:
		beam.queue_free()
	_bolts.clear()
	_muzzles.clear()
	_burst.append(_beam(0.01, FLASH_SIZE * _size))
	for i in SPARKS:
		var spark := _beam(0.03, 0.05)
		spark.pointed = true
		spark.waving = 0.0
		_burst.append(spark)


## False when the burst is over.
func fade(delta: float) -> bool:
	_flash_left -= delta
	var share := clampf(1.0 - _flash_left / FLASH_SECONDS, 0.0, 1.0)
	var out := sqrt(share)
	for i in _burst.size():
		if i == 0:
			_burst[i].end_glow = FLASH_SIZE * _size * lerpf(0.5, 1.0, out)
			_burst[i].draw_between(position, position, _color(1.0 - share))
			continue
		var angle := TAU * i / SPARKS + _start.x
		var fly := (-_way * 0.5 + Vector3(cos(angle), 0.5 + 0.3 * sin(angle * 3.0), sin(angle))).normalized()
		var head := position + fly * lerpf(0.15, 0.85, out) * _size
		_burst[i].draw_between(position.lerp(head, share * 0.9), head, _color(1.0 - share * share))
	return _flash_left > 0.0

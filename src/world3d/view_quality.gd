class_name ViewQuality
extends RefCounted
## How finely the 3D view is drawn. AUTO starts high and steps down while the frame rate stays
## low; it goes back up when even the lowest level brings nothing (then something else is the
## limit, for example a browser held at 30 fps). MatchView3D applies the values.

enum Setting { AUTO, HIGH, MEDIUM, LOW }
enum Level { HIGH, MEDIUM, LOW }

const SETTING_NAMES := ["Auto", "High", "Medium", "Low"]
## `scale`: 3D pixels per screen pixel and side. `picture`: the same for the picture on the ground.
## `pixels`: the most 3D pixels that are drawn, so that a 4K screen does not cost four times as much.
const LEVELS := {
	Level.HIGH: {"msaa": Viewport.MSAA_2X, "shadow": 2048, "scale": 1.0, "pixels": 2560 * 1440, "picture": 0.75},
	Level.MEDIUM: {"msaa": Viewport.MSAA_DISABLED, "shadow": 2048, "scale": 0.9, "pixels": 1600 * 900, "picture": 0.6},
	Level.LOW: {"msaa": Viewport.MSAA_DISABLED, "shadow": 0, "scale": 0.7, "pixels": 1200 * 675, "picture": 0.45},
}
const SLOW_FPS := 50.0
## Loading a match stutters: the first seconds do not count.
const WARM_UP := 3.0
const WINDOW := 1.5
## Low frame rate must last this many windows.
const SLOW_WINDOWS := 2
## The lowest level must be this much faster than the highest, or it is not worth it.
const WORTH_IT := 1.15

## What AUTO found out stays for the next match.
static var auto := ViewQuality.new()

var level := Level.HIGH
var _wait := WARM_UP
var _time := 0.0
var _frames := 0
var _slow := 0
var _high_fps := 0.0
var _settled := false


## The level for a setting of the player.
static func level_for(setting: int) -> Level:
	match setting:
		Setting.HIGH:
			return Level.HIGH
		Setting.MEDIUM:
			return Level.MEDIUM
		Setting.LOW:
			return Level.LOW
	return auto.level


## 3D pixels per screen pixel and side for a level on a screen of `size` pixels.
static func scale_for(values: Dictionary, size: Vector2) -> float:
	return minf(values["scale"], sqrt(float(values["pixels"]) / maxf(size.x * size.y, 1.0)))


## A match starts, or the game was in the background: measure from here.
func restart(wait := WARM_UP) -> void:
	_wait = wait
	_time = 0.0
	_frames = 0
	_slow = 0


## Every frame, in real seconds. Returns true when `level` changed.
func measure(seconds: float) -> bool:
	if _settled:
		return false
	if _wait > 0.0:
		_wait -= seconds
		return false
	_time += seconds
	_frames += 1
	if _time < WINDOW:
		return false
	var fps := _frames / _time
	_time = 0.0
	_frames = 0
	_slow = _slow + 1 if fps < SLOW_FPS else 0
	if _slow < SLOW_WINDOWS:
		return false
	_slow = 0
	if level == Level.LOW:
		_settled = true
		if fps >= _high_fps * WORTH_IT:
			return false
		level = Level.HIGH
		return true
	if level == Level.HIGH:
		_high_fps = fps
	level = (level + 1) as Level
	return true

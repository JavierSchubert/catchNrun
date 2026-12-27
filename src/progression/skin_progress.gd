class_name SkinProgress
extends RefCounted
## Which skins the local player owns (docs/ui_audio.README.md §5.1). Every role has five models;
## each comes in a light and a dark version. A "look" is one of these ten:
## 0-4 = the light skins of level 1-5, 5-9 = the dark skins of level 1-5.
##
##   1. Light skins: level 1 is free, every `wins_per_skin` wins in the role unlock the next level.
##   2. Dark skins, once all light ones are there: `wins_per_skin` wins wearing the light skin of
##      a level unlock its dark version.

const MODELS := 5
const LOOKS := MODELS * 2
const ROLES := 2
const NONE := -1

var wins_per_skin := 2
## Per role: wins counted for the light skins.
var _light := PackedInt32Array()
## Per role and model: wins counted for its dark skin.
var _dark := PackedInt32Array()


func _init(p_wins_per_skin := 2) -> void:
	wins_per_skin = maxi(p_wins_per_skin, 1)
	_light.resize(ROLES)
	_dark.resize(ROLES * MODELS)


static func is_dark(look: int) -> bool:
	return look >= MODELS


## 0-4, the same for the light and the dark version.
static func model_of(look: int) -> int:
	return clampi(look, 0, LOOKS - 1) % MODELS


static func look_of(model: int, dark: bool) -> int:
	return clampi(model, 0, MODELS - 1) + (MODELS if dark else 0)


static func is_look(look: int) -> bool:
	return look >= 0 and look < LOOKS


## The level shown to the player: 1-5.
static func level_of(look: int) -> int:
	return model_of(look) + 1


func is_unlocked(role: int, look: int) -> bool:
	if not is_look(look) or role < 0 or role >= ROLES:
		return false
	return wins_for(role, look) >= wins_needed(look)


## All light skins of the role are there: the dark ones can be earned.
func dark_open(role: int) -> bool:
	return is_unlocked(role, MODELS - 1)


## Wins that already count towards this look, at most what it needs.
func wins_for(role: int, look: int) -> int:
	var wins := _dark[role * MODELS + model_of(look)] if is_dark(look) else _light[role]
	return mini(wins, wins_needed(look))


func wins_needed(look: int) -> int:
	return wins_per_skin if is_dark(look) else wins_per_skin * model_of(look)


## The skin the next win while wearing `look` counts for; NONE when it counts for nothing.
func next_goal(role: int, look: int) -> int:
	if not dark_open(role):
		for model in MODELS:
			if not is_unlocked(role, model):
				return model
	var dark := look_of(model_of(look), true)
	return NONE if is_dark(look) or is_unlocked(role, dark) else dark


## Counts one win in `role` wearing `look`. Returns the look it unlocked, or NONE.
func add_win(role: int, look: int) -> int:
	if role < 0 or role >= ROLES or not is_look(look):
		return NONE
	var goal := next_goal(role, look)
	if goal == NONE:
		return NONE
	if is_dark(goal):
		_dark[role * MODELS + model_of(goal)] += 1
	else:
		_light[role] += 1
	return goal if is_unlocked(role, goal) else NONE


## What the player has to do for a locked look.
func hint(role: int, look: int) -> String:
	if is_unlocked(role, look):
		return ""
	var role_name := "Hunter" if role == RoleConfig.Role.HUNTER else "Runner"
	if is_dark(look) and not dark_open(role):
		return "Unlock all light %s skins first" % role_name
	var left := wins_needed(look) - wins_for(role, look)
	var games := "%d more %s" % [left, "win" if left == 1 else "wins"]
	if is_dark(look):
		return "%s with the light skin" % games
	return "%s as %s" % [games, role_name]


func to_data() -> Dictionary:
	return {"light": _light, "dark": _dark}


## Ignores anything that does not fit (an old or damaged settings file).
func from_data(data: Variant) -> void:
	if not data is Dictionary:
		return
	_copy((data as Dictionary).get("light"), _light)
	_copy((data as Dictionary).get("dark"), _dark)


static func _copy(from: Variant, to: PackedInt32Array) -> void:
	if from is PackedInt32Array and (from as PackedInt32Array).size() == to.size():
		for i in to.size():
			to[i] = maxi((from as PackedInt32Array)[i], 0)

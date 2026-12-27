class_name StatIcons
extends RefCounted
## Maps character stats to HUD icons and display labels.
## Icon file names under assets/sprites/stats/ drive the mapping.
##
## Clean borderless icons live under assets/sprites/stats/clean/ (512px).
## They are Lanczos-resized once to HUD_ICON_PX for the selection panel.

const POSITIVE_COLOR := "#6fdf8a"
const NEGATIVE_COLOR := "#f07178"
## Pixel size baked for the selection-panel TextureRects (keep in sync with scene).
const HUD_ICON_PX := 34
## Pixel size baked for large card icons (StatUpgradeCard).
const LARGE_ICON_PX := 96

static var _texture_cache: Dictionary = {}
static var _large_texture_cache: Dictionary = {}

## Defense uses the clean block_chance shield until a dedicated defense icon exists.
const ICON_PATHS := {
	StatBlock.Stat.MAX_HEALTH: "res://assets/sprites/stats/clean/health.png",
	StatBlock.Stat.MELEE_DAMAGE: "res://assets/sprites/stats/clean/damage.png",
	StatBlock.Stat.HEALTH_REGENERATION: "res://assets/sprites/stats/clean/hp_regen.png",
	StatBlock.Stat.ATTACK_SPEED: "res://assets/sprites/stats/clean/attack_speed.png",
	StatBlock.Stat.DEFENSE: "res://assets/sprites/stats/clean/block_chance.png",
	StatBlock.Stat.LIFESTEAL_CHANCE: "res://assets/sprites/stats/clean/lifesteal_chance.png",
	StatBlock.Stat.MOVEMENT_SPEED: "res://assets/sprites/stats/clean/movement_speed.png",
	StatBlock.Stat.CRITICAL_CHANCE: "res://assets/sprites/stats/clean/crit_chance.png",
	StatBlock.Stat.CRITICAL_DAMAGE_MULTIPLIER: "res://assets/sprites/stats/clean/crit_chance.png",
	StatBlock.Stat.LIFESTEAL_AMOUNT: "res://assets/sprites/stats/clean/lifesteal_chance.png",
	StatBlock.Stat.RANGED_DAMAGE: "res://assets/sprites/stats/attack_range.png",
	StatBlock.Stat.MAGIC_DAMAGE: "res://assets/sprites/stats/magic.png",
	StatBlock.Stat.ATTACK_RANGE: "res://assets/sprites/stats/attack_range.png",
	StatBlock.Stat.LUCK: "res://assets/sprites/stats/luck.png",
	StatBlock.Stat.STRUCTURE_DAMAGE: "res://assets/sprites/stats/structure_damage.png",
}

const DISPLAY_NAMES := {
	StatBlock.Stat.MAX_HEALTH: "Health",
	StatBlock.Stat.MELEE_DAMAGE: "Damage",
	StatBlock.Stat.HEALTH_REGENERATION: "HP Regen",
	StatBlock.Stat.ATTACK_SPEED: "Attack Speed",
	StatBlock.Stat.DEFENSE: "Defense",
	StatBlock.Stat.LIFESTEAL_CHANCE: "Lifesteal Chance",
	StatBlock.Stat.MOVEMENT_SPEED: "Movement Speed",
	StatBlock.Stat.CRITICAL_CHANCE: "Crit Chance",
	StatBlock.Stat.RANGED_DAMAGE: "Ranged Damage",
	StatBlock.Stat.MAGIC_DAMAGE: "Magic Damage",
	StatBlock.Stat.CRITICAL_DAMAGE_MULTIPLIER: "Crit Damage",
	StatBlock.Stat.LIFESTEAL_AMOUNT: "Lifesteal Amount",
	StatBlock.Stat.ATTACK_RANGE: "Attack Range",
	StatBlock.Stat.LUCK: "Luck",
	StatBlock.Stat.STRUCTURE_DAMAGE: "Damage vs Structures",
}

## Stats whose flat value is a fraction and reads as a percentage.
const _CHANCE_STATS := {
	StatBlock.Stat.CRITICAL_DAMAGE_MULTIPLIER: true,
	StatBlock.Stat.CRITICAL_CHANCE: true,
	StatBlock.Stat.LIFESTEAL_CHANCE: true,
	StatBlock.Stat.LUCK: true,
	StatBlock.Stat.STRUCTURE_DAMAGE: true,
}


static func icon(stat: StatBlock.Stat) -> Texture2D:
	if _texture_cache.has(stat):
		return _texture_cache[stat] as Texture2D
	var path: String = ICON_PATHS.get(stat, "")
	if path.is_empty():
		return null
	var source := load(path) as Texture2D
	if source == null:
		return null
	var image := source.get_image()
	if image == null:
		return source
	if image.get_width() != HUD_ICON_PX or image.get_height() != HUD_ICON_PX:
		image.resize(HUD_ICON_PX, HUD_ICON_PX, Image.INTERPOLATE_LANCZOS)
	var baked := ImageTexture.create_from_image(image)
	_texture_cache[stat] = baked
	return baked


## Large icon for StatUpgradeCard: the source art Lanczos-baked once to LARGE_ICON_PX
## (the 512px clean icons alias badly when a TextureRect minifies them on the fly).
static func icon_large(stat: int) -> Texture2D:
	if _large_texture_cache.has(stat):
		return _large_texture_cache[stat] as Texture2D
	var path: String = ICON_PATHS.get(stat, "")
	if path.is_empty():
		return null
	var source := load(path) as Texture2D
	if source == null:
		return null
	var image := source.get_image()
	if image == null:
		return source
	if image.get_width() > LARGE_ICON_PX or image.get_height() > LARGE_ICON_PX:
		image.resize(LARGE_ICON_PX, LARGE_ICON_PX, Image.INTERPOLATE_LANCZOS)
	var baked := ImageTexture.create_from_image(image)
	_large_texture_cache[stat] = baked
	return baked


static func display_name(stat: StatBlock.Stat) -> String:
	return DISPLAY_NAMES.get(stat, str(stat))


## True when a bonus of this stat reads as a percentage: percent modifiers plus the
## chance-style stats (crit / lifesteal chance, luck) whose flat value is a fraction.
static func is_percent_display(stat: int, is_percent: bool) -> bool:
	return is_percent or _CHANCE_STATS.has(stat)


## Bonus amount only: "+12" or "+8%". Shared by level-up rewards and shop items.
static func format_amount(stat: int, value: float, is_percent: bool) -> String:
	if is_percent_display(stat, is_percent):
		return "+%s%%" % short_number(value * 100.0)
	return "+%s" % short_number(value)


## Single bonus formatter for level-up + shop: "+12 Defense", "+8% Damage".
static func format_bonus(stat: int, value: float, is_percent: bool) -> String:
	return "%s %s" % [format_amount(stat, value, is_percent), display_name(stat as StatBlock.Stat)]


## Range in brackets: "(2 – 5)" or "(4% – 8%)".
static func format_range(stat: int, value_range: Vector2, is_percent: bool) -> String:
	if is_percent_display(stat, is_percent):
		return "(%s%% – %s%%)" % [
			short_number(value_range.x * 100.0),
			short_number(value_range.y * 100.0),
		]
	return "(%s – %s)" % [short_number(value_range.x), short_number(value_range.y)]


## Final value only: white at base, green above base, red below (no parenthetical delta).
static func format_value(sheet: StatSheet, stat: StatBlock.Stat) -> String:
	var final_value := sheet.final_value(stat)
	var base := sheet.base_value(stat)
	var text := _format_number(stat, final_value)
	if is_equal_approx(final_value, base):
		return text
	var color := POSITIVE_COLOR if final_value > base else NEGATIVE_COLOR
	return "[color=%s]%s[/color]" % [color, text]


## Compact HUD number (whole when near-integer, else one decimal). Shared by panels.
static func short_number(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return "%d" % int(roundf(value))
	return "%.1f" % value


## Up to two decimals without trailing zeros: 1.0 -> "1", 0.8333 -> "0.83", 1.2 -> "1.2".
static func two_decimals(value: float) -> String:
	return ("%.2f" % value).rstrip("0").rstrip(".")


static func _format_number(stat: StatBlock.Stat, value: float) -> String:
	if _CHANCE_STATS.has(stat):
		var percent := value * 100.0
		if is_equal_approx(percent, roundf(percent)):
			return "%d%%" % int(roundf(percent))
		return "%.1f%%" % percent
	return short_number(value)

class_name HunterUpgradeProgression
extends RefCounted
## Server-side Hunter level-up rolls and shared option formatting.

enum Rarity { BASIC, ADVANCED, RARE, LEGENDARY }

## Balance (stat options, ranges, rarity weights / colours) is data:
## balance/progression/hunter_level_up.tres (HunterLevelUpConfig).
static var CONFIG: HunterLevelUpConfig = load("res://balance/progression/hunter_level_up.tres")


static func choice_count() -> int:
	return mini(CONFIG.choice_count, CONFIG.stat_options.size())


## Stats a level-up card can offer, in config order.
static func option_stats() -> Array[StatBlock.Stat]:
	var stats: Array[StatBlock.Stat] = []
	for option in CONFIG.stat_options:
		stats.append(option.stat)
	return stats


static func option_for(stat: StatBlock.Stat) -> LevelUpStatOption:
	for option in CONFIG.stat_options:
		if option.stat == stat:
			return option
	return null


static func _rarity(rarity: int) -> LevelUpRarity:
	if CONFIG.rarities.is_empty():
		return null
	return CONFIG.rarities[clampi(rarity, 0, CONFIG.rarities.size() - 1)]


static func rarity_names() -> PackedStringArray:
	var names := PackedStringArray()
	for rarity in CONFIG.rarities:
		names.append(rarity.display_name)
	return names


static func rarity_weights(luck: float) -> PackedFloat32Array:
	var value := clampf(luck, 0.0, 1.0)
	var weights := PackedFloat32Array()
	for rarity in CONFIG.rarities:
		weights.append(maxf(rarity.weight + rarity.weight_per_luck * value, 0.0))
	return weights


static func rarity_for_roll(roll: float, luck: float) -> int:
	var weights := rarity_weights(luck)
	var total := 0.0
	for weight in weights:
		total += weight
	var threshold := clampf(roll, 0.0, 0.999999) * total
	var cumulative := 0.0
	for rarity in weights.size():
		cumulative += weights[rarity]
		if threshold < cumulative:
			return rarity
	return Rarity.LEGENDARY


static func roll_choices(
	luck: float, rng: RandomNumberGenerator = null
) -> Array[Dictionary]:
	var generator: RandomNumberGenerator = rng
	if generator == null:
		generator = RandomNumberGenerator.new()
		generator.randomize()
	var available := option_stats()
	var choices: Array[Dictionary] = []
	for _choice in choice_count():
		var stat_index := generator.randi_range(0, available.size() - 1)
		var stat: StatBlock.Stat = available[stat_index]
		available.remove_at(stat_index)
		var rarity := rarity_for_roll(generator.randf(), luck)
		var amount_range := value_range(stat, rarity)
		var value := generator.randf_range(amount_range.x, amount_range.y)
		choices.append({"stat": int(stat), "rarity": rarity, "value": value})
	return choices


static func value_range(stat: StatBlock.Stat, rarity: int) -> Vector2:
	var option := option_for(stat)
	if option == null:
		return Vector2.ZERO
	var tier := _rarity(rarity)
	var multiplier := tier.value_multiplier if tier != null else 1.0
	return Vector2(option.min_value, option.max_value) * multiplier


static func is_percent_stat(stat: StatBlock.Stat) -> bool:
	var option := option_for(stat)
	return option != null and option.percent


static func rarity_name(rarity: int) -> String:
	var index := rarity if rarity >= 0 and rarity < CONFIG.rarities.size() else Rarity.BASIC
	var tier := _rarity(index)
	return tier.display_name if tier != null else ""


static func rarity_color(rarity: int) -> Color:
	var index := rarity if rarity >= 0 and rarity < CONFIG.rarities.size() else Rarity.BASIC
	var tier := _rarity(index)
	return tier.color if tier != null else Color.WHITE


## Thin wrapper over the shared StatIcons.format_bonus ("+5% Luck").
static func format_bonus(stat: StatBlock.Stat, value: float) -> String:
	return StatIcons.format_bonus(stat, value, is_percent_stat(stat))


## Reward range for a rarity, bracketed: "(2 – 5)" / "(4% – 8%)".
static func format_range(stat: StatBlock.Stat, rarity: int) -> String:
	return StatIcons.format_range(stat, value_range(stat, rarity), is_percent_stat(stat))

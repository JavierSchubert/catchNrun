@tool
class_name SelectionPanel
extends Control
## Fixed-size selection strip: portrait XP ring, combat stats, and health bar.
## Empty selection keeps the grey panel + empty ring (no portrait / stats).

## Preloaded: shared Tower specialization text (no global class cache dependency).
const TowerSpecText := preload("res://src/research/tower_spec_text.gd")
## Stat per row index; ROW_NODES names the StatsGrid row that shows it. Indices 0–5 are the
## 2-column block (building views reuse them by index), index 6 is the extra column.
const PANEL_STATS: Array[StatBlock.Stat] = [
	StatBlock.Stat.MELEE_DAMAGE,
	StatBlock.Stat.CRITICAL_CHANCE,
	StatBlock.Stat.DEFENSE,
	StatBlock.Stat.LIFESTEAL_CHANCE,
	StatBlock.Stat.ATTACK_SPEED,
	StatBlock.Stat.MOVEMENT_SPEED,
	## Luck left with the random level-up cards (WP-32); regeneration grows per Hunter level.
	StatBlock.Stat.HEALTH_REGENERATION,
]
const ROW_NODES: PackedStringArray = [
	"StatDamage", "StatCrit", "StatDefense", "StatLifesteal", "StatAttackSpeed", "StatMoveSpeed",
	"StatRegen",
]
## Units: 3 columns, regeneration alone in the third (top row; spacers fill rows 2 and 3).
## Buildings: the extra column folds away and the grid is 2 columns again, so their longer
## values ("1200 / 1200", "0.83s (1.2/s)") keep the room they had.
const EXTRA_COLUMN_NODES: PackedStringArray = ["StatRegen", "SpacerRow2", "SpacerRow3"]
const UNIT_COLUMNS := 3
const BUILDING_COLUMNS := 2

const PANEL_SIZE := Vector2(640, 200)
const LEVEL_BADGE_SIZE := 28.0
const PORTRAIT_INSET := 14.0

@export var panel_style: StyleBoxFlat:
	set(value):
		panel_style = value
		_apply_styles()

@export var ring_style: StyleBoxFlat:
	set(value):
		ring_style = value
		_apply_styles()

@onready var _root: Panel = %Root
@onready var _right_col: Control = %RightCol
@onready var _portrait: TextureRect = %Portrait
@onready var _ring: Panel = %Ring
@onready var _stats_grid: GridContainer = %StatsGrid
@onready var _health_bar: ProgressBar = %HealthBar
@onready var _regen_label: Label = %RegenLabel

var _stat_icons: Array[TextureRect] = []
var _stat_values: Array[RichTextLabel] = []
var _xp_ring: PortraitXpRing
var _level_badge: Panel
var _level_label: Label
var _bound: Node = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = PANEL_SIZE
	if _root != null:
		_root.custom_minimum_size = PANEL_SIZE
	_cache_stat_rows()
	_apply_stat_icons()
	_apply_styles()
	_ensure_xp_chrome()
	if Engine.is_editor_hint():
		return
	_show_empty()


func bind_selection(selected: Node, controllable: bool) -> void:
	_bound = selected if selected != null and is_instance_valid(selected) else null
	if _bound == null:
		_show_empty()
		return
	if _bound is Unit:
		_show_unit(_bound as Unit, controllable)
		return
	if _bound is Building:
		_show_building(_bound as Building)
		return
	if _bound is CollectorDrone:
		_show_drone(_bound as CollectorDrone)
		return
	_show_generic(_bound)


func _ensure_xp_chrome() -> void:
	if _portrait == null:
		return
	var portrait_wrap := _portrait.get_parent() as Control
	if portrait_wrap == null:
		return
	portrait_wrap.custom_minimum_size = Vector2(96, 96)
	if _ring != null:
		_ring.visible = false
	_portrait.offset_left = PORTRAIT_INSET
	_portrait.offset_top = PORTRAIT_INSET
	_portrait.offset_right = -PORTRAIT_INSET
	_portrait.offset_bottom = -PORTRAIT_INSET

	if _xp_ring == null:
		_xp_ring = PortraitXpRing.new()
		_xp_ring.name = "XpRing"
		_xp_ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_xp_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
		portrait_wrap.add_child(_xp_ring)
		portrait_wrap.move_child(_xp_ring, 0)

	if _level_badge == null:
		_level_badge = Panel.new()
		_level_badge.name = "LevelBadge"
		_level_badge.custom_minimum_size = Vector2(LEVEL_BADGE_SIZE, LEVEL_BADGE_SIZE)
		_level_badge.size = Vector2(LEVEL_BADGE_SIZE, LEVEL_BADGE_SIZE)
		_level_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_level_badge.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		_level_badge.anchor_left = 1.0
		_level_badge.anchor_top = 1.0
		_level_badge.anchor_right = 1.0
		_level_badge.anchor_bottom = 1.0
		_level_badge.offset_left = -LEVEL_BADGE_SIZE + 4.0
		_level_badge.offset_top = -LEVEL_BADGE_SIZE + 4.0
		_level_badge.offset_right = 4.0
		_level_badge.offset_bottom = 4.0
		_level_badge.add_theme_stylebox_override("panel", _level_badge_style(false))
		portrait_wrap.add_child(_level_badge)

		_level_label = Label.new()
		_level_label.name = "LevelLabel"
		_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_level_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_level_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_level_label.add_theme_font_size_override("font_size", 12)
		_level_label.add_theme_color_override("font_color", Color(0.95, 0.95, 0.98))
		_level_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_level_badge.add_child(_level_label)


func _level_badge_style(filled_violet: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.58, 0.28, 0.92, 1.0) if filled_violet else Color(0.12, 0.12, 0.16, 0.95)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = Color(0.58, 0.58, 0.62, 0.95)
	var radius := int(LEVEL_BADGE_SIZE * 0.5)
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_right = radius
	style.corner_radius_bottom_left = radius
	return style


func _cache_stat_rows() -> void:
	_stat_icons.clear()
	_stat_values.clear()
	if _stats_grid == null:
		return
	for row_name in ROW_NODES:
		var row := _stats_grid.get_node_or_null(row_name) as HBoxContainer
		if row == null:
			continue
		var icon := row.get_node_or_null("Icon") as TextureRect
		var value := row.get_node_or_null("Value") as RichTextLabel
		if icon == null or value == null:
			continue
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		value.fit_content = true
		value.scroll_active = false
		_stat_icons.append(icon)
		_stat_values.append(value)


func _apply_stat_icons() -> void:
	var count := mini(PANEL_STATS.size(), _stat_icons.size())
	for i in count:
		var stat: StatBlock.Stat = PANEL_STATS[i]
		var icon := _stat_icons[i]
		icon.texture = StatIcons.icon(stat)
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		icon.tooltip_text = StatIcons.display_name(stat)


func _apply_styles() -> void:
	if not is_node_ready():
		return
	if panel_style != null and _root != null:
		_root.add_theme_stylebox_override("panel", panel_style)
	if ring_style != null and _ring != null:
		_ring.add_theme_stylebox_override("panel", ring_style)


func _show_empty() -> void:
	_right_col.visible = false
	_portrait.texture = null
	_portrait.tooltip_text = ""
	_health_bar.value = 0.0
	_regen_label.text = ""
	_set_xp_chrome(0.0, 0, false, false)


## Shows or folds the extra stat column (see EXTRA_COLUMN_NODES).
func _set_extra_column(shown: bool) -> void:
	if _stats_grid == null:
		return
	_stats_grid.columns = UNIT_COLUMNS if shown else BUILDING_COLUMNS
	for node_name in EXTRA_COLUMN_NODES:
		var node := _stats_grid.get_node_or_null(node_name) as Control
		if node != null:
			node.visible = shown


func _show_unit(unit: Unit, _controllable: bool) -> void:
	_right_col.visible = true
	_set_extra_column(true)
	_portrait.texture = unit.portrait()
	_portrait.tooltip_text = ""
	## Building bind overwrites PANEL_STATS icons; restore before unit values.
	_apply_stat_icons()
	_bind_stat_values(unit.stats)
	_bind_health(unit)
	var is_runner := unit.role() == RoleConfig.Role.RUNNER
	_set_xp_chrome(unit.xp_fill_ratio(), unit.level, true, is_runner)


func _show_generic(selected: Node) -> void:
	_right_col.visible = false
	_portrait.texture = ModelPictures.SHOP if selected is ItemShop else null
	_portrait.tooltip_text = ""
	_health_bar.value = 0.0
	_regen_label.text = ""
	_set_xp_chrome(0.0, 0, false, false)


func _show_drone(drone: CollectorDrone) -> void:
	_right_col.visible = true
	_set_extra_column(false)
	_portrait.texture = ModelPictures.DRONE
	_portrait.tooltip_text = "Collector drone"
	_clear_stat_rows()
	_set_stat_row(0, StatBlock.Stat.MAX_HEALTH, "%.0f / %.0f" % [drone.health.current, drone.max_health()], "Health")
	_set_stat_row(1, StatBlock.Stat.MOVEMENT_SPEED, "%.0f" % drone.def.collector_speed, "")
	_stat_icons[2].texture = BuildingIcons.mineral_icon()
	_stat_icons[2].tooltip_text = "Minerals on board"
	_stat_values[2].text = "%s / %s" % [StatIcons.short_number(drone.cargo), StatIcons.short_number(drone.def.collector_load)]
	_set_stat_row(4, StatBlock.Stat.ATTACK_SPEED, drone.status_text(), "What it is doing")
	_health_bar.value = clampf(drone.health.current / maxf(drone.max_health(), 1.0), 0.0, 1.0)
	_regen_label.text = ""
	_set_xp_chrome(0.0, 0, false, false)


func _clear_stat_rows() -> void:
	for i in mini(_stat_icons.size(), _stat_values.size()):
		_stat_icons[i].texture = null
		_stat_icons[i].tooltip_text = ""
		_stat_values[i].text = ""


func _show_building(building: Building) -> void:
	if building.def == null:
		_show_generic(building)
		return
	_right_col.visible = true
	_set_extra_column(false)
	_portrait.texture = BuildingIcons.icon_for_def(building.def, building.level)
	_portrait.tooltip_text = "%s Lv %d" % [building.def.display_name, building.level]
	_bind_building_stat_values(building)
	_bind_building_health(building)
	## Buildings show structure level on the badge; XP band stays empty (grey frame only).
	_set_xp_chrome(0.0, building.level, true, false)


func _set_xp_chrome(fill: float, level_value: int, show_badge: bool, runner_full: bool) -> void:
	_ensure_xp_chrome()
	if _xp_ring != null:
		_xp_ring.show_fill = fill > 0.0 or runner_full
		_xp_ring.progress = 1.0 if runner_full else fill
	if _level_badge == null:
		return
	_level_badge.visible = show_badge and level_value > 0
	if not _level_badge.visible:
		return
	_level_badge.add_theme_stylebox_override("panel", _level_badge_style(runner_full))
	if _level_label != null:
		_level_label.text = str(level_value)


func _bind_building_stat_values(building: Building) -> void:
	_clear_stat_rows()
	match building.def.kind:
		BuildingDef.Kind.TOWER:
			_set_stat_row(0, StatBlock.Stat.MELEE_DAMAGE, StatIcons.format_value(building.stats, StatBlock.Stat.RANGED_DAMAGE), "Damage")
			_set_stat_row(1, StatBlock.Stat.CRITICAL_CHANCE, StatIcons.format_value(building.stats, StatBlock.Stat.CRITICAL_CHANCE), "")
			_set_stat_row(2, StatBlock.Stat.DEFENSE, "Lv %d" % building.level, "Level")
			_set_stat_row(4, StatBlock.Stat.ATTACK_SPEED, StatIcons.format_value(building.stats, StatBlock.Stat.ATTACK_SPEED), "")
			_set_stat_row(5, StatBlock.Stat.ATTACK_RANGE, StatIcons.format_value(building.stats, StatBlock.Stat.ATTACK_RANGE), "")
			## WP-27 U-5: the chosen specialization with its researched value ("Frost -20 % speed";
			## none yet → "No spec"); the tooltip explains level, value and duration.
			_set_stat_row(3, TowerSpecText.icon_stat(building), TowerSpecText.stat_line(building),
				TowerSpecText.tooltip(building))
		BuildingDef.Kind.RESEARCH_CENTER:
			var hp := "%.0f / %.0f" % [building.health.current, building.max_health]
			_set_stat_row(0, StatBlock.Stat.MAX_HEALTH, hp, "Health")
			var research := ResearchCatalog.get_def(building.research_id)
			var running := "Idle" if research == null else "%s %s s" % [
				research.display_name, StatIcons.short_number(ceilf(building.research_left))
			]
			_set_stat_row(2, StatBlock.Stat.MAGIC_DAMAGE, running, "Running research")
			_set_stat_row(4, StatBlock.Stat.DEFENSE, "Lv %d / %d" % [building.level, building.def.max_level], "Level (= research tier)")
		BuildingDef.Kind.WALL:
			var hp := "%.0f / %.0f" % [building.health.current, building.max_health]
			_set_stat_row(0, StatBlock.Stat.MAX_HEALTH, hp, "Health")
			_set_stat_row(2, StatBlock.Stat.DEFENSE, _wall_shield_text(building), "Shield")
			_set_stat_row(4, StatBlock.Stat.DEFENSE, "Lv %d / %d" % [building.level, building.def.max_level], "Level")
		BuildingDef.Kind.CRYSTAL_MINE, BuildingDef.Kind.CRYSTAL_EXTRACTOR:
			var hp := "%.0f / %.0f" % [building.health.current, building.max_health]
			_set_stat_row(0, StatBlock.Stat.MAX_HEALTH, hp, "Health")
			var output := building.def.income_for_level(building.level)
			var rate := "%s / %ss" % [
				StatIcons.short_number(output),
				StatIcons.short_number(building.def.income_interval()),
			]
			_stat_icons[2].texture = BuildingIcons.crystal_icon()
			_stat_icons[2].tooltip_text = "Crystal output"
			_stat_values[2].text = rate
			_set_stat_row(4, StatBlock.Stat.DEFENSE, "%s %d / %d" % ["Tier" if building.def.is_tiered() else "Lv", building.level, building.def.max_level], "Level")
		BuildingDef.Kind.COLLECTOR_HUB:
			var hp := "%.0f / %.0f" % [building.health.current, building.max_health]
			_set_stat_row(0, StatBlock.Stat.MAX_HEALTH, hp, "Health")
			_stat_icons[2].texture = BuildingIcons.mineral_icon()
			_stat_icons[2].tooltip_text = "Drones of this player, and how many his Collector Hubs allow"
			_stat_values[2].text = "%d / %d drones" % [
				DroneFactory.count_for(get_tree(), building.owner_peer_id), DroneFactory.limit_for(get_tree(), building.owner_peer_id)
			]
		BuildingDef.Kind.HEAL_TOWER:
			var hp := "%.0f / %.0f" % [building.health.current, building.max_health]
			_set_stat_row(0, StatBlock.Stat.MAX_HEALTH, hp, "Health")
			var interval := building.current_heal_interval()
			_set_stat_row(1, StatBlock.Stat.HEALTH_REGENERATION, "%s HP / pulse" % StatIcons.short_number(building.current_heal_amount()), "Heal per pulse (one target); structures of a higher level get more")
			_set_stat_row(2, StatBlock.Stat.DEFENSE, "Lv %d / %d" % [building.level, building.def.max_level], "Level")
			_set_stat_row(3, StatBlock.Stat.ATTACK_SPEED, _heal_interval_text(interval), "Heal interval (pulses per second)")
			_set_stat_row(5, StatBlock.Stat.ATTACK_RANGE, HealTargetsText.radius_and_targets(building), HealTargetsText.tooltip(building))


## "0.83s (1.2/s)": seconds between Heal Tower pulses and pulses per second.
func _heal_interval_text(interval: float) -> String:
	if interval <= 0.0:
		return "—"
	return "%ss (%s/s)" % [StatIcons.two_decimals(interval), StatIcons.two_decimals(1.0 / interval)]


func _set_stat_row(index: int, stat: StatBlock.Stat, text: String, tooltip_override: String) -> void:
	if index < 0 or index >= _stat_icons.size() or index >= _stat_values.size():
		return
	_stat_icons[index].texture = StatIcons.icon(stat)
	_stat_icons[index].tooltip_text = tooltip_override if not tooltip_override.is_empty() else StatIcons.display_name(stat)
	_stat_values[index].text = text


func _wall_shield_text(building: Building) -> String:
	if building.max_shield > 0.0:
		return "%.0f / %.0f" % [building.shield.current, building.max_shield]
	## Wall shields come from the "wall_shield" research (WP-27); none before it.
	return "Research"


func _bind_building_health(building: Building) -> void:
	var maximum := building.max_health
	var current := building.health.current if building.health else 0.0
	var ratio := clampf(current / maximum, 0.0, 1.0) if maximum > 0.0 else 0.0
	_health_bar.value = ratio
	## Level lives on the portrait badge; keep the health-row caption empty for buildings.
	_regen_label.text = ""


func _bind_stat_values(sheet: StatSheet) -> void:
	var count := mini(PANEL_STATS.size(), _stat_values.size())
	for i in count:
		_stat_values[i].text = StatIcons.format_value(sheet, PANEL_STATS[i])
		if PANEL_STATS[i] == StatBlock.Stat.DEFENSE and i < _stat_icons.size():
			## WP-23: show the effective diminishing-returns reduction next to defense.
			var reduction := CombatDamage.defense_reduction(sheet.final_value(StatBlock.Stat.DEFENSE))
			_stat_icons[i].tooltip_text = "Defense — %d%% less damage taken" % int(
				roundf(reduction * 100.0)
			)


func _bind_health(unit: Unit) -> void:
	var maximum := unit.stats.final_value(StatBlock.Stat.MAX_HEALTH)
	var current := unit.health.current if unit.health else 0.0
	var ratio := clampf(current / maximum, 0.0, 1.0) if maximum > 0.0 else 0.0
	_health_bar.value = ratio
	var not_full := maximum > 0.0 and current < maximum - 0.001
	var regen := unit.stats.final_value(StatBlock.Stat.HEALTH_REGENERATION)
	if not_full and regen > 0.0:
		if is_equal_approx(regen, roundf(regen)):
			_regen_label.text = "+%d" % int(roundf(regen))
		else:
			_regen_label.text = "+%.1f" % regen
	else:
		_regen_label.text = ""

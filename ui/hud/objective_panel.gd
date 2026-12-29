class_name ObjectivePanel
extends PanelContainer
## Top centre of a match: the countdown / state in large letters and, with the hints switched on
## (settings), the next step and how to do it. The words come from MatchObjective.

const TITLE_COLOR := Color(0.96, 0.97, 0.99)
const URGENT_COLOR := Color(1.0, 0.45, 0.35)
const GOAL_COLOR := Color(0.98, 0.84, 0.4)
const HOW_COLOR := Color(0.8, 0.85, 0.9)
const PICTURE_SIZE := 44.0

var _title: Label
var _row: HBoxContainer
var _picture: TextureRect
var _goal: Label
var _how: Label


func _init() -> void:
	name = "ObjectivePanel"
	mouse_filter = MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.05, 0.06, 0.08, 0.88)
	box.set_corner_radius_all(10)
	box.content_margin_left = 18.0
	box.content_margin_right = 18.0
	box.content_margin_top = 6.0
	box.content_margin_bottom = 8.0
	add_theme_stylebox_override("panel", box)

	var column := VBoxContainer.new()
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 2)
	add_child(column)
	_title = _label(24, TITLE_COLOR)
	_title.name = "Title"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_title)
	_row = HBoxContainer.new()
	_row.name = "Step"
	_row.mouse_filter = MOUSE_FILTER_IGNORE
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.add_theme_constant_override("separation", 12)
	column.add_child(_row)
	_picture = TextureRect.new()
	_picture.custom_minimum_size = Vector2.ONE * PICTURE_SIZE
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.mouse_filter = MOUSE_FILTER_IGNORE
	_row.add_child(_picture)
	var texts := VBoxContainer.new()
	texts.mouse_filter = MOUSE_FILTER_IGNORE
	texts.add_theme_constant_override("separation", 0)
	_row.add_child(texts)
	_goal = _label(18, GOAL_COLOR)
	_goal.name = "Goal"
	texts.add_child(_goal)
	_how = _label(15, HOW_COLOR)
	_how.name = "How"
	texts.add_child(_how)


func _label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func show_objective(objective: MatchObjective.Objective) -> void:
	_title.text = objective.title
	_title.add_theme_color_override("font_color", URGENT_COLOR if objective.urgent else TITLE_COLOR)
	_row.visible = SettingsManager.hints and not objective.goal.is_empty()
	_goal.text = objective.goal if objective.step == 0 \
		else "%d / %d   %s" % [objective.step, MatchObjective.RUNNER_STEPS, objective.goal]
	_how.text = objective.how
	_picture.visible = not objective.building.is_empty()
	if _picture.visible:
		_picture.texture = BuildingIcons.icon_for(objective.building)
	## Shrinks again after a longer text; stays centred under the resource bar.
	reset_size()

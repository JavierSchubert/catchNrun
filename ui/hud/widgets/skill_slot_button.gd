class_name SkillSlotButton
extends Button
## One Hunter skill slot of the skill bar (WP-32, docs/progression_rework.README.md U-3):
## skill icon, cast-key badge, rank pips in the skill colour, a dark cooldown sweep that
## uncovers the icon clockwise from 12 o'clock, the seconds left in the middle and an accent
## frame while the effect runs. Everything is drawn in _draw on top of the Button frame, so
## the Button keeps click, hover and tooltip handling.

const NORMAL_STYLE: StyleBox = preload("res://ui/styles/button_normal_style.tres")
const HOVER_STYLE: StyleBox = preload("res://ui/styles/button_hover_style.tres")

const ICON_INSET := 8.0
const SWEEP_COLOR := Color(0.0, 0.0, 0.0, 0.66)
const SWEEP_SEGMENTS := 48
## Not learned: grey icon.
const LOCKED_TINT := Color(0.38, 0.38, 0.42, 1.0)
const KEY_BADGE_SIZE := Vector2(18.0, 18.0)
const KEY_BADGE_COLOR := Color(0.07, 0.07, 0.1, 0.92)
const KEY_FONT_SIZE := 13
const TIMER_FONT_SIZE := 22
const TEXT_COLOR := Color(0.96, 0.96, 0.98, 1.0)
const OUTLINE_COLOR := Color(0.0, 0.0, 0.0, 0.9)
const PIP_SIZE := Vector2(8.0, 4.0)
const PIP_GAP := 3.0
const PIP_EMPTY_COLOR := Color(0.22, 0.22, 0.27, 0.95)
const ACTIVE_FRAME_WIDTH := 3.0

var skill_icon: Texture2D
var key_label := ""
var accent := Color.WHITE
var rank := 0
var max_rank := 1
var cooldown_left := 0.0
var cooldown_total := 0.0
var active_left := 0.0
var castable := false


func _ready() -> void:
	text = ""
	icon = null
	focus_mode = Control.FOCUS_NONE
	add_theme_stylebox_override("normal", NORMAL_STYLE)
	add_theme_stylebox_override("hover", HOVER_STYLE)
	add_theme_stylebox_override("pressed", HOVER_STYLE)
	add_theme_stylebox_override("hover_pressed", HOVER_STYLE)
	add_theme_stylebox_override("disabled", NORMAL_STYLE)
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())


## One call per refresh; redraws only when something visible changed.
func show_state(
	p_icon: Texture2D,
	p_key: String,
	p_accent: Color,
	p_rank: int,
	p_max_rank: int,
	p_cooldown_left: float,
	p_cooldown_total: float,
	p_active_left: float,
	p_castable: bool
) -> void:
	var changed := p_icon != skill_icon or p_key != key_label or p_accent != accent \
		or p_rank != rank or p_max_rank != max_rank or p_castable != castable \
		or not is_equal_approx(p_cooldown_left, cooldown_left) \
		or not is_equal_approx(p_cooldown_total, cooldown_total) \
		or not is_equal_approx(p_active_left, active_left)
	skill_icon = p_icon
	key_label = p_key
	accent = p_accent
	rank = p_rank
	max_rank = maxi(p_max_rank, 1)
	cooldown_left = maxf(p_cooldown_left, 0.0)
	cooldown_total = maxf(p_cooldown_total, 0.0)
	active_left = maxf(p_active_left, 0.0)
	castable = p_castable
	disabled = not castable
	if changed:
		queue_redraw()


## Share of the cooldown still to run, 0 = ready, 1 = just cast.
static func cooldown_fraction(left: float, total: float) -> float:
	if left <= 0.0 or total <= 0.0:
		return 0.0
	return clampf(left / total, 0.0, 1.0)


## "8", "0.4" — whole seconds rounded up, tenths in the last second.
static func timer_text(seconds: float) -> String:
	if seconds <= 0.0:
		return ""
	if seconds < 1.0:
		return "%.1f" % seconds
	return str(int(ceilf(seconds)))


## Number in the middle of the slot: the effect time while it runs, else the cooldown.
func center_text() -> String:
	if active_left > 0.0:
		return timer_text(active_left)
	return timer_text(cooldown_left)


## Sweep outline: the slot centre, then points on the rect border from the current angle
## clockwise round to 12 o'clock. Empty when there is no cooldown.
static func sweep_polygon(rect: Rect2, fraction: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	if fraction <= 0.0:
		return points
	var share := minf(fraction, 0.999)
	var center := rect.get_center()
	var half := rect.size * 0.5
	var end_angle := -PI * 0.5 + TAU
	var start_angle := end_angle - share * TAU
	var steps := maxi(int(ceilf(SWEEP_SEGMENTS * share)), 2)
	points.append(center)
	for step in steps + 1:
		var angle := lerpf(start_angle, end_angle, float(step) / float(steps))
		var direction := Vector2(cos(angle), sin(angle))
		var reach_x := half.x / absf(direction.x) if absf(direction.x) > 0.0001 else INF
		var reach_y := half.y / absf(direction.y) if absf(direction.y) > 0.0001 else INF
		points.append(center + direction * minf(reach_x, reach_y))
	return points


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var icon_rect := Rect2(
		rect.position + Vector2(ICON_INSET, ICON_INSET),
		rect.size - Vector2(ICON_INSET * 2.0, ICON_INSET * 2.0 + PIP_SIZE.y + 2.0)
	)
	if skill_icon != null:
		var tint := LOCKED_TINT if rank <= 0 else Color.WHITE
		draw_texture_rect(skill_icon, _square_in(icon_rect), false, tint)
	var sweep := sweep_polygon(icon_rect, cooldown_fraction(cooldown_left, cooldown_total))
	if sweep.size() >= 3:
		draw_colored_polygon(sweep, SWEEP_COLOR)
	if active_left > 0.0:
		draw_rect(rect.grow(-ACTIVE_FRAME_WIDTH * 0.5), accent, false, ACTIVE_FRAME_WIDTH)
	_draw_key_badge()
	_draw_center_text(icon_rect)
	_draw_pips(rect)


func _square_in(rect: Rect2) -> Rect2:
	var side := minf(rect.size.x, rect.size.y)
	return Rect2(rect.get_center() - Vector2(side, side) * 0.5, Vector2(side, side))


func _draw_key_badge() -> void:
	if key_label.is_empty():
		return
	var badge := Rect2(Vector2(3.0, 3.0), KEY_BADGE_SIZE)
	draw_rect(badge, KEY_BADGE_COLOR)
	draw_rect(badge, accent, false, 1.0)
	var font := get_theme_default_font()
	var baseline := badge.position.y + (badge.size.y + font.get_ascent(KEY_FONT_SIZE) \
		- font.get_descent(KEY_FONT_SIZE)) * 0.5
	draw_string(font, Vector2(badge.position.x, baseline), key_label,
		HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, KEY_FONT_SIZE, TEXT_COLOR)


func _draw_center_text(icon_rect: Rect2) -> void:
	var label := center_text()
	if label.is_empty():
		return
	var font := get_theme_default_font()
	var color := accent.lightened(0.35) if active_left > 0.0 else TEXT_COLOR
	var baseline := icon_rect.get_center().y + (font.get_ascent(TIMER_FONT_SIZE) \
		- font.get_descent(TIMER_FONT_SIZE)) * 0.5
	var origin := Vector2(icon_rect.position.x, baseline)
	draw_string_outline(font, origin, label, HORIZONTAL_ALIGNMENT_CENTER, icon_rect.size.x,
		TIMER_FONT_SIZE, 4, OUTLINE_COLOR)
	draw_string(font, origin, label, HORIZONTAL_ALIGNMENT_CENTER, icon_rect.size.x,
		TIMER_FONT_SIZE, color)


func _draw_pips(rect: Rect2) -> void:
	var row_width := max_rank * PIP_SIZE.x + (max_rank - 1) * PIP_GAP
	var x := rect.get_center().x - row_width * 0.5
	var y := rect.end.y - ICON_INSET * 0.5 - PIP_SIZE.y
	for index in max_rank:
		var color := accent if index < rank else PIP_EMPTY_COLOR
		draw_rect(Rect2(Vector2(x, y), PIP_SIZE), color)
		x += PIP_SIZE.x + PIP_GAP

class_name SkillEffects
extends Node2D
## World presentation of the Hunter's running skills (WP-32), so every player can READ what the
## Hunter is doing. Pure presentation: it only reads the replicated Unit.skill_active /
## skill_loadout (through Unit.skill_effect_left), so host and clients draw the same thing.
## Child of the Hunter unit, so fog / visibility hide it together with the unit.
##
##   Sprint   faint afterimages of the Hunter sprite behind him
##   Breaker  the sword glows orange until the strike is used (HunterWeapon.set_glow)
##   Frenzy   a pulsing red aura
##   Plunder  light blue crystal sparks circling him
##   Phase    the unit already draws him see-through; a soft pale shimmer ring on top
##   Seek     nothing for other peers (the caster's reveal ring is SeekOverlay, local only)
## Plus a small row of status icons (SkillIcons) above the name for every running effect.
## Cheap: one _process per Hunter reading five floats; layers only redraw while visible;
## the afterimage trail is a fixed ring buffer (no per-frame allocations).

enum Kind { SPRINT, FRENZY, PLUNDER, PHASE }

## Effects with a world layer / icon, in icon order. Seek is deliberately missing.
const SHOWN_SKILLS: Array[int] = [
	HunterSkills.Index.SPRINT,
	HunterSkills.Index.BREAKER,
	HunterSkills.Index.FRENZY,
	HunterSkills.Index.PLUNDER,
	HunterSkills.Index.PHASE,
]

const FRENZY_COLOR := Color(0.95, 0.18, 0.12, 1.0)
const PLUNDER_COLOR := Color(0.45, 0.88, 1.0, 1.0)
const PHASE_COLOR := Color(0.85, 0.92, 1.0, 1.0)
const AURA_RADIUS := 30.0
const SPARK_COUNT := 4
const SPARK_ORBIT := 26.0
const SPARK_SIZE := 4.0
const TRAIL_LENGTH := 5
const TRAIL_STEP_SECONDS := 0.05
const TRAIL_ALPHA := 0.32
## Status icon row: always just above the NameLabel. The label is not at a fixed height: a
## bigger body lifts name and health bar (Unit._apply_body_size, the Hunter), so the row follows
## the label instead of a constant (it used to sit inside the Hunter's health bar).
const ICON_SIZE := 18.0
const ICON_GAP := 3.0
## Free space between the icon backdrop and the top of the name label.
const ICON_LABEL_GAP := 4.0
## Fallback when there is no name label (tests with a bare unit): unit.tscn's default.
const ICON_ROW_Y := -116.0
const ICON_BACKDROP := Color(0.05, 0.05, 0.08, 0.7)

var _unit: Unit
var _weapon: Node
var _layers: Dictionary = {} ## Kind -> EffectLayer
var _icons: StatusIconRow
var _time := 0.0
var _breaker_glow := false
## Afterimage ring buffer (global positions), filled while Sprint runs.
var _trail := PackedVector2Array()
var _trail_head := 0
var _trail_count := 0
var _trail_clock := 0.0


func _ready() -> void:
	name = "SkillEffects"
	_unit = get_parent() as Unit
	## Under the sprite (aura, afterimages); the icon row raises itself back above.
	z_as_relative = true
	z_index = -1
	_trail.resize(TRAIL_LENGTH)
	for kind in [Kind.SPRINT, Kind.FRENZY, Kind.PLUNDER, Kind.PHASE]:
		var layer := EffectLayer.new()
		layer.kind = kind
		layer.effects = self
		layer.name = "Layer%s" % Kind.keys()[kind].capitalize()
		layer.visible = false
		add_child(layer)
		_layers[kind] = layer
	_icons = StatusIconRow.new()
	_icons.name = "StatusIcons"
	_icons.z_as_relative = true
	_icons.z_index = 3
	_icons.position = Vector2(0.0, icon_row_y())
	_icons.visible = false
	add_child(_icons)
	if _unit != null:
		_weapon = _unit.get_node_or_null(Unit.WEAPON_NODE)


func _process(delta: float) -> void:
	_time += delta
	refresh(delta)


## Reads the unit's skill state and shows / hides every layer and icon. Called each frame;
## tests call it directly with delta 0.
func refresh(delta: float = 0.0) -> void:
	var alive := _unit != null and is_instance_valid(_unit) and _unit.is_alive()
	var sprint := alive and _left(HunterSkills.Index.SPRINT) > 0.0
	var breaker := alive and _left(HunterSkills.Index.BREAKER) > 0.0
	var frenzy := alive and _left(HunterSkills.Index.FRENZY) > 0.0
	var plunder := alive and _left(HunterSkills.Index.PLUNDER) > 0.0
	var phase := alive and _left(HunterSkills.Index.PHASE) > 0.0
	_tick_trail(sprint, delta)
	_show(Kind.SPRINT, sprint and _trail_count > 1)
	_show(Kind.FRENZY, frenzy)
	_show(Kind.PLUNDER, plunder)
	_show(Kind.PHASE, phase)
	_set_breaker_glow(breaker)
	var mask := 0
	if alive:
		for bit in SHOWN_SKILLS.size():
			if _left(SHOWN_SKILLS[bit]) > 0.0:
				mask |= 1 << bit
	_icons.set_mask(mask)
	if mask != 0:
		_icons.position.y = icon_row_y()


## Centre height of the status icon row (unit space): above the name label, whose offsets
## already include the body-size lift. The backdrop is drawn 1.5 px around each icon.
func icon_row_y() -> float:
	if _unit == null or not is_instance_valid(_unit) or _unit.name_label == null:
		return ICON_ROW_Y
	return _unit.name_label.offset_top - ICON_LABEL_GAP - 1.5 - ICON_SIZE * 0.5


## Pool skill ids whose effect runs right now, in icon order (status icon row).
func running_skill_ids() -> Array[int]:
	return _icons.running.duplicate() if _icons != null else []


func layer(kind: Kind) -> Node2D:
	return _layers.get(kind) as Node2D


func is_breaker_glowing() -> bool:
	return _breaker_glow


func time() -> float:
	return _time


func _left(skill_id: int) -> float:
	return _unit.skill_effect_left(skill_id) if _unit != null else 0.0


func _show(kind: Kind, on: bool) -> void:
	var target := _layers.get(kind) as Node2D
	if target == null:
		return
	if target.visible != on:
		target.visible = on
	if on:
		target.queue_redraw()


func _set_breaker_glow(on: bool) -> void:
	if on == _breaker_glow:
		return
	_breaker_glow = on
	if _weapon != null and _weapon.has_method("set_glow"):
		_weapon.call("set_glow", on)


## Sprint afterimages: sample the global position every TRAIL_STEP_SECONDS into a ring buffer.
func _tick_trail(sprint: bool, delta: float) -> void:
	if not sprint or _unit == null:
		_trail_count = 0
		_trail_clock = 0.0
		return
	if _trail_count == 0:
		_push_trail(_unit.global_position)
		return
	_trail_clock += delta
	if _trail_clock >= TRAIL_STEP_SECONDS:
		_trail_clock = 0.0
		_push_trail(_unit.global_position)


func _push_trail(point: Vector2) -> void:
	_trail[_trail_head] = point
	_trail_head = (_trail_head + 1) % TRAIL_LENGTH
	_trail_count = mini(_trail_count + 1, TRAIL_LENGTH)


## Oldest-first sample `index` (0 … _trail_count - 1) of the trail, in global space.
func trail_point(index: int) -> Vector2:
	var start := (_trail_head - _trail_count + TRAIL_LENGTH) % TRAIL_LENGTH
	return _trail[(start + index) % TRAIL_LENGTH]


func trail_count() -> int:
	return _trail_count


func unit() -> Unit:
	return _unit


## One world effect; draws by kind. Hidden layers cost nothing.
class EffectLayer:
	extends Node2D

	var kind := 0
	var effects: SkillEffects
	## Reused for every Plunder spark (no per-frame allocation).
	var _diamond := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])

	func _draw() -> void:
		if effects == null:
			return
		var t := effects.time()
		match kind:
			SkillEffects.Kind.SPRINT:
				_draw_afterimages()
			SkillEffects.Kind.FRENZY:
				var pulse := 0.5 + 0.5 * sin(t * 9.0)
				var color := SkillEffects.FRENZY_COLOR
				draw_circle(Vector2.ZERO, SkillEffects.AURA_RADIUS + 3.0 * pulse,
					Color(color, 0.05 + 0.07 * pulse))
				draw_arc(Vector2.ZERO, SkillEffects.AURA_RADIUS + 3.0 * pulse, 0.0, TAU, 32,
					Color(color, 0.45 + 0.35 * pulse), 2.0, true)
			SkillEffects.Kind.PLUNDER:
				for i in SkillEffects.SPARK_COUNT:
					var angle := t * 2.4 + TAU * float(i) / float(SkillEffects.SPARK_COUNT)
					var center := Vector2(cos(angle), sin(angle) * 0.6) * SkillEffects.SPARK_ORBIT
					var twinkle := 0.6 + 0.4 * sin(t * 7.0 + float(i) * 1.7)
					_draw_diamond(center, SkillEffects.SPARK_SIZE * twinkle,
						Color(SkillEffects.PLUNDER_COLOR, 0.9))
			SkillEffects.Kind.PHASE:
				var wave := 0.5 + 0.5 * sin(t * 5.0)
				draw_arc(Vector2.ZERO, SkillEffects.AURA_RADIUS - 2.0 + 4.0 * wave, 0.0, TAU, 32,
					Color(SkillEffects.PHASE_COLOR, 0.25 + 0.25 * wave), 1.5, true)

	func _draw_diamond(center: Vector2, size: float, color: Color) -> void:
		_diamond[0] = center + Vector2(0.0, -size)
		_diamond[1] = center + Vector2(size * 0.7, 0.0)
		_diamond[2] = center + Vector2(0.0, size)
		_diamond[3] = center + Vector2(-size * 0.7, 0.0)
		draw_colored_polygon(_diamond, color)

	func _draw_afterimages() -> void:
		var owner_unit := effects.unit()
		if owner_unit == null or owner_unit.sprite == null or owner_unit.sprite.texture == null:
			return
		var sprite := owner_unit.sprite
		var texture := sprite.texture
		var size := texture.get_size()
		var origin := -size * 0.5 + sprite.offset if sprite.centered else sprite.offset
		var count := effects.trail_count()
		var current := owner_unit.global_position
		## Oldest = faintest; the newest sample sits on the Hunter and is skipped.
		for i in count - 1:
			var local := effects.trail_point(i) - current + sprite.position
			if local.length_squared() < 16.0:
				continue
			var alpha := SkillEffects.TRAIL_ALPHA * float(i + 1) / float(count)
			var flip := -1.0 if sprite.flip_h else 1.0
			draw_set_transform(local, 0.0, Vector2(sprite.scale.x * flip, sprite.scale.y))
			draw_texture(texture, origin, Color(1.0, 1.0, 1.0, alpha))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Small icons for the running effects, centred above the name label.
class StatusIconRow:
	extends Node2D

	## Pool skill ids shown, in SHOWN_SKILLS order; rebuilt only when the mask changes.
	var running: Array[int] = []
	var _mask := 0

	func set_mask(mask: int) -> void:
		if mask == _mask:
			return
		_mask = mask
		running.clear()
		for bit in SkillEffects.SHOWN_SKILLS.size():
			if mask & (1 << bit):
				running.append(SkillEffects.SHOWN_SKILLS[bit])
		visible = not running.is_empty()
		queue_redraw()

	func _draw() -> void:
		var count := running.size()
		if count == 0:
			return
		var step := SkillEffects.ICON_SIZE + SkillEffects.ICON_GAP
		var x := -(step * count - SkillEffects.ICON_GAP) * 0.5
		var half := SkillEffects.ICON_SIZE * 0.5
		for skill_id in running:
			var skill := HunterSkills.def(skill_id)
			var rect := Rect2(Vector2(x, -half), Vector2(SkillEffects.ICON_SIZE, SkillEffects.ICON_SIZE))
			draw_rect(rect.grow(1.5), SkillEffects.ICON_BACKDROP)
			if skill != null:
				var icon := SkillIcons.icon_for(skill.id)
				if icon != null:
					draw_texture_rect(icon, rect, false)
			x += step

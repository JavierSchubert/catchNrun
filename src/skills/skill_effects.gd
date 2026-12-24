class_name SkillEffects
extends Node2D
## World presentation of the Hunter's running skills (WP-32), so every player can READ what the
## Hunter is doing. Pure presentation: it only reads the replicated Unit.skill_active /
## skill_loadout (through Unit.skill_effect_left), so host and clients draw the same thing.
## Child of the Hunter unit, so fog / visibility hide it together with the unit.
##
## This node draws what lies flat: the rings on the ground (Frenzy red, Phase pale) and a small row
## of status icons (SkillIcons) above the name for every running effect. What happens on the
## Hunter's body (Sprint streak, Breaker glow, Plunder crystals) is UnitEffects on his 3D model.
## Seek shows nothing to other peers (the caster's reveal ring is SeekOverlay, local only).
## Cheap: one _process per Hunter reading five floats; rings only redraw while visible.

enum Kind { FRENZY, PHASE }

## Effects with an icon, in icon order. Seek is deliberately missing.
const SHOWN_SKILLS: Array[int] = [
	HunterSkills.Index.SPRINT,
	HunterSkills.Index.BREAKER,
	HunterSkills.Index.FRENZY,
	HunterSkills.Index.PLUNDER,
	HunterSkills.Index.PHASE,
]

const FRENZY_COLOR := Color(0.95, 0.18, 0.12, 1.0)
const PHASE_COLOR := Color(0.85, 0.92, 1.0, 1.0)
## The rings reach out from under the model.
const AURA_RADIUS := 60.0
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
var _layers: Dictionary = {} ## Kind -> RingLayer
var _icons: StatusIconRow
var _time := 0.0


func _ready() -> void:
	name = "SkillEffects"
	_unit = get_parent() as Unit
	## Under the unit's own drawing; the icon row raises itself back above.
	z_as_relative = true
	z_index = -1
	for kind in Kind.values():
		var layer := RingLayer.new()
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


func _process(delta: float) -> void:
	_time += delta
	refresh()


## Reads the unit's skill state and shows / hides every ring and icon.
func refresh() -> void:
	var alive := _unit != null and is_instance_valid(_unit) and _unit.is_alive()
	_show(Kind.FRENZY, alive and _left(HunterSkills.Index.FRENZY) > 0.0)
	_show(Kind.PHASE, alive and _left(HunterSkills.Index.PHASE) > 0.0)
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


## A ring on the ground; draws by kind. Hidden rings cost nothing.
class RingLayer:
	extends Node2D

	var kind := 0
	var effects: SkillEffects

	func _draw() -> void:
		if effects == null:
			return
		var t := effects.time()
		match kind:
			SkillEffects.Kind.FRENZY:
				var pulse := 0.5 + 0.5 * sin(t * 9.0)
				var color := SkillEffects.FRENZY_COLOR
				draw_circle(Vector2.ZERO, SkillEffects.AURA_RADIUS + 6.0 * pulse,
					Color(color, 0.05 + 0.07 * pulse))
				draw_arc(Vector2.ZERO, SkillEffects.AURA_RADIUS + 6.0 * pulse, 0.0, TAU, 48,
					Color(color, 0.45 + 0.35 * pulse), 4.0, true)
			SkillEffects.Kind.PHASE:
				var wave := 0.5 + 0.5 * sin(t * 5.0)
				draw_arc(Vector2.ZERO, SkillEffects.AURA_RADIUS - 4.0 + 8.0 * wave, 0.0, TAU, 48,
					Color(SkillEffects.PHASE_COLOR, 0.25 + 0.25 * wave), 3.0, true)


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

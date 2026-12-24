class_name UnitModel
extends EntityModel
## Hunter or Runner in 3D. Everything is derived from what every peer already knows about the
## Unit: its movement, health, skills and the HunterWeapon swing.

## The five looks of the lobby (sprite_index 0-4) per role.
const HUNTERS: Array[StringName] = [&"hunter_guardian", &"hunter_specter", &"hunter_archon", &"hunter_phaseblade", &"hunter_conduit"]
const RUNNERS: Array[StringName] = [&"runner_core", &"runner_arc", &"runner_shield", &"runner_orbit", &"runner_spire"]
const HUNTER_SIZE := 0.85
const RUNNER_SIZE := 0.8
## Game px per second below which a unit counts as standing.
const STANDING_SPEED := 14.0
## Speed at which the walk animation fits the ground at normal speed.
const STRIDE_SPEED := 220.0
## A Runner this much faster than his normal speed is in a Dodge Roll.
const DODGE_FACTOR := 1.7
const TURN_SPEED := 14.0
## Seconds a fallen unit stays on the ground.
const FALLEN_SECONDS := 2.6

var unit: Unit
## Structures the unit may be working on (filled by EntityModels).
var structures: Array = []
var effects: UnitEffects

var _last_place := Vector2.ZERO
var _velocity := Vector2.ZERO
var _yaw := 0.0
var _wanted_yaw := 0.0
var _last_health := 0.0
var _last_timers := []
var _second_blade := false
var _fallen := -1.0
var _was_shown := false
var _outline_color := Color(0, 0, 0, 0)


static func create(p_unit: Unit) -> UnitModel:
	var model := UnitModel.new()
	var look := clampi(int((GameManager.players.get(p_unit.peer_id, {}) as Dictionary).get("sprite_index", 0)), 0, 4)
	var hunter := p_unit.role() == RoleConfig.Role.HUNTER
	model.unit = p_unit
	model.setup(p_unit, (HUNTERS if hunter else RUNNERS)[look], HUNTER_SIZE if hunter else RUNNER_SIZE)
	return model


func setup(p_entity: Node2D, model_name: StringName, size := 1.0) -> void:
	super(p_entity, model_name, size)
	_last_place = unit.global_position
	_last_health = unit.health.current
	_last_timers = _skill_timers()
	place_at(_last_place)
	## The 2D figure and its sword stay out of the picture on the ground.
	unit.sprite.visibility_layer = WorldView.ART_LAYER
	var weapon := unit.get_node_or_null(Unit.WEAPON_NODE) as HunterWeapon
	if weapon != null:
		weapon.visibility_layer = WorldView.ART_LAYER
		weapon.swung.connect(_on_swung)
	if unit.role() == RoleConfig.Role.HUNTER:
		effects = UnitEffects.new()
		add_child(effects)
		effects.setup(unit, view)
	view.play(&"idle")


func release() -> void:
	super()
	if not is_instance_valid(unit):
		return
	if effects != null:
		effects.release()
	var icons := _status_icons()
	if icons != null:
		icons.top_level = false
		icons.visibility_layer = 1
		icons.position.x = 0.0


func follow(delta: float, on_screen: bool) -> void:
	super(delta, on_screen)
	if not unit.is_alive():
		_fall(delta)
		return
	_fallen = -1.0
	visible = unit.visible
	var place := unit.global_position
	if not visible:
		_last_place = place
		_was_shown = false
		return
	var step := place - _last_place
	_last_place = place
	if not _was_shown or step.length() > Unit.SNAP_DISTANCE:
		## Just came into view or was moved: no walking across the map.
		step = Vector2.ZERO
		_velocity = Vector2.ZERO
	_was_shown = true
	if delta > 0.0:
		_velocity = _velocity.lerp(step / delta, 1.0 - exp(-14.0 * delta))
	place_at(place)
	var speed := _velocity.length()
	if speed > STANDING_SPEED and (_busy <= 0.0 or not _is_attacking()):
		_wanted_yaw = yaw_to(_velocity)
	_react()
	if _busy <= 0.0:
		_play_base(speed)
	_yaw = lerp_angle(_yaw, _wanted_yaw, 1.0 - exp(-TURN_SPEED * delta))
	view.rotation.y = _yaw
	shade(1.0, unit.sprite.self_modulate, delta)
	_refresh_outline()
	if effects != null:
		effects.follow(delta)


## Models look along +Z, which is down on the 2D map.
static func yaw_to(direction: Vector2) -> float:
	return atan2(direction.x, direction.y)


func place_chrome(viewport: Viewport, camera: Camera2D) -> void:
	super(viewport, camera)
	var icons := _status_icons()
	if icons == null or not visible or not icons.visible:
		return
	icons.top_level = true
	icons.visibility_layer = WorldView.CHROME_LAYER
	icons.position = unit.name_label.position + Vector2(unit.name_label.size.x * 0.5,
		-SkillEffects.ICON_LABEL_GAP - 1.5 - SkillEffects.ICON_SIZE * 0.5)


func _status_icons() -> Node2D:
	return unit.get_node_or_null(^"SkillEffects/StatusIcons") as Node2D


## One-shot animations for what changed since the last frame.
func _react() -> void:
	var health := unit.health.current
	var hurt := health < _last_health - 0.01
	_last_health = health
	var cast := false
	## Both count down; a jump up is a cast (the sandbox can switch cooldowns off).
	var timers := _skill_timers()
	for i in timers.size():
		if i < _last_timers.size() and timers[i] > _last_timers[i] + 0.2:
			cast = true
	_last_timers = timers
	if _busy > 0.0:
		return
	if unit.role() == RoleConfig.Role.RUNNER and _velocity.length() > unit.movement.speed * DODGE_FACTOR:
		play_once(&"dodge", 1.2)
	elif cast:
		play_once(&"cast", 1.6)
	elif hurt and _velocity.length() <= STANDING_SPEED:
		play_once(&"hit")


func _skill_timers() -> Array:
	return Array(unit.skill_cooldowns) + Array(unit.skill_active)


func _play_base(speed: float) -> void:
	if speed > STANDING_SPEED:
		var moving := &"move"
		if unit.role() == RoleConfig.Role.HUNTER:
			moving = &"sprint" if unit.skill_effect_left(HunterSkills.Index.SPRINT) > 0.0 else &"walk"
		view.play(moving, clampf(speed / STRIDE_SPEED, 0.6, 1.7))
		return
	var work := _work() if unit.role() == RoleConfig.Role.RUNNER else null
	if work != null:
		_wanted_yaw = yaw_to(work.global_position - unit.global_position)
	view.play(&"build" if work != null else &"idle")


## The own structure next to this Runner that is going up or being repaired.
func _work() -> Building:
	for model: StructureModel in structures:
		var building := model.building
		if building == null or not is_instance_valid(building) or building.owner_peer_id != unit.peer_id:
			continue
		if building.state != Building.State.UNDER_CONSTRUCTION and not model.is_gaining_health():
			continue
		if RepairSkill.in_range(unit, building):
			return building
	return null


func _is_attacking() -> bool:
	return view.current_animation() in [&"attack_a", &"attack_b", &"heavy"]


func _on_swung(target: Vector2, _duration: float) -> void:
	if not visible or not unit.is_alive():
		return
	if target.distance_squared_to(unit.global_position) > 1.0:
		_wanted_yaw = yaw_to(target - unit.global_position)
	_second_blade = not _second_blade
	var animation := &"attack_b" if _second_blade else &"attack_a"
	if unit.skill_effect_left(HunterSkills.Index.BREAKER) > 0.0:
		animation = &"heavy"
	## Never longer than the time to the next strike.
	play_once(animation, maxf(view.length_of(animation) / maxf(unit.attack.attack_interval, 0.05), 1.0))


## Eliminated: fall where it stood (if anyone could see it), lie there, go.
func _fall(delta: float) -> void:
	if _fallen < 0.0:
		_fallen = 0.0
		visible = _was_shown
		play_once(&"death")
	_fallen += delta
	if _fallen > FALLEN_SECONDS:
		visible = false


func _refresh_outline() -> void:
	var color := Color(unit.selection_affinity_color(GameManager.local_peer_id()), 0.55 * unit.sprite.self_modulate.a)
	if not color.is_equal_approx(_outline_color):
		_outline_color = color
		view.set_shader_value(&"team_color", color)

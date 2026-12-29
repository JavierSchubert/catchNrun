class_name UnitModel
extends EntityModel
## Hunter or Runner in 3D. Everything is derived from what every peer already knows about the
## Unit: its movement, health, skills and Unit.swung.

## The five models per role, level 1 first; each has a light and a dark skin (SkinProgress).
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
## The Runner's build beam: colour of his own glow (cells for the sizes).
const BEAM_COLOR := Color(0.12, 0.77, 0.94, 0.95)
const DIG_COLOR := Color(0.72, 0.4, 1.0, 0.95)
const BEAM_HEIGHT := 0.5
const BEAM_START := 0.24
## A cliff jump: how far (cells) he rises above the straight line from edge to edge.
const HOP_HEIGHT := 1.0

var unit: Unit
## The skin this model shows; EntityModels replaces it when the player picks another one.
var look := 0
var effects: UnitEffects
## Runner only: runs to the structure he is working on.
var beam: EnergyBeam

var _last_place := Vector2.ZERO
var _velocity := Vector2.ZERO
var _yaw := 0.0
var _wanted_yaw := 0.0
var _last_health := 0.0
var _last_timers := []
var _left_blade := false
## Runner: what he is working on in this frame.
var _work: StructureModel
## Runner: the deposit he is digging at in this frame.
var _dig: MineralDeposit
var _beam_clock := 0.0
var _fallen := -1.0
## Runner: the cliff he is jumping over, and how long it still takes.
var _hop_from := Vector2.ZERO
var _hop_to := Vector2.ZERO
var _hop_left := 0.0
var _was_shown := false
var _outline_color := Color(0, 0, 0, 0)


static func create(p_unit: Unit) -> UnitModel:
	var model := UnitModel.new()
	var look := p_unit.look()
	var hunter := p_unit.role() == RoleConfig.Role.HUNTER
	model.unit = p_unit
	model.look = look
	model.setup(p_unit, model_name(look, p_unit.role()), (HUNTER_SIZE if hunter else RUNNER_SIZE) * p_unit.config.model_size)
	return model


static func model_name(p_look: int, role: int) -> StringName:
	return (HUNTERS if role == RoleConfig.Role.HUNTER else RUNNERS)[SkinProgress.model_of(p_look)]


static func color_set(p_look: int) -> StringName:
	return &"dark" if SkinProgress.is_dark(p_look) else &"light"


func setup(p_entity: Node2D, p_model: StringName, size := 1.0) -> void:
	super(p_entity, p_model, size)
	view.wear(color_set(look))
	_last_place = unit.global_position
	_last_health = unit.health.current
	_last_timers = _skill_timers()
	place_at(_last_place)
	if unit.role() == RoleConfig.Role.HUNTER:
		unit.swung.connect(_on_swung)
		effects = UnitEffects.new()
		add_child(effects)
		effects.setup(unit, view)
	else:
		beam = EnergyBeam.new()
		beam.width = 0.045
		beam.start_glow = 0.1
		beam.end_glow = 0.2
		add_child(beam)
		unit.jumped.connect(_on_jumped)
	view.play(&"idle")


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
		if beam != null:
			beam.hold(1.0, false)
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
	if _hop_left > 0.0:
		_hop_left -= delta
		position.y = _hop_height(place)
	var speed := _velocity.length()
	if speed > STANDING_SPEED and (_busy <= 0.0 or not _is_attacking()):
		_wanted_yaw = yaw_to(_velocity)
	_react()
	if beam != null:
		_dig = _find_dig()
		_work = _find_work() if _dig == null else null
	if _busy <= 0.0:
		_play_base(speed)
	_yaw = lerp_angle(_yaw, _wanted_yaw, 1.0 - exp(-TURN_SPEED * delta))
	view.rotation.y = _yaw
	shade(1.0, unit.appearance(), delta)
	_refresh_outline()
	if effects != null:
		effects.follow(delta)
	if beam != null:
		_follow_beam(delta)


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
	var work := _work if unit.role() == RoleConfig.Role.RUNNER else null
	if work != null:
		_wanted_yaw = yaw_to(work.building.global_position - unit.global_position)
	elif _dig != null:
		_wanted_yaw = yaw_to(_dig.global_position - unit.global_position)
	view.play(&"build" if work != null or _dig != null else &"idle")


func _find_dig() -> MineralDeposit:
	if unit.mining_progress <= 0.0:
		return null
	for node: MineralDeposit in get_tree().get_nodes_in_group(MineralDeposit.GROUP):
		if node.visible and MineralMining.in_range(unit, node):
			return node
	return null


## The own structure next to this Runner that is going up, being upgraded or being repaired.
func _find_work() -> StructureModel:
	for model: StructureModel in structures:
		var building := model.building
		if building == null or not is_instance_valid(building) or building.owner_peer_id != unit.peer_id or not model.visible:
			continue
		if building.is_under_construction():
			if BuildOrder.gap_to_rect(unit.global_position, unit.config.body_radius, building.world_rect()) <= BuildOrder.REACH:
				return model
		elif model.is_being_repaired() and RepairSkill.in_range(unit, building):
			return model
	return null


## From the edge of his body to the nearest side of the structure, as high as it has been built,
## slowly wandering along that side.
func _follow_beam(delta: float) -> void:
	if _work == null and _dig == null:
		beam.hold(delta, false)
		return
	_beam_clock += delta
	if _dig != null:
		var away := unit.global_position.direction_to(_dig.global_position)
		var tip := _dig.global_position + away.orthogonal() * sin(_beam_clock * 3.1) * MineralDeposit.RADIUS * 0.4
		beam.hold(delta, true, ModelView.to_world(unit.global_position + away * ModelView.CELL * BEAM_START, position.y + BEAM_HEIGHT),
			ModelView.to_world(tip, position.y + 0.45 + 0.2 * sin(_beam_clock * 2.2)), DIG_COLOR)
		return
	var building := _work.building
	var rect := building.world_rect()
	rect = rect.grow(-0.22 * rect.size.x)
	var here := unit.global_position
	var spot := here.clamp(rect.position, rect.end)
	var side := (building.global_position - here).normalized().orthogonal()
	spot += side * sin(_beam_clock * 2.3) * rect.size.x * 0.3
	var built := building.progress_ratio if building.state == Building.State.UNDER_CONSTRUCTION else 0.5 + 0.3 * sin(_beam_clock * 1.7)
	var start := ModelView.to_world(here, position.y + BEAM_HEIGHT) + ModelView.to_world(here.direction_to(spot) * ModelView.CELL * BEAM_START)
	beam.hold(delta, true, start, ModelView.to_world(spot, _work.position.y + _work.top * lerpf(0.12, 0.7, built)), BEAM_COLOR)


func _is_attacking() -> bool:
	return view.current_animation() in [&"attack_a", &"attack_b"]


## The dodge roll doubles as the somersault over the edge.
func _on_jumped(from: Vector2, to: Vector2, seconds: float) -> void:
	if not visible or not unit.is_alive():
		return
	_hop_from = from
	_hop_to = to
	## A client's model follows a little later than the host's position.
	_hop_left = seconds + 0.15
	_wanted_yaw = yaw_to(to - from)
	play_once(&"dodge", view.length_of(&"dodge") / maxf(seconds, 0.05))


## An arc from edge to edge by how far he has come, never inside the cliff.
func _hop_height(place: Vector2) -> float:
	var way := _hop_to - _hop_from
	var share := clampf((place - _hop_from).dot(way) / maxf(way.length_squared(), 1.0), 0.0, 1.0)
	return maxf(lerpf(WorldView.height_at(_hop_from), WorldView.height_at(_hop_to), share), position.y) \
		+ HOP_HEIGHT * 4.0 * share * (1.0 - share)


func _on_swung(target: Vector2, _duration: float) -> void:
	if not visible or not unit.is_alive():
		return
	if target.distance_squared_to(unit.global_position) > 1.0:
		_wanted_yaw = yaw_to(target - unit.global_position)
	## Always in turn: left, right, left ...
	_left_blade = not _left_blade
	var animation := &"attack_b" if _left_blade else &"attack_a"
	## Never longer than the time to the next strike.
	var speed := maxf(view.length_of(animation) / maxf(unit.attack.attack_interval, 0.05), 1.0)
	play_once(animation, speed)
	effects.slash(_left_blade, view.length_of(animation) / speed)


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
	var color := Color(unit.selection_affinity_color(GameManager.local_peer_id()), 0.55 * unit.appearance().a)
	if not color.is_equal_approx(_outline_color):
		_outline_color = color
		view.set_shader_value(&"team_color", color)

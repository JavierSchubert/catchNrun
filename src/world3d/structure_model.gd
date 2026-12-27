class_name StructureModel
extends EntityModel
## A structure, the Item Shop or a remembered structure ("ghost") in 3D.

const MODELS := {
	BuildingDef.Kind.WALL: &"wall",
	BuildingDef.Kind.TOWER: &"tower",
	BuildingDef.Kind.CRYSTAL_MINE: &"crystal_mine",
	BuildingDef.Kind.HEAL_TOWER: &"heal_tower",
	BuildingDef.Kind.RESEARCH_CENTER: &"research_center",
	BuildingDef.Kind.CRYSTAL_EXTRACTOR: &"crystal_extractor",
	BuildingDef.Kind.COLLECTOR_HUB: &"collector_hub",
}
const SHOP := &"item_shop"
## Remembered structures look pale and dark: known, but not seen right now.
const GHOST_TINT := Color(0.72, 0.8, 1.0)
const DUMMY_TINT := Color(1.0, 0.72, 0.45)
const HIT_PAUSE := 0.5
## Seconds a structure counts as being repaired after its health went up, and the longest pause
## between two rises of a repair: Heal Towers and regeneration work in slower pulses.
const GAIN_SECONDS := 0.6
const REPAIR_PAUSE := 0.3
const TURRET_SPEED := 9.0
## Heal Tower: its light and its beam go from green to orange with its level.
const PLASMA_HUES := Vector2(0.4, 0.065)
## Crystal Extractor: its light goes from blue over violet to magenta with its tier.
const EXTRACTOR_HUES := Vector2(0.56, 0.92)
## Height of the crystal the beam comes from (cells; art/blender/buildings.py).
const CRYSTAL_HEIGHT := 2.36
## Seconds between two looks for what is being healed.
const HEAL_LOOK_SECONDS := 0.15

## Null for the shop and for ghosts.
var building: Building

var _tint := Color.WHITE
var _shown_level := 0
var _last_health := 0.0
var _gain_left := 0.0
var _since_gain := INF
var _hit_pause := 0.0
var _clock := 0.0
var _turret_yaw := 0.0
var _target: Node2D
var _was_shown := false
## Heal Tower only: runs to the structure it is healing.
var beam: EnergyBeam
var _healed: StructureModel
var _heal_look := 0.0
## Collector Hub only: loads its drones had brought when it was last looked at.
var _deliveries := 0


static func create(p_building: Building) -> StructureModel:
	var model := StructureModel.new()
	model.building = p_building
	var cells := BuildGrid.positive_footprint(p_building.footprint)
	var dummy := p_building is TrainingDummy
	model.setup(p_building, MODELS[p_building.def.kind], float(maxi(cells.x, cells.y)) if dummy else 1.0)
	model._tint = DUMMY_TINT if dummy else Color.WHITE
	model._last_health = p_building.health.current
	model.turn(p_building.facing_angle())
	model._show_level()
	if p_building.is_heal_tower():
		model.beam = EnergyBeam.new()
		model.beam.start_glow = 0.24
		model.add_child(model.beam)
	p_building.fired.connect(model._on_fired)
	return model


static func create_shop(shop: ItemShop) -> StructureModel:
	var model := StructureModel.new()
	model.setup(shop, SHOP)
	## A big square house: all of what you see is the shop.
	model.pick_width = 1.0
	model.place_at(shop.global_position)
	model.view.play(&"idle")
	return model


## A remembered structure at its last known state. It has no 2D node and does not move.
static func create_ghost(known: VisionKnowledge.LastKnownBuilding) -> StructureModel:
	var model := StructureModel.new()
	model.view = ModelView.create(MODELS[known.kind])
	model.add_child(model.view)
	model.view.set_tier(tier_for(MODELS[known.kind], known.level, ConstructionManager.def_for(BuildingIcons.key_for_kind(known.kind)).max_level))
	model.view.set_shader_value(&"energy", energy_color(MODELS[known.kind], known.level, ConstructionManager.def_for(BuildingIcons.key_for_kind(known.kind)).max_level))
	model.view.hold(&"build" if known.under_construction else &"idle", 0.5 if known.under_construction else 0.0)
	model.place_at(known.position)
	model.turn(known.angle)
	model._light = 0.5
	model.shade(0.5, GHOST_TINT, 0.0)
	return model


## The structure under the cursor before it is placed.
static func create_preview(kind: BuildingDef.Kind, tier := 1) -> StructureModel:
	var model := StructureModel.new()
	model.view = ModelView.create(MODELS[kind])
	model.add_child(model.view)
	model.view.make_hologram()
	model.view.set_tier(tier)
	model.view.hold(&"idle", 0.0)
	return model


## Turns the model by a 2D angle (game rotation runs the other way round than the 3D yaw).
func turn(angle: float) -> void:
	view.rotation.y = -angle


## Parts are added in equal steps over all levels.
static func tier_for(model_name: StringName, level: int, max_level: int) -> int:
	return BuildingIcons.stage(level, max_level, ModelView.tier_count(model_name)) + 1


## 0 at the first level, 1 at the last.
static func level_share(level: int, max_level: int) -> float:
	return clampf(float(level - 1) / maxf(max_level - 1, 1.0), 0.0, 1.0)


static func plasma_color(level: int, max_level: int) -> Color:
	return Color.from_hsv(lerpf(PLASMA_HUES.x, PLASMA_HUES.y, level_share(level, max_level)), 0.92, 0.98)


## What a model's green light turns to at `level`; alpha 0 = stays as painted.
static func energy_color(model_name: StringName, level: int, max_level: int) -> Color:
	match model_name:
		&"heal_tower":
			return plasma_color(level, max_level)
		&"crystal_extractor":
			return Color.from_hsv(lerpf(EXTRACTOR_HUES.x, EXTRACTOR_HUES.y, level_share(level, max_level)), 0.85, 1.0)
	return Color(0, 0, 0, 0)


func is_being_repaired() -> bool:
	return _gain_left > 0.0


func is_calm() -> bool:
	return _busy <= 0.0 and (building == null or building.state == Building.State.UNDER_CONSTRUCTION or not _is_working())


## A beam or a turning gun needs every frame.
func _is_working() -> bool:
	return (beam != null and beam.visible) or (building.is_tower() and _target != null)


func follow(delta: float, on_screen: bool) -> void:
	super(delta, on_screen)
	if building == null:
		if _busy <= 0.0:
			view.play(&"idle")
		return
	var standing := building.is_alive()
	if not standing or not building.visible:
		if _was_shown and not standing:
			play_once(&"destroy")
		_was_shown = false
		if beam != null:
			beam.hold(1.0, false)
		visible = not standing and _busy > 0.0
		_last_health = building.health.current
		return
	visible = true
	_was_shown = true
	place_at(building.global_position)
	_watch_health(delta)
	if building.state == Building.State.UNDER_CONSTRUCTION:
		view.set_animated(false)
		view.hold(&"build", building.progress_ratio)
		return
	if building.level != _shown_level:
		_show_level()
		play_once(&"upgrade")
	_work(delta)
	if _busy <= 0.0:
		view.play(&"working" if not building.research_id.is_empty() else &"idle")
	if beam != null:
		_follow_beam(delta)
	if building.is_tower() and on_screen:
		_aim(delta)


func shop_traded() -> void:
	play_once(&"trade")


func _show_level() -> void:
	_shown_level = building.level
	view.set_tier(tier_for(MODELS[building.def.kind], building.level, building.def.max_level))
	view.set_shader_value(&"energy", energy_color(MODELS[building.def.kind], building.level, building.def.max_level))


func _watch_health(delta: float) -> void:
	_gain_left = maxf(_gain_left - delta, 0.0)
	_hit_pause = maxf(_hit_pause - delta, 0.0)
	_since_gain += delta
	var health := building.health.current
	if health > _last_health + 0.01:
		if _since_gain < REPAIR_PAUSE:
			_gain_left = GAIN_SECONDS
		_since_gain = 0.0
	elif health < _last_health - 0.01 and _busy <= 0.0 and _hit_pause <= 0.0 \
			and building.state != Building.State.UNDER_CONSTRUCTION:
		play_once(&"hit")
		_hit_pause = HIT_PAUSE
	_last_health = health


## Mines and Heal Towers pulse in their own rhythm; the host does not announce the pulses.
func _work(delta: float) -> void:
	if building.is_collector_hub():
		var deliveries := building.drone_factory().deliveries
		if deliveries > _deliveries:
			play_once(&"income")
		_deliveries = deliveries
		return
	var interval := building.def.income_interval()
	if building.is_heal_tower():
		interval = building.current_heal_interval()
	if interval <= 0.0:
		return
	_clock += delta
	if _clock < interval:
		return
	_clock = fmod(_clock, interval)
	if building.def.income_interval() > 0.0:
		play_once(&"income")
	elif not building.heal_pulse_targets().is_empty():
		play_once(&"heal")


## Plasma to the structure the next pulse heals, without a break as long as there is one.
func _follow_beam(delta: float) -> void:
	_heal_look -= delta
	if _heal_look <= 0.0:
		_heal_look = HEAL_LOOK_SECONDS
		_healed = null
		for target in building.heal_pulse_targets():
			for model: StructureModel in structures:
				if model.building == target and model.visible:
					_healed = model
	if _healed == null or not is_instance_valid(_healed) or not _healed.visible:
		beam.hold(delta, false)
		return
	var share := level_share(building.level, building.def.max_level)
	beam.width = lerpf(0.06, 0.085, share)
	beam.end_glow = lerpf(0.3, 0.42, share)
	beam.hold(delta, true, position + Vector3(0.0, CRYSTAL_HEIGHT, 0.0), _healed.position + Vector3(0.0, _healed.top * 0.5, 0.0),
		Color(plasma_color(building.level, building.def.max_level), 0.9))


func _on_fired(target: Node2D) -> void:
	_target = target
	play_once(&"fire")


## The gun follows the last target while it is in sight, then keeps its direction.
func _aim(delta: float) -> void:
	if _target == null or not is_instance_valid(_target):
		_target = null
	elif not _target.visible:
		_target = null
	else:
		var yaw := UnitModel.yaw_to(_target.global_position - building.global_position)
		_turret_yaw = lerp_angle(_turret_yaw, yaw, 1.0 - exp(-TURRET_SPEED * delta))
	view.aim_bone("turret", _turret_yaw)

class_name StructureModel
extends EntityModel
## A structure, the Item Shop or a remembered structure ("ghost") in 3D.

const MODELS := {
	BuildingDef.Kind.WALL: &"wall",
	BuildingDef.Kind.TOWER: &"tower",
	BuildingDef.Kind.CRYSTAL_MINE: &"crystal_mine",
	BuildingDef.Kind.HEAL_TOWER: &"heal_tower",
	BuildingDef.Kind.RESEARCH_CENTER: &"research_center",
}
const SHOP := &"item_shop"
## Remembered structures look pale and dark: known, but not seen right now.
const GHOST_TINT := Color(0.72, 0.8, 1.0)
const DUMMY_TINT := Color(1.0, 0.72, 0.45)
const HIT_PAUSE := 0.5
## Seconds a structure counts as being repaired after its health went up.
const GAIN_SECONDS := 0.6
const TURRET_SPEED := 9.0

## Null for the shop and for ghosts.
var building: Building

var _tint := Color.WHITE
var _shown_level := 0
var _last_health := 0.0
var _gain_left := 0.0
var _hit_pause := 0.0
var _clock := 0.0
var _turret_yaw := 0.0
var _target: Node2D
var _was_shown := false


static func create(p_building: Building) -> StructureModel:
	var model := StructureModel.new()
	model.building = p_building
	var cells := BuildGrid.positive_footprint(p_building.footprint)
	var dummy := p_building is TrainingDummy
	model.setup(p_building, MODELS[p_building.def.kind], float(maxi(cells.x, cells.y)) if dummy else 1.0)
	model._tint = DUMMY_TINT if dummy else Color.WHITE
	model._last_health = p_building.health.current
	model._show_level()
	p_building.art.visibility_layer = WorldView.ART_LAYER
	p_building.fired.connect(model._on_fired)
	return model


static func create_shop(shop: ItemShop) -> StructureModel:
	var model := StructureModel.new()
	model.setup(shop, SHOP)
	shop.art.visibility_layer = WorldView.ART_LAYER
	model.place_at(shop.global_position)
	model.view.play(&"idle")
	return model


## A remembered structure at its last known state. It has no 2D node and does not move.
static func create_ghost(known: VisionKnowledge.LastKnownBuilding) -> StructureModel:
	var model := StructureModel.new()
	model.view = ModelView.create(MODELS[known.kind])
	model.add_child(model.view)
	model.view.set_tier(tier_for(MODELS[known.kind], known.level, ConstructionManager.def_for(BuildingIcons.key_for_kind(known.kind)).max_level))
	model.view.hold(&"build" if known.under_construction else &"idle", 0.5 if known.under_construction else 0.0)
	model.place_at(known.position)
	model._light = 0.5
	model.shade(0.5, GHOST_TINT, 0.0)
	return model


## The structure under the cursor before it is placed.
static func create_preview(kind: BuildingDef.Kind) -> StructureModel:
	var model := StructureModel.new()
	model.view = ModelView.create(MODELS[kind])
	model.add_child(model.view)
	model.view.make_hologram()
	model.view.hold(&"idle", 0.0)
	return model


## Parts are added in equal steps over all levels, like the 2D art (BuildingIcons).
static func tier_for(model_name: StringName, level: int, max_level: int) -> int:
	var tiers := ModelView.tier_count(model_name)
	@warning_ignore("integer_division")
	return mini((clampi(level, 1, maxi(max_level, 1)) - 1) * tiers / maxi(max_level, 1), tiers - 1) + 1


func is_gaining_health() -> bool:
	return _gain_left > 0.0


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
	if building.is_tower() and on_screen:
		_aim(delta)


func shop_traded() -> void:
	play_once(&"trade")


func _show_level() -> void:
	_shown_level = building.level
	view.set_tier(tier_for(MODELS[building.def.kind], building.level, building.def.max_level))


func _watch_health(delta: float) -> void:
	_gain_left = maxf(_gain_left - delta, 0.0)
	_hit_pause = maxf(_hit_pause - delta, 0.0)
	var health := building.health.current
	if health > _last_health + 0.01:
		_gain_left = GAIN_SECONDS
	elif health < _last_health - 0.01 and _busy <= 0.0 and _hit_pause <= 0.0 \
			and building.state != Building.State.UNDER_CONSTRUCTION:
		play_once(&"hit")
		_hit_pause = HIT_PAUSE
	_last_health = health


## Mines and Heal Towers pulse in their own rhythm; the host does not announce the pulses.
func _work(delta: float) -> void:
	var interval := 0.0
	if building.def.kind == BuildingDef.Kind.CRYSTAL_MINE:
		interval = building.def.mine_interval
	elif building.is_heal_tower():
		interval = building.current_heal_interval()
	if interval <= 0.0:
		return
	_clock += delta
	if _clock < interval:
		return
	_clock = fmod(_clock, interval)
	if building.def.kind == BuildingDef.Kind.CRYSTAL_MINE:
		play_once(&"income")
	elif not building.heal_pulse_targets().is_empty():
		play_once(&"heal")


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

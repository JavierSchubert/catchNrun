class_name DroneModel
extends EntityModel
## The drone of a Collector Hub in 3D: hovers over the ground, sinks to dig, rests on its pad.
## Its second tier of parts is the load it carries.

const FLY_HEIGHT := 1.0
const DIG_HEIGHT := 0.55
## Top of the landing pad and its place on the Hub (cells; art/blender/buildings.py).
const PAD_HEIGHT := 0.66
const PAD := Vector2(0.0, 0.12)
const CLIMB_SPEED := 1.2
const TURN_SPEED := 6.0

var drone: CollectorDrone
var _height := PAD_HEIGHT
var _last := Vector2.ZERO


static func create(p_drone: CollectorDrone) -> DroneModel:
	var model := DroneModel.new()
	model.drone = p_drone
	model.setup(p_drone, &"collector_drone")
	model._last = p_drone.global_position
	return model


func follow(delta: float, on_screen: bool) -> void:
	super(delta, on_screen)
	visible = drone.is_visible_here()
	if drone.state == CollectorDrone.State.LOST:
		_height = PAD_HEIGHT
	if not visible:
		return
	var place := drone.global_position
	var way := place - _last
	_last = place
	if way.length() > 0.5:
		view.rotation.y = lerp_angle(view.rotation.y, UnitModel.yaw_to(way), 1.0 - exp(-TURN_SPEED * delta))
	var digging := drone.state == CollectorDrone.State.DIGGING
	var wanted := PAD_HEIGHT
	if drone.is_flying():
		wanted = WorldView.height_at(place) + (DIG_HEIGHT if digging else FLY_HEIGHT)
	else:
		wanted += WorldView.height_at(place)
	_height = move_toward(_height, wanted, CLIMB_SPEED * delta)
	position = ModelView.to_world(place, _height)
	if not drone.is_flying():
		var pad := PAD.rotated(drone.hub().facing_angle())
		position += Vector3(pad.x, 0.0, pad.y)
	view.set_tier(2 if drone.cargo > 0.0 else 1)
	view.play(&"working" if digging else &"idle")

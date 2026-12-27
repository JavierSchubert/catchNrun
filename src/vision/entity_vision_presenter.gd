class_name EntityVisionPresenter
extends Node
## Hides world units and structures the local team cannot currently see (docs/vision.README.md
## §5, §10). One node per match; it toggles `visible` on the live entities, so their health
## bars, name labels and selection circles disappear with them.
##
## - Own team: always shown while alive (VisionSystem.can_see_unit / can_see_building).
## - Enemy units: shown only while inside current vision; no memory.
## - Enemy structures: shown only while any footprint cell is lit. Remembered structures are
##   drawn by LastKnownBuildingLayer as ghosts instead.
## - Dead / eliminated units keep the `visible = false` Unit sets itself; this node never
##   re-shows them.
##
## Units are checked every frame because enemies move between 0.1 s vision refreshes; structures
## stand still, so they are only looked at BUILDING_SECONDS apart.
## Nothing here changes gameplay: hidden entities still tick, replicate and collide.

const BUILDING_SECONDS := 0.05

var _vision: VisionSystem
var _wait := 0.0
var _buildings := -1


func _process(delta: float) -> void:
	var vision := _resolve_vision()
	var tree := get_tree()
	if tree == null:
		return
	for node in tree.get_nodes_in_group("units"):
		var unit := node as Unit
		if unit == null or not unit.is_alive():
			continue
		_apply(unit, VisionPresentation.can_see_with(vision, unit))
	for drone: CollectorDrone in tree.get_nodes_in_group(CollectorDrone.GROUP):
		_apply(drone, VisionPresentation.can_see_with(vision, drone))
	_wait -= delta
	## A structure that was just built must not flash up in the fog.
	var count := tree.get_node_count_in_group("buildings")
	if _wait > 0.0 and count == _buildings:
		return
	_wait = BUILDING_SECONDS
	_buildings = count
	for node in tree.get_nodes_in_group("buildings"):
		var building := node as Building
		if building == null or building.def == null:
			continue
		_apply(building, VisionPresentation.can_see_with(vision, building))


func _apply(entity: CanvasItem, show_entity: bool) -> void:
	if entity.visible != show_entity:
		entity.visible = show_entity


func _resolve_vision() -> VisionSystem:
	if _vision != null and is_instance_valid(_vision) and _vision.is_inside_tree():
		return _vision
	_vision = VisionSystem.find_in(get_tree())
	return _vision

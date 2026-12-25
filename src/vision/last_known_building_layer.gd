class_name LastKnownBuildingLayer
extends Node
## The last-known stand-ins ("ghosts") for enemy structures the local team saw earlier and
## cannot see right now (docs/vision.README.md §5.3), with the position, footprint, kind, level
## and construction flag recorded when the structure was last in view; they do not update while
## hidden and vanish once the spot is seen empty (VisionSystem purges them). The 3D view shows
## them as pale models (EntityModels, StructureModel.create_ghost).
##
## Ghosts are data, not nodes: they are not in the "clickable" / "buildings" groups, have no
## collision and no health bar, so selection, targeting and RMB commands ignore them. Structures
## never discovered are not listed at all.

var _vision: VisionSystem
var _ghosts: Array[VisionKnowledge.LastKnownBuilding] = []


func _ready() -> void:
	_vision = VisionSystem.find_in(get_tree())
	if _vision == null:
		return
	_vision.vision_updated.connect(_refresh)
	_vision.last_known_changed.connect(_refresh)
	_vision.fog_enabled_changed.connect(_on_fog_enabled_changed)
	_refresh()


func _exit_tree() -> void:
	if _vision != null and is_instance_valid(_vision):
		if _vision.vision_updated.is_connected(_refresh):
			_vision.vision_updated.disconnect(_refresh)
		if _vision.last_known_changed.is_connected(_refresh):
			_vision.last_known_changed.disconnect(_refresh)
		if _vision.fog_enabled_changed.is_connected(_on_fog_enabled_changed):
			_vision.fog_enabled_changed.disconnect(_on_fog_enabled_changed)
	_vision = null


## Ghosts shown right now (remembered structures outside current vision). Read only.
func ghosts() -> Array[VisionKnowledge.LastKnownBuilding]:
	return _ghosts


func ghost_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for entry in _ghosts:
		ids.append(entry.id)
	return ids


func _on_fog_enabled_changed(_enabled: bool) -> void:
	_refresh()


func _refresh() -> void:
	_ghosts = []
	if _vision != null and is_instance_valid(_vision) and _vision.fog_enabled:
		_ghosts = _vision.hidden_last_known_buildings()

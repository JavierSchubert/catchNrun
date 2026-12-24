class_name GroundHeight
extends RefCounted
## Height of the 3D ground (in cells) at a 2D game position: 0 on the lowland,
## ModelView.PLATEAU_HEIGHT on a plateau, sloping in between on its ramp. Read from the polygons
## of the 2D map, so rules and picture share one source.

var _tops: Array[PackedVector2Array] = []
var _top_boxes: Array[Rect2] = []
## Per ramp: the corners [top a, top b, low b, low a].
var _ramps: Array[PackedVector2Array] = []
var _ramp_boxes: Array[Rect2] = []


static func from_map(map: VolcanoMap) -> GroundHeight:
	return from_polygons(map.plateau_polygons(), map.ramp_polygons())


## `ramps[i]` (four corners) leads onto `tops[i]`.
static func from_polygons(tops: Array[PackedVector2Array], ramps: Array[PackedVector2Array]) -> GroundHeight:
	var result := GroundHeight.new()
	for top in tops:
		result._tops.append(top)
		result._top_boxes.append(_box(top))
	for i in mini(ramps.size(), tops.size()):
		if ramps[i].size() == 4:
			result._ramps.append(_from_top_edge(ramps[i], tops[i]))
			result._ramp_boxes.append(_box(ramps[i]))
	return result


func at(place: Vector2) -> float:
	for i in _tops.size():
		if _top_boxes[i].has_point(place) and Geometry2D.is_point_in_polygon(place, _tops[i]):
			return ModelView.PLATEAU_HEIGHT
	for i in _ramps.size():
		if _ramp_boxes[i].has_point(place) and Geometry2D.is_point_in_polygon(place, _ramps[i]):
			var ramp := _ramps[i]
			var to_top := _line_distance(place, ramp[0], ramp[1])
			var to_low := _line_distance(place, ramp[3], ramp[2])
			return ModelView.PLATEAU_HEIGHT * to_low / maxf(to_top + to_low, 0.001)
	return 0.0


## The ramp's corners, starting with the edge that touches the plateau.
static func _from_top_edge(ramp: PackedVector2Array, top: PackedVector2Array) -> PackedVector2Array:
	var first := 0
	var nearest := INF
	for i in 4:
		var distance := _outline_distance(ramp[i], top) + _outline_distance(ramp[(i + 1) % 4], top)
		if distance < nearest:
			nearest = distance
			first = i
	var result := PackedVector2Array()
	for i in 4:
		result.append(ramp[(first + i) % 4])
	return result


static func _outline_distance(point: Vector2, outline: PackedVector2Array) -> float:
	var nearest := INF
	for i in outline.size():
		var on_edge := Geometry2D.get_closest_point_to_segment(point, outline[i], outline[(i + 1) % outline.size()])
		nearest = minf(nearest, point.distance_to(on_edge))
	return nearest


static func _line_distance(point: Vector2, a: Vector2, b: Vector2) -> float:
	return absf((point - a).cross((b - a).normalized()))


static func _box(polygon: PackedVector2Array) -> Rect2:
	var box := Rect2(polygon[0], Vector2.ZERO)
	for point in polygon:
		box = box.expand(point)
	return box

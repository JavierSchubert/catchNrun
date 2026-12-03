class_name MoveChainVisual
extends Node2D
## Local-only waypoints + dotted path for the unit's command queue (shift-click chaining).
## Green = move chain. Red = attack-move chain. Cyan rect = queued build site. Any mix is
## allowed and drawn in queue order. The host's queue (Unit._receive_command_queue) is the
## truth via set_entries(); Shift+RMB waypoints are also appended locally for instant feedback.

const MOVE_COLOR := Color(0.35, 0.9, 0.45, 0.95)
const ATTACK_COLOR := Color(0.95, 0.28, 0.28, 0.95)
const SITE_COLOR := Color(0.45, 0.9, 1.0, 0.9)
const SITE_FILL := Color(0.35, 0.85, 1.0, 0.12)
const WAYPOINT_RADIUS := 16.0
const WAYPOINT_WIDTH := 2.5
const DOT_RADIUS := 2.4
const DOT_SPACING := 16.0
const ARRIVE_DISTANCE := 16.0

var follow_unit: Node2D = null
var waypoints: Array[Vector2] = []
var waypoint_colors: Array[Color] = []
## Footprint per entry; Rect2() for a plain waypoint, the build footprint for a site.
var waypoint_rects: Array[Rect2] = []
## Dotted path between unit and entries. Off for a plain (non-Shift) placement: then only the
## site outline shows. Any Shift/Ctrl command turns it on for the whole queue.
var show_path := true


static func waypoint_entry(pos: Vector2, attack: bool) -> Dictionary:
	return {"pos": pos, "color": ATTACK_COLOR if attack else MOVE_COLOR, "rect": Rect2()}


static func site_entry(rect: Rect2) -> Dictionary:
	return {"pos": rect.get_center(), "color": SITE_COLOR, "rect": rect}


func _ready() -> void:
	## Above the world fog (10) like the click markers, so a chain into the fog stays readable.
	z_index = 11
	set_process(true)


func _process(_delta: float) -> void:
	_consume_progress()
	queue_redraw()


func set_follow_unit(unit: Node2D) -> void:
	follow_unit = unit


func append_waypoint(point: Vector2, color: Color = MOVE_COLOR) -> void:
	waypoints.append(point)
	waypoint_colors.append(color)
	waypoint_rects.append(Rect2())
	show_path = true ## a predicted Shift waypoint is always a chain
	queue_redraw()


## Replace everything with the host's queue (entries from waypoint_entry / site_entry).
func set_entries(entries: Array[Dictionary], chained := true) -> void:
	clear()
	show_path = chained
	for entry in entries:
		waypoints.append(entry.pos)
		waypoint_colors.append(entry.color)
		waypoint_rects.append(entry.rect)
	queue_redraw()


func clear() -> void:
	waypoints.clear()
	waypoint_colors.clear()
	waypoint_rects.clear()
	queue_redraw()


func site_count() -> int:
	var count := 0
	for rect in waypoint_rects:
		if rect.has_area():
			count += 1
	return count


func is_empty() -> bool:
	return waypoints.is_empty()


func _consume_progress() -> void:
	if follow_unit == null or not is_instance_valid(follow_unit) or waypoints.is_empty():
		return
	var unit_pos := follow_unit.global_position
	## Reaching a chained click removes that ring and the dotted segment into it.
	## A build site is only removed by the host (built / dropped), never by walking past it.
	while not waypoints.is_empty() and not _is_site(0) 			and unit_pos.distance_to(waypoints[0]) <= ARRIVE_DISTANCE:
		waypoints.pop_front()
		if not waypoint_colors.is_empty():
			waypoint_colors.pop_front()
		if not waypoint_rects.is_empty():
			waypoint_rects.pop_front()


func _draw() -> void:
	if waypoints.is_empty():
		return
	var points: Array[Vector2] = []
	if follow_unit != null and is_instance_valid(follow_unit):
		points.append(to_local(follow_unit.global_position))
	for wp in waypoints:
		points.append(to_local(wp))
	if show_path and points.size() >= 2:
		for i in range(points.size() - 1):
			## Segment color matches the waypoint it leads into.
			var color_index := i if follow_unit != null and is_instance_valid(follow_unit) else i
			## points[0] is unit; waypoints[0] colors segment unit->wp0 → color index 0
			var color := _color_at(color_index)
			_draw_dotted_line(points[i], points[i + 1], color)
	for i in range(waypoints.size()):
		var local_wp := to_local(waypoints[i])
		var color := _color_at(i)
		if _is_site(i):
			var rect := waypoint_rects[i]
			var local_rect := Rect2(to_local(rect.position), rect.size)
			draw_rect(local_rect, SITE_FILL, true)
			draw_rect(local_rect, color, false, WAYPOINT_WIDTH)
			continue
		draw_arc(local_wp, WAYPOINT_RADIUS, 0.0, TAU, 40, color, WAYPOINT_WIDTH, true)
		draw_circle(local_wp, DOT_RADIUS, color)


func _is_site(index: int) -> bool:
	return index >= 0 and index < waypoint_rects.size() and waypoint_rects[index].has_area()


func _color_at(index: int) -> Color:
	if index >= 0 and index < waypoint_colors.size():
		return waypoint_colors[index]
	return MOVE_COLOR


func _draw_dotted_line(from: Vector2, to: Vector2, color: Color) -> void:
	var delta := to - from
	var length := delta.length()
	if length < 1.0:
		return
	var direction := delta / length
	var traveled := 0.0
	while traveled <= length:
		draw_circle(from + direction * traveled, DOT_RADIUS, color)
		traveled += DOT_SPACING

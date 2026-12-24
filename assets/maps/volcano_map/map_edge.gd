@tool
class_name MapEdge
extends Node2D
## The abyss around the map (docs/volcano_map.README.md §3), so the player sees where the map
## ends instead of the empty background. The painted border (the map's `Border` node: rim stones,
## the south wall) lies on top of it.
##
## Builds four strips around the map (0..PlateauMap.SIZE in the map's own coordinates) that
## reach `margin` outside it. They share this node's material (map_edge.gdshader). Purely visual:
## the border bodies in Obstacles/ keep units in.

## How far the abyss reaches beyond the map (map units): more than the camera can scroll past
## the edge at its furthest zoom (MatchCamera bound padding + HUD insets).
@export var margin := 3000.0


func _ready() -> void:
	_build()


## The strips (map coordinates): north and south full width, west and east between them.
static func strip_rects(size: Vector2, out: float) -> Array[Rect2]:
	return [
		Rect2(-out, -out, size.x + out * 2.0, out),
		Rect2(-out, size.y, size.x + out * 2.0, out),
		Rect2(-out, 0.0, out, size.y),
		Rect2(size.x, 0.0, out, size.y),
	]


## True when the abyss covers `map_point` (map coordinates).
func covers(map_point: Vector2) -> bool:
	for rect in strip_rects(PlateauMap.SIZE, margin):
		if rect.has_point(map_point):
			return true
	return false


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var shader := material as ShaderMaterial
	if shader != null:
		shader.set_shader_parameter("map_size", PlateauMap.SIZE)
	for rect in strip_rects(PlateauMap.SIZE, margin):
		var strip := Polygon2D.new()
		strip.use_parent_material = true
		strip.polygon = PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y),
			rect.end, Vector2(rect.position.x, rect.end.y)])
		add_child(strip)

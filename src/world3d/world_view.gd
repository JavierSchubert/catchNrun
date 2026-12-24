class_name WorldView
extends RefCounted
## The one place that converts between the screen and 2D game positions, for the 2D and the 3D
## view. Everything that asks "where in the world is the mouse?" calls WorldView.mouse(self)
## instead of get_global_mouse_position().
##
## The match camera (Camera2D: position + zoom) steers both views. In 3D it is the point the
## perspective camera looks at; zoom 1 shows as many cells across the middle of the screen as in 2D.

## How steep the 3D camera looks down (90 = straight from above).
const PITCH := deg_to_rad(58.0)
## Vertical opening angle of the 3D camera.
const FOV := deg_to_rad(30.0)
## Canvas layer (bit) of everything drawn in the 2D world. The 3D view takes it off the screen.
const WORLD_LAYER := 2
## Canvas layer (bit) of the 2D art that a 3D model replaces: only the 2D view shows it.
const ART_LAYER := 4
## Canvas layer (bit) of names and bars that the 3D view places above the models.
const CHROME_LAYER := 8
## Steps of the search along a mouse ray between plateau height and lowland.
const RAY_STEPS := 16

## Set by MatchView3D while it runs.
static var is_3d := false
static var ground: GroundHeight
## Set by EntityModels: (ray start, ray direction) in 3D -> the Node2D whose model is hit, or null.
static var pick_model := Callable()


## Game position under the mouse, for any node of the match.
static func mouse(item: CanvasItem) -> Vector2:
	if not is_3d:
		return item.get_global_mouse_position()
	return screen_to_world(item.get_viewport(), item.get_viewport().get_mouse_position())


## What the mouse touches: over a 3D model the place of that unit or structure (the visible body is
## clickable, not only its spot on the ground), else `on_ground`, the place under the mouse.
## For "what is under the cursor", not for "go there".
static func touched(viewport: Viewport, on_ground: Vector2) -> Vector2:
	var camera := viewport.get_camera_2d()
	if not is_3d or camera == null or not pick_model.is_valid():
		return on_ground
	var view := viewport.get_visible_rect().size
	var eye := camera_transform(view, camera.global_position, camera.zoom.x).origin
	var flat := camera.global_position + offset(viewport.get_mouse_position(), view, camera.zoom.x)
	var hit := pick_model.call(eye, (ModelView.to_world(flat) - eye).normalized()) as Node2D
	return hit.global_position if hit != null else on_ground


static func screen_to_world(viewport: Viewport, screen: Vector2) -> Vector2:
	var camera := viewport.get_camera_2d()
	if not is_3d or camera == null:
		return viewport.canvas_transform.affine_inverse() * screen
	return pick(screen, viewport.get_visible_rect().size, camera.global_position, camera.zoom.x)


static func world_to_screen(viewport: Viewport, place: Vector2) -> Vector2:
	var camera := viewport.get_camera_2d()
	if not is_3d or camera == null:
		return viewport.canvas_transform * place
	return project(place, height_at(place), viewport.get_visible_rect().size, camera.global_position, camera.zoom.x)


static func height_at(place: Vector2) -> float:
	return ground.at(place) if ground != null else 0.0


## How far (game px) the ground point under `screen` lies from the point the camera looks at.
## `height`: level of the ground in cells (3D only).
static func offset(screen: Vector2, view: Vector2, zoom: float, height := 0.0) -> Vector2:
	if not is_3d:
		return (screen - view * 0.5) / zoom
	var from := _eye(view, zoom)
	var spread := tan(FOV * 0.5) / (view.y * 0.5)
	var right := (screen.x - view.x * 0.5) * spread
	var up := (view.y * 0.5 - screen.y) * spread
	var ray := Vector3(right, up * cos(PITCH) - sin(PITCH), -cos(PITCH) - up * sin(PITCH))
	var hit := from + ray * ((from.y - height) / -ray.y)
	return Vector2(hit.x, hit.z) * ModelView.CELL


## 3D: the game position on the real ground (ramps, plateaus) under `screen`.
static func pick(screen: Vector2, view: Vector2, center: Vector2, zoom: float) -> Vector2:
	var top := ModelView.PLATEAU_HEIGHT
	var high := center + offset(screen, view, zoom, top)
	var low := center + offset(screen, view, zoom, 0.0)
	if ground == null:
		return low
	if ground.at(high) >= top:
		return high
	## Walk down the ray until it is below the ground, then narrow that step down.
	var above := 0.0
	for i in range(1, RAY_STEPS + 1):
		var below := float(i) / RAY_STEPS
		if ground.at(high.lerp(low, below)) >= top * (1.0 - below):
			for j in 6:
				var middle := (above + below) * 0.5
				if ground.at(high.lerp(low, middle)) >= top * (1.0 - middle):
					below = middle
				else:
					above = middle
			return high.lerp(low, below)
		above = below
	return low


## 3D: where a game position at `height` appears on the screen.
static func project(place: Vector2, height: float, view: Vector2, center: Vector2, zoom: float) -> Vector2:
	var point := ModelView.to_world(place - center, height) - _eye(view, zoom)
	var depth := -point.y * sin(PITCH) - point.z * cos(PITCH)
	var up := point.y * cos(PITCH) - point.z * sin(PITCH)
	return view * 0.5 + Vector2(point.x, -up) / depth * (view.y * 0.5) / tan(FOV * 0.5)


## Place and direction of the 3D camera.
static func camera_transform(view: Vector2, center: Vector2, zoom: float) -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, -PITCH), ModelView.to_world(center) + _eye(view, zoom))


## The camera relative to the point it looks at.
static func _eye(view: Vector2, zoom: float) -> Vector3:
	var distance := view.y / zoom / ModelView.CELL / (2.0 * tan(FOV * 0.5))
	return Vector3(0.0, sin(PITCH), cos(PITCH)) * distance

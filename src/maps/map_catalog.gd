@tool
class_name MapCatalog
extends RefCounted
## The match maps and which one is played (docs/maps.README.md). Pure data: size, scene, 3D model,
## light and weather. The lobby host picks the map (GameManager.choose_map), every peer holds the
## same `current` before the match scene opens. Everything that needs the size of the map asks
## PlateauMap.world_bounds().
##
## Adding a map: an entry here, assets/maps/<id>_map, assets/models/map/<model>.glb and
## assets/pictures/minimap_<id>.webp.

const VOLCANO := &"volcano"
const WINTER := &"winter"
const OASIS := &"oasis"

## size:     map size in px, whole build cells (64).
## players:  how many it is made for, shown in the lobby (all maps take NetworkManager.MAX_PLAYERS).
## gifts:    the mineral deposits are presents instead of crystals.
## snow:     it snows.
## sun, sun_energy, ambient, ambient_energy: light of the 3D view.
const MAPS := {
	VOLCANO: {
		"title": "Caldera", "players": "2-5 players", "summary": "Lava lowland with four plateaus.",
		"size": Vector2(4608.0, 3072.0), "model": &"caldera_map", "gifts": false, "snow": false,
		"sun": Color("ffe9cf"), "sun_energy": 1.2, "ambient": Color("8fa3c8"), "ambient_energy": 0.7,
	},
	WINTER: {
		"title": "Winter Village", "players": "4-8 players", "summary": "Eight snowy plateaus around a Christmas tree. The Minerals are presents.",
		"size": Vector2(5760.0, 3840.0), "model": &"winter_map", "gifts": true, "snow": true,
		"sun": Color("fff0dc"), "sun_energy": 0.8, "ambient": Color("93a9d8"), "ambient_energy": 0.6,
	},
	OASIS: {
		"title": "Oasis", "players": "4-8 players", "summary": "Eight sandstone plateaus between pools, palms and an old obelisk.",
		"size": Vector2(5760.0, 3840.0), "model": &"oasis_map", "gifts": false, "snow": false,
		"sun": Color("fff0d0"), "sun_energy": 1.2, "ambient": Color("a8b4d0"), "ambient_energy": 0.7,
	},
}

## The map of the running or next match. Unknown ids are ignored.
static var current: StringName = VOLCANO:
	set(value):
		if has(value):
			current = value


static func has(id: StringName) -> bool:
	return MAPS.has(id)


static func ids() -> Array[StringName]:
	var result: Array[StringName] = []
	result.assign(MAPS.keys())
	return result


static func entry(id: StringName = current) -> Dictionary:
	return MAPS[id]


static func scene_path(id: StringName = current) -> String:
	return "res://assets/maps/%s_map/%s_map.tscn" % [id, id]


## Seen from above, for the minimap and the lobby.
static func picture(id: StringName = current) -> Texture2D:
	return load("res://assets/pictures/minimap_%s.webp" % id) as Texture2D


## The map scene in its place: the middle of the map is world (0, 0).
static func create(id: StringName = current) -> ArenaMap:
	var map := (load(scene_path(id)) as PackedScene).instantiate() as ArenaMap
	map.name = "Map"
	map.position = (entry(id).size as Vector2) * -0.5
	return map


## Size of the current map compared with the first one: bigger maps hold more mineral deposits.
static func area_share() -> float:
	var size: Vector2 = entry().size
	var first: Vector2 = MAPS[VOLCANO].size
	return size.x * size.y / (first.x * first.y)

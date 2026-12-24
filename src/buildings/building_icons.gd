class_name BuildingIcons
extends RefCounted
## Pictures of structures: `icon_*` for the HUD (pictures of the 3D models, ModelPictures),
## `art_for_def` / `texture_for_level` for the 2D view.

const SIZE := 128
const CRYSTAL_ICON_SIZE := 48
const CRYSTAL_CURRENCY_PATH := "res://assets/sprites/buildings/crystal_assets_128/crystal_currency_128.png"

const BUILDING_TEXTURES := {
	"wall": [
		preload("res://assets/sprites/buildings/crystal_wall_128/crystal_wall_level_01.png"),
		preload("res://assets/sprites/buildings/crystal_wall_128/crystal_wall_level_02.png"),
		preload("res://assets/sprites/buildings/crystal_wall_128/crystal_wall_level_03.png"),
		preload("res://assets/sprites/buildings/crystal_wall_128/crystal_wall_level_04.png"),
		preload("res://assets/sprites/buildings/crystal_wall_128/crystal_wall_level_05.png"),
		preload("res://assets/sprites/buildings/crystal_wall_128/crystal_wall_level_06.png"),
		preload("res://assets/sprites/buildings/crystal_wall_128/crystal_wall_level_07.png"),
		preload("res://assets/sprites/buildings/crystal_wall_128/crystal_wall_level_08.png"),
	],
	"tower": [
		preload("res://assets/sprites/buildings/tower_128/tower_blue_01.png"),
		preload("res://assets/sprites/buildings/tower_128/tower_blue_02.png"),
		preload("res://assets/sprites/buildings/tower_128/tower_blue_03.png"),
		preload("res://assets/sprites/buildings/tower_128/tower_blue_04.png"),
	],
	"crystal_mine": [
		preload("res://assets/sprites/buildings/crystal_mine_128/mine_blue_01.png"),
		preload("res://assets/sprites/buildings/crystal_mine_128/mine_blue_02.png"),
		preload("res://assets/sprites/buildings/crystal_mine_128/mine_blue_03.png"),
	],
	## Placeholder until the AI art from WP-21 B lands: the gold tower set reads as "support"
	## next to the blue combat tower.
	"heal_tower": [
		preload("res://assets/sprites/buildings/tower_128/tower_gold_01.png"),
		preload("res://assets/sprites/buildings/tower_128/tower_gold_02.png"),
		preload("res://assets/sprites/buildings/tower_128/tower_gold_03.png"),
		preload("res://assets/sprites/buildings/tower_128/tower_gold_04.png"),
	],
}

static var _crystal_cache: Texture2D
static var _fallback_cache: Texture2D
static var _fallback_crystal_cache: Texture2D


static func key_for_kind(kind: BuildingDef.Kind) -> String:
	match kind:
		BuildingDef.Kind.WALL:
			return "wall"
		BuildingDef.Kind.TOWER:
			return "tower"
		BuildingDef.Kind.CRYSTAL_MINE:
			return "crystal_mine"
		BuildingDef.Kind.HEAL_TOWER:
			return "heal_tower"
		BuildingDef.Kind.RESEARCH_CENTER:
			return "research_center"
	return "wall"


static func icon_for_kind(kind: BuildingDef.Kind) -> Texture2D:
	return icon_for(key_for_kind(kind))


static func icon_for_def(def: BuildingDef, level: int = 1) -> Texture2D:
	if def == null:
		return _fallback_icon()
	return _icon(key_for_kind(def.kind), level, def.max_level)


static func icon_for(building_key: String) -> Texture2D:
	return _icon(building_key, 1, 1)


static func _icon(building_key: String, level: int, max_level: int) -> Texture2D:
	var picture := ModelPictures.structure(building_key, level, max_level)
	return picture if picture != null else _fallback_icon()


## Structure on the ground in the 2D view.
static func art_for_def(def: BuildingDef, level: int) -> Texture2D:
	return texture_for_level(key_for_kind(def.kind), level, def.max_level)


## Which of `count` looks a structure has: equal steps over all its levels.
static func stage(level: int, max_level: int, count: int) -> int:
	var level_count := maxi(max_level, 1)
	@warning_ignore("integer_division")
	return mini((clampi(level, 1, level_count) - 1) * count / level_count, count - 1)


static func texture_for_level(building_key: String, level: int, max_level: int) -> Texture2D:
	if building_key == "research_center":
		return research_center_icon()
	var textures: Array = BUILDING_TEXTURES.get(building_key, [])
	if textures.is_empty():
		return _fallback_icon()
	return textures[stage(level, max_level, textures.size())]


## Crystal currency icon for resource bar / costs. Uses the painted asset (not a pixel diamond).
static func crystal_icon() -> Texture2D:
	if _crystal_cache != null:
		return _crystal_cache
	var source := load(CRYSTAL_CURRENCY_PATH) as Texture2D
	if source == null:
		_crystal_cache = _fallback_crystal_icon()
		return _crystal_cache
	var image := source.get_image()
	if image == null:
		_crystal_cache = source
		return _crystal_cache
	if image.get_width() != CRYSTAL_ICON_SIZE or image.get_height() != CRYSTAL_ICON_SIZE:
		image.resize(CRYSTAL_ICON_SIZE, CRYSTAL_ICON_SIZE, Image.INTERPOLATE_LANCZOS)
	_crystal_cache = ImageTexture.create_from_image(image)
	return _crystal_cache


static func _fallback_crystal_icon() -> Texture2D:
	if _fallback_crystal_cache != null:
		return _fallback_crystal_cache
	var image := Image.create(CRYSTAL_ICON_SIZE, CRYSTAL_ICON_SIZE, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	@warning_ignore("integer_division")
	var center := CRYSTAL_ICON_SIZE / 2
	var radius := 16
	for y in range(center - radius, center + radius):
		var dy := absi(y - center)
		var half_width := radius - int(dy * 1.4)
		if half_width <= 0:
			continue
		image.fill_rect(Rect2i(center - half_width, y, half_width * 2, 1), Color(0.3, 0.85, 0.95, 1.0))
	_fallback_crystal_cache = ImageTexture.create_from_image(image)
	return _fallback_crystal_cache


static var _research_cache: Texture2D


## Placeholder art for the Research Center (WP-27) until real art lands: a violet plinth with
## a white flask. Drawn once, headless-safe.
static func research_center_icon() -> Texture2D:
	if _research_cache != null:
		return _research_cache
	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	image.fill_rect(Rect2i(10, 18, SIZE - 20, SIZE - 28), Color(0.32, 0.22, 0.52, 1.0))
	image.fill_rect(Rect2i(14, 22, SIZE - 28, SIZE - 36), Color(0.55, 0.4, 0.85, 1.0))
	## Flask: neck + widening body.
	var white := Color(0.95, 0.95, 1.0, 1.0)
	image.fill_rect(Rect2i(56, 30, 16, 26), white)
	for row in 34:
		var half := 8 + row
		image.fill_rect(Rect2i(64 - half, 56 + row, half * 2, 1), white)
	image.fill_rect(Rect2i(40, 76, 48, 12), Color(0.35, 0.85, 0.95, 1.0))
	_research_cache = ImageTexture.create_from_image(image)
	return _research_cache


static func _fallback_icon() -> Texture2D:
	if _fallback_cache != null:
		return _fallback_cache
	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	image.fill_rect(Rect2i(4, 4, SIZE - 8, SIZE - 8), Color(0.6, 0.6, 0.6, 1.0))
	_fallback_cache = ImageTexture.create_from_image(image)
	return _fallback_cache

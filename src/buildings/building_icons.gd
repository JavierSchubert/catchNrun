class_name BuildingIcons
extends RefCounted
## HUD icons of structures (pictures of the 3D models, ModelPictures) and of the Crystals.

const SIZE := 128
const CRYSTAL_ICON_SIZE := 48
const MINERAL_CURRENCY_PATH := "res://assets/sprites/icons/mineral_currency.png"
const CRYSTAL_CURRENCY_PATH := "res://assets/sprites/buildings/crystal_assets_128/crystal_currency_128.png"

static var _crystal_cache: Texture2D
static var _mineral_cache: Texture2D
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
		BuildingDef.Kind.CRYSTAL_EXTRACTOR:
			return "crystal_extractor"
		BuildingDef.Kind.COLLECTOR_HUB:
			return "collector_hub"
	return "wall"


static func icon_for_kind(kind: BuildingDef.Kind) -> Texture2D:
	return icon_for(key_for_kind(kind))


static func icon_for_def(def: BuildingDef, level: int = 1) -> Texture2D:
	if def == null:
		return _fallback_icon()
	return _icon(key_for_kind(def.kind), level, def.max_level)


static func icon_for(building_key: String) -> Texture2D:
	var def := ConstructionManager.def_for(building_key)
	return _icon(ConstructionManager.base_key(building_key), ConstructionManager.level_for(building_key), def.max_level if def != null else 1)


static func _icon(building_key: String, level: int, max_level: int) -> Texture2D:
	var picture := ModelPictures.structure(building_key, level, max_level)
	return picture if picture != null else _fallback_icon()


## Which of `count` looks a structure has: equal steps over all its levels.
static func stage(level: int, max_level: int, count: int) -> int:
	var level_count := maxi(max_level, 1)
	@warning_ignore("integer_division")
	return mini((clampi(level, 1, level_count) - 1) * count / level_count, count - 1)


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


static func mineral_icon() -> Texture2D:
	if _mineral_cache == null:
		var image := (load(MINERAL_CURRENCY_PATH) as Texture2D).get_image()
		image.resize(CRYSTAL_ICON_SIZE, CRYSTAL_ICON_SIZE, Image.INTERPOLATE_LANCZOS)
		_mineral_cache = ImageTexture.create_from_image(image)
	return _mineral_cache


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


static func _fallback_icon() -> Texture2D:
	if _fallback_cache != null:
		return _fallback_cache
	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	image.fill_rect(Rect2i(4, 4, SIZE - 8, SIZE - 8), Color(0.6, 0.6, 0.6, 1.0))
	_fallback_cache = ImageTexture.create_from_image(image)
	return _fallback_cache

class_name SkillIcons
extends RefCounted
## Runtime-drawn skill icons (no art dependency, headless-safe) — same idea as
## BuildingIcons.crystal_icon(). Add new skill ids here as actives land.

const SIZE := 64
const SEEK_COLOR := Color(0.35, 0.7, 1.0, 1.0)
const SEEK_ACCENT := Color(0.85, 0.95, 1.0, 1.0)
const REPAIR_COLOR := Color(0.35, 0.9, 0.65, 1.0)
const REPAIR_ACCENT := Color(0.85, 1.0, 0.9, 1.0)

static var _cache: Dictionary = {}


static func icon_for(skill_id: String) -> Texture2D:
	if _cache.has(skill_id):
		return _cache[skill_id] as Texture2D
	var texture: Texture2D
	match skill_id:
		"seek":
			texture = seek_icon()
		"repair":
			texture = repair_icon()
		"plunder":
			## Hunter Plunder (WP-32): the Crystal it pays out.
			texture = BuildingIcons.crystal_icon()
		_:
			## Hunter Sprint / Breaker / Frenzy / Phase use the stat icon named in their SkillDef.
			texture = _stat_icon_for(skill_id)
			if texture == null:
				texture = _fallback_icon()
	_cache[skill_id] = texture
	return texture


static func _stat_icon_for(skill_id: String) -> Texture2D:
	for skill in HunterSkills.DEFS:
		if skill.id == skill_id and skill.icon_stat >= 0:
			return StatIcons.icon_large(skill.icon_stat)
	return null


static func seek_icon() -> ImageTexture:
	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var center := Vector2(SIZE * 0.5, SIZE * 0.5)
	_draw_ring(image, center, 22, SEEK_COLOR, 2)
	_draw_ring(image, center, 12, SEEK_COLOR, 1)
	## Reticle ticks: Seek reveals a spot you aim at (WP-43).
	var c := Vector2i(center)
	for tick in [Rect2i(c.x - 1, c.y - 30, 3, 10), Rect2i(c.x - 1, c.y + 20, 3, 10),
			Rect2i(c.x - 30, c.y - 1, 10, 3), Rect2i(c.x + 20, c.y - 1, 10, 3)]:
		image.fill_rect(tick, SEEK_ACCENT)
	## Center pip.
	image.fill_rect(Rect2i(int(center.x) - 2, int(center.y) - 2, 4, 4), SEEK_ACCENT)
	return ImageTexture.create_from_image(image)


static func repair_icon() -> ImageTexture:
	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var center := Vector2(SIZE * 0.5, SIZE * 0.5)
	_draw_ring(image, center, 22, REPAIR_COLOR, 2)
	image.fill_rect(Rect2i(int(center.x) - 2, int(center.y) - 10, 4, 20), REPAIR_ACCENT)
	image.fill_rect(Rect2i(int(center.x) - 10, int(center.y) - 2, 20, 4), REPAIR_ACCENT)
	return ImageTexture.create_from_image(image)


static func _draw_ring(image: Image, center: Vector2, radius: int, color: Color, thickness: int) -> void:
	for y in range(SIZE):
		for x in range(SIZE):
			var d := Vector2(x + 0.5, y + 0.5).distance_to(center)
			if absf(d - float(radius)) <= float(thickness) * 0.5 + 0.25:
				image.set_pixel(x, y, color)


static func _fallback_icon() -> Texture2D:
	const FALLBACK_ID := "_fallback"
	if _cache.has(FALLBACK_ID):
		return _cache[FALLBACK_ID] as Texture2D
	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	image.fill_rect(Rect2i(8, 8, SIZE - 16, SIZE - 16), Color(0.55, 0.55, 0.6, 1.0))
	var texture := ImageTexture.create_from_image(image)
	_cache[FALLBACK_ID] = texture
	return texture

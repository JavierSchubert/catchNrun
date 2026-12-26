class_name SkillIcons
extends RefCounted
## Skill icons (art/icons/make_icons.py). Add new skill ids here as actives land.

const SIZE := 64
const SEEK := preload("res://assets/sprites/icons/skill_seek.png")
const REPAIR := preload("res://assets/sprites/icons/skill_repair.png")
const BREAKER := preload("res://assets/sprites/icons/skill_breaker.png")
const PLUNDER := preload("res://assets/sprites/icons/skill_plunder.png")
const PHASE := preload("res://assets/sprites/icons/skill_phase.png")

static var _cache: Dictionary = {}


static func icon_for(skill_id: String) -> Texture2D:
	if _cache.has(skill_id):
		return _cache[skill_id] as Texture2D
	var texture: Texture2D
	match skill_id:
		"seek":
			texture = SEEK
		"repair":
			texture = REPAIR
		"plunder":
			texture = PLUNDER
		"breaker":
			texture = BREAKER
		"phase":
			texture = PHASE
		_:
			## Hunter Sprint / Frenzy use the stat icon named in their SkillDef.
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

class_name ModelPictures
extends RefCounted
## HUD pictures of the 3D models (assets/pictures): portraits, structure icons, shop.
## The minimap pictures belong to the maps (MapCatalog.picture).
## Taken by tests/world3d/hud_pictures_playground.tscn; loads no 3D models itself.

const FOLDER := "res://assets/pictures/"
const SIZE := 256
## In the order of the looks (SkinProgress): five light ones, then five dark ones.
const RUNNERS: Array[Texture2D] = [
	preload("res://assets/pictures/runner_core.webp"),
	preload("res://assets/pictures/runner_arc.webp"),
	preload("res://assets/pictures/runner_shield.webp"),
	preload("res://assets/pictures/runner_orbit.webp"),
	preload("res://assets/pictures/runner_spire.webp"),
	preload("res://assets/pictures/runner_core_dark.webp"),
	preload("res://assets/pictures/runner_arc_dark.webp"),
	preload("res://assets/pictures/runner_shield_dark.webp"),
	preload("res://assets/pictures/runner_orbit_dark.webp"),
	preload("res://assets/pictures/runner_spire_dark.webp"),
]
const HUNTERS: Array[Texture2D] = [
	preload("res://assets/pictures/hunter_guardian_light.webp"),
	preload("res://assets/pictures/hunter_specter_light.webp"),
	preload("res://assets/pictures/hunter_archon_light.webp"),
	preload("res://assets/pictures/hunter_phaseblade_light.webp"),
	preload("res://assets/pictures/hunter_conduit_light.webp"),
	preload("res://assets/pictures/hunter_guardian.webp"),
	preload("res://assets/pictures/hunter_specter.webp"),
	preload("res://assets/pictures/hunter_archon.webp"),
	preload("res://assets/pictures/hunter_phaseblade.webp"),
	preload("res://assets/pictures/hunter_conduit.webp"),
]
## Building key (BuildingIcons.key_for_kind) -> one picture per set of parts.
const STRUCTURES := {
	"wall": [
		preload("res://assets/pictures/wall_1.webp"),
		preload("res://assets/pictures/wall_2.webp"),
		preload("res://assets/pictures/wall_3.webp"),
		preload("res://assets/pictures/wall_4.webp"),
	],
	"tower": [
		preload("res://assets/pictures/tower_1.webp"),
		preload("res://assets/pictures/tower_2.webp"),
		preload("res://assets/pictures/tower_3.webp"),
		preload("res://assets/pictures/tower_4.webp"),
	],
	"crystal_mine": [
		preload("res://assets/pictures/crystal_mine_1.webp"),
		preload("res://assets/pictures/crystal_mine_2.webp"),
		preload("res://assets/pictures/crystal_mine_3.webp"),
	],
	"heal_tower": [
		preload("res://assets/pictures/heal_tower_1.webp"),
		preload("res://assets/pictures/heal_tower_2.webp"),
		preload("res://assets/pictures/heal_tower_3.webp"),
		preload("res://assets/pictures/heal_tower_4.webp"),
	],
	"research_center": [
		preload("res://assets/pictures/research_center_1.webp"),
		preload("res://assets/pictures/research_center_2.webp"),
		preload("res://assets/pictures/research_center_3.webp"),
	],
	"crystal_extractor": [
		preload("res://assets/pictures/crystal_extractor_1.webp"),
		preload("res://assets/pictures/crystal_extractor_2.webp"),
		preload("res://assets/pictures/crystal_extractor_3.webp"),
		preload("res://assets/pictures/crystal_extractor_4.webp"),
		preload("res://assets/pictures/crystal_extractor_5.webp"),
		preload("res://assets/pictures/crystal_extractor_6.webp"),
	],
	"collector_hub": [
		preload("res://assets/pictures/collector_hub.webp"),
	],
}
const DRONE := preload("res://assets/pictures/collector_drone_2.webp")
const SHOP := preload("res://assets/pictures/item_shop.webp")


const RUNNER_NAMES: Array[String] = ["Core", "Arc", "Shield", "Orbit", "Spire"]
const HUNTER_NAMES: Array[String] = ["Guardian", "Specter", "Archon", "Phaseblade", "Conduit"]


static func skin_name(index: int, role: int) -> String:
	var names := HUNTER_NAMES if role == RoleConfig.Role.HUNTER else RUNNER_NAMES
	return ("Dark " if SkinProgress.is_dark(index) else "") + names[SkinProgress.model_of(index)]


static func portrait(sprite_index: int, role: int) -> Texture2D:
	var pictures := HUNTERS if role == RoleConfig.Role.HUNTER else RUNNERS
	return pictures[clampi(sprite_index, 0, pictures.size() - 1)]


## Null for an unknown key.
static func structure(building_key: String, level: int, max_level: int) -> Texture2D:
	var pictures: Array = STRUCTURES.get(building_key, [])
	return pictures[BuildingIcons.stage(level, max_level, pictures.size())] if not pictures.is_empty() else null

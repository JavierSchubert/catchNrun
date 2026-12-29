class_name Guidance
extends RefCounted
## Fewer choices for new players (docs/ui_audio.README.md, option "Hints"): which build buttons are
## of use yet, and which skill or item is a good next choice. Pure rules; the panels show them.

const TEXT := "Recommended"
const COLOR := Color(0.98, 0.84, 0.4)

## Build key -> what must have been owned before its button appears. Everything else is there from
## the start.
const BUILD_AFTER := {
	"research_center": BuildingDef.Kind.TOWER,
	"collector_hub": BuildingDef.Kind.RESEARCH_CENTER,
	"crystal_extractor": BuildingDef.Kind.RESEARCH_CENTER,
}
## A sound order for the first items: hit harder, live longer, then break Walls. Goes round by
## round, one level each.
const ITEM_ORDER: Array[String] = [
	"shop_blade", "shop_vitality", "shop_siege_hammer", "shop_attack_speed", "shop_armor", "shop_boots",
]


## `owned`: Callable(kind) -> bool.
static func build_shown(key: String, owned: Callable) -> bool:
	return not BUILD_AFTER.has(key) or owned.call(BUILD_AFTER[key]) \
		or owned.call(ConstructionManager.def_for(key).kind)


## Skill slot for the next point, -1 without one: the same choice as the Hunter bot.
static func skill_slot(hunter: Unit) -> int:
	return HunterBotBrain.rank_up_slot(hunter.skill_ranks, hunter.level, hunter.skill_loadout)


## Item id to buy (or save for) next, "" without one.
static func item(inventory: PackedStringArray) -> String:
	var best := ""
	var best_level := 0
	for id in ITEM_ORDER:
		var entry := ShopCatalog.item_by_id(id)
		var level := ShopCatalog.level_of(inventory, id)
		if entry.is_empty() or ShopCatalog.is_max_level(entry, level) or not ShopCatalog.has_room(inventory, id):
			continue
		if best.is_empty() or level < best_level:
			best = id
			best_level = level
	return best


## A gold frame with a small tag on a card, or neither.
static func mark(card: Control, on: bool) -> void:
	var old := card.get_node_or_null("Recommended")
	if not on:
		if old != null:
			card.remove_child(old)
			old.queue_free()
		return
	if old != null:
		return
	var frame := Panel.new()
	frame.name = "Recommended"
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var style := StyleBoxFlat.new()
	style.draw_center = false
	style.border_color = COLOR
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	frame.add_theme_stylebox_override("panel", style)
	card.add_child(frame)
	var tag := Label.new()
	tag.text = TEXT
	tag.add_theme_font_size_override("font_size", 10)
	tag.add_theme_color_override("font_color", Color(0.1, 0.08, 0.02))
	var fill := StyleBoxFlat.new()
	fill.bg_color = COLOR
	fill.set_corner_radius_all(4)
	fill.content_margin_left = 5.0
	fill.content_margin_right = 5.0
	tag.add_theme_stylebox_override("normal", fill)
	frame.add_child(tag)
	tag.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	tag.position.y = 1.0

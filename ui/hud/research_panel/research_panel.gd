class_name ResearchPanel
extends Control
## Research dock of the own Research Center (WP-27 U-4, WP-41, docs/research.README.md): a slim
## column on the left screen edge (HudDock, shared with the Item Shop), no full-screen dim.
## Tabs Tower / Base / Character, one UpgradeRow per research: icon, name + `Lv N`, what the
## next level does, price. A row that cannot be started is dimmed (disabled) with the reason as
## tooltip (ResearchCatalog.status_text); the running research shows its progress on its row,
## and Cancel refunds research_cancel_refund of its price.
##
## The dock belongs to the selection (WP-41, StarCraft-style): it opens when exactly one own
## Research Center gets selected (or via [E] Research in the building panel) and closes as soon
## as the selection changes to anything else, on Esc, on RMB on the dock, on ×, and by itself
## when the center is gone. Presentation only: the host checks every start / cancel
## (ConstructionManager → ResearchLab).

const GROUP := "research_ui"
## Preloaded so the panel does not depend on the global class cache.
const UpgradeRowScript := preload("res://ui/hud/widgets/upgrade_row.gd")
const HudDock := preload("res://ui/hud/widgets/hud_dock.gd")
const TAB_NAMES := ["Tower", "Base", "Character"]

@onready var _frame: Control = %Frame
@onready var _title: Label = %Title
@onready var _hint: Label = %Hint
@onready var _tab_buttons: Array[Button] = [%TowerTab, %BaseTab, %CharacterTab]
@onready var _card_list: VBoxContainer = %CardList
@onready var _cancel_button: Button = %CancelButton
@onready var _close_button: Button = %CloseButton

var _center: Building = null
var _tab: ResearchDef.Tab = ResearchDef.Tab.TOWER
var _signature := ""
var _cards: Dictionary = {} ## research id -> UpgradeRow of the current tab


func _ready() -> void:
	add_to_group(GROUP)
	add_to_group(HudDock.GROUP)
	## Only the dock column takes the mouse; everything around it reaches the world.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	HudDock.apply_layout(_frame)
	visible = false
	for index in _tab_buttons.size():
		_tab_buttons[index].text = TAB_NAMES[index]
		_tab_buttons[index].pressed.connect(show_tab.bind(index))
	_cancel_button.pressed.connect(_on_cancel_pressed)
	_close_button.pressed.connect(close_panel)
	set_process(false)
	set_process_input(true)
	## The selection manager may join the tree after the HUD.
	_connect_selection.call_deferred()


func is_open() -> bool:
	return visible


## Opens the panel for `center` (an own, alive Research Center).
func open_for(center: Building) -> void:
	if center == null or not is_instance_valid(center) or not center.is_research_center():
		return
	_connect_selection()
	HudDock.close_others(self)
	HudDock.apply_layout(_frame)
	if _center != center:
		_signature = ""
	_center = center
	visible = true
	set_process(true)
	_refresh(true)


func close_panel() -> void:
	visible = false
	set_process(false)
	_center = null
	_signature = ""


## HudDock: another dock opened.
func close_dock() -> void:
	if visible:
		close_panel()


func show_tab(tab: int) -> void:
	_tab = clampi(tab, 0, TAB_NAMES.size() - 1) as ResearchDef.Tab
	_refresh(true)


func current_tab() -> ResearchDef.Tab:
	return _tab


## The row of `research_id` in the current tab (tests), or null.
func card_for(research_id: String) -> Button:
	return _cards.get(research_id) as Button


func _process(_delta: float) -> void:
	_refresh(false)


## RMB on the dock closes it. Clicks elsewhere are left alone: a world click that changes the
## selection closes the dock through _on_selection_changed, while clicks on other HUD panels
## (e.g. [R] Upgrade of the selected center) keep it open.
func _input(event: InputEvent) -> void:
	if not visible or not HudDock.is_command_press(event):
		return
	var click := event as InputEventMouseButton
	if click.button_index == MOUSE_BUTTON_RIGHT and HudDock.press_inside(_frame, click):
		close_panel()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
			close_panel()
			get_viewport().set_input_as_handled()


func _connect_selection() -> void:
	if not is_inside_tree():
		return
	var manager := get_tree().get_first_node_in_group("selection_manager") as SelectionManager
	if manager != null and not manager.selection_changed.is_connected(_on_selection_changed):
		manager.selection_changed.connect(_on_selection_changed)


## Selecting exactly one own Research Center shows its dock; any other selection hides it.
func _on_selection_changed(selected: Node) -> void:
	var center := _single_own_center(selected)
	if center != null:
		if not visible or center != _center:
			open_for(center)
		return
	if visible:
		close_panel()


func _single_own_center(selected: Node) -> Building:
	if not selected is Building or not is_instance_valid(selected):
		return null
	var building := selected as Building
	if building.def == null or not building.is_research_center():
		return null
	if building.owner_peer_id != GameManager.local_peer_id():
		return null
	var manager := get_tree().get_first_node_in_group("selection_manager") as SelectionManager
	if manager != null and manager.selected_group.size() > 1:
		return null
	return building


func _refresh(force: bool) -> void:
	if _center == null or not is_instance_valid(_center) or _center.is_queued_for_deletion() \
			or not _center.is_attackable():
		close_panel()
		return
	var lab := _center.research_lab()
	if lab == null:
		close_panel()
		return
	var peer_id := _center.owner_peer_id
	var crystals := GameManager.crystals_for(peer_id)
	var levels := GameManager.research_levels(peer_id)
	var signature := "%d|%d|%d|%s|%s|%d|%s|%d" % [
		_tab, _center.level, _center.state, _center.research_id,
		str(ceilf(_center.research_left)), int(crystals), str(levels), int(lab.progress() * 100.0),
	]
	if not force and signature == _signature:
		return
	_signature = signature
	for index in _tab_buttons.size():
		_tab_buttons[index].set_pressed_no_signal(index == _tab)
	_title.text = "Research Center — Lv %d / %d" % [_center.level, _center.def.max_level]
	_hint.text = _hint_text(lab)
	_cancel_button.visible = lab.is_running()
	if lab.is_running():
		var share := _center.def.research_cancel_refund
		_cancel_button.text = "Cancel research (refund %d)" % int(roundf(lab.cost_of_next(_center.research_id) * share))
	_rebuild_cards(lab, levels, crystals)


func _hint_text(lab: ResearchLab) -> String:
	if _center.state == Building.State.UNDER_CONSTRUCTION:
		return "The Research Center is still being built."
	if lab.is_running():
		var def := ResearchCatalog.get_def(_center.research_id)
		return "Researching %s — %s s left. One research at a time." % [
			def.display_name if def != null else _center.research_id,
			StatIcons.short_number(ceilf(_center.research_left)),
		]
	return "Tier %d unlocked (one tier per center level). Research stays yours even if the center falls." % _center.level


func _rebuild_cards(lab: ResearchLab, levels: Dictionary, crystals: float) -> void:
	for child in _card_list.get_children():
		_card_list.remove_child(child)
		child.queue_free()
	_cards.clear()
	for def in ResearchCatalog.in_tab(_tab):
		var card := _make_card(def, lab, levels, crystals)
		_card_list.add_child(card)
		_cards[def.id] = card


func _make_card(def: ResearchDef, lab: ResearchLab, levels: Dictionary, crystals: float) -> Button:
	var level := int(levels.get(def.id, 0))
	var maxed := level >= def.max_level
	var running := _center.research_id == def.id
	var status := lab.start_status(def.id)
	var cost := lab.cost_of_next(def.id)
	var affordable := crystals >= cost
	var card := UpgradeRowScript.new()
	card.disabled = running or maxed or status != ResearchCatalog.Status.OK or not affordable
	## Headline = the next level's number, detail = what it is; the description lives in the
	## tooltip (the row is one slim line).
	var parts := effect_parts(def, level if maxed else level + 1)
	var headline := "Max" if maxed else parts[0]
	var detail: String = parts[1]
	if running:
		detail = "Researching — %s s" % StatIcons.short_number(ceilf(_center.research_left))
	card.set_entry(icon_for(def, level if maxed else level + 1), def.display_name, headline, detail)
	if maxed or running:
		card.clear_cost()
	else:
		card.set_cost(cost, affordable)
	card.set_level(level)
	card.set_custom_tooltip(_tooltip(def, level, status, affordable, running))
	if running:
		_add_progress_bar(card, lab.progress())
	card.pressed.connect(_on_card_pressed.bind(def.id))
	return card


## The picture of a research: what it unlocks, else its stat icon.
static func icon_for(def: ResearchDef, level: int) -> Texture2D:
	match def.id:
		ResearchCatalog.MINERAL_MINING:
			return BuildingIcons.mineral_icon()
		ResearchCatalog.CRYSTAL_EXTRACTORS:
			return BuildingIcons.icon_for(ConstructionManager.extractor_key(clampi(level, 1, def.max_level)))
		ResearchCatalog.MINERAL_COLLECTORS:
			return ModelPictures.DRONE
	return StatIcons.icon_large(def.icon_stat)


func _tooltip(def: ResearchDef, level: int, status: ResearchCatalog.Status, affordable: bool, running: bool) -> String:
	var lines := PackedStringArray([def.display_name, def.description])
	if level > 0:
		lines.append("Now (Lv %d): %s" % [level, effect_text(def, level)])
	if level < def.max_level:
		lines.append("Next (Lv %d): %s — %d Crystals, %s s" % [
			level + 1, effect_text(def, level + 1), int(def.cost_for_level(level + 1)),
			StatIcons.short_number(def.seconds_for_level(level + 1)),
		])
	if running:
		lines.append("Researching now")
	elif status != ResearchCatalog.Status.OK:
		lines.append(ResearchCatalog.status_text(def.id, status, level + 1))
	elif not affordable:
		lines.append("Not enough Crystals")
	return "\n".join(lines)


## Thin progress strip along the bottom edge of the running research's row.
func _add_progress_bar(card: Control, ratio: float) -> void:
	var bar := ProgressBar.new()
	bar.name = "ResearchProgress"
	bar.show_percentage = false
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.step = 0.0
	bar.value = ratio
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.anchor_left = 0.0
	bar.anchor_right = 1.0
	bar.anchor_top = 1.0
	bar.anchor_bottom = 1.0
	bar.offset_left = 46.0
	bar.offset_right = -6.0
	bar.offset_top = -6.0
	bar.offset_bottom = -2.0
	## Flat styles without content margins, so the theme cannot make the strip taller.
	var background := StyleBoxFlat.new()
	background.bg_color = Color(0.0, 0.0, 0.0, 0.45)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.45, 0.8, 1.0, 1.0)
	bar.add_theme_stylebox_override("background", background)
	bar.add_theme_stylebox_override("fill", fill)
	card.add_child(bar)


## What research `def` does at `level` in one line ("-30 % speed", "+40 % range"; tooltips).
static func effect_text(def: ResearchDef, level: int) -> String:
	var parts := effect_parts(def, level)
	return ("%s %s" % [parts[0], parts[1]]).strip_edges()


## [number, what] for research `def` at `level`: the card's big and small line
## (["-30 %", "speed"], ["+25", "HP"]). ["", ""] for level 0 / no def.
static func effect_parts(def: ResearchDef, level: int) -> PackedStringArray:
	if def == null or level <= 0:
		return PackedStringArray(["", ""])
	var value := def.value(level)
	var pct := "%s %%" % StatIcons.short_number(value * 100.0)
	match def.id:
		ResearchCatalog.TOWER_FOCUS:
			return PackedStringArray(["+" + pct, "max damage"])
		ResearchCatalog.TOWER_FROST:
			return PackedStringArray(["-" + pct, "speed"])
		ResearchCatalog.TOWER_WOUND:
			return PackedStringArray(["-" + pct, "heal"])
		ResearchCatalog.TOWER_WARDEN:
			return PackedStringArray(["+" + pct, "range"])
		ResearchCatalog.WALL_SHIELD:
			return PackedStringArray([pct, "shield"])
		ResearchCatalog.HEAL_EMERGENCY:
			return PackedStringArray([pct, "burst heal"])
		ResearchCatalog.HEAL_SHIELD:
			return PackedStringArray([pct, "to shield"])
		ResearchCatalog.REPAIR_EFFICIENCY:
			return PackedStringArray(["+" + pct, "repair"])
		ResearchCatalog.TOUGHNESS:
			return PackedStringArray(["+%s" % StatIcons.short_number(value), "HP"])
		ResearchCatalog.FIRST_AID:
			return PackedStringArray(["%s/s" % StatIcons.short_number(value), "regen"])
		ResearchCatalog.MINERAL_MINING:
			return PackedStringArray([StatIcons.short_number(value), "Minerals / load"])
		ResearchCatalog.CRYSTAL_EXTRACTORS:
			var extractor := ConstructionManager.EXTRACTOR_DEF
			return PackedStringArray(["+%s / %ss" % [
				StatIcons.short_number(extractor.income_for_level(int(value))), StatIcons.short_number(extractor.extractor_interval),
			], "Extractor tier %d" % int(value)])
		ResearchCatalog.MINERAL_COLLECTORS:
			return PackedStringArray([StatIcons.short_number(value), "Collector" if value <= 1.0 else "Collectors"])
		ResearchCatalog.LIGHT_FEET:
			return PackedStringArray(["+" + pct, "speed"])
		ResearchCatalog.DODGE_ROLL:
			return PackedStringArray(["%s s" % StatIcons.short_number(value), "cooldown"])
	return PackedStringArray([StatIcons.short_number(value), ""])


func _on_card_pressed(research_id: String) -> void:
	var manager := _construction_manager()
	if manager == null or _center == null:
		return
	manager.request_start_research(_center.name, research_id)


func _on_cancel_pressed() -> void:
	var manager := _construction_manager()
	if manager == null or _center == null:
		return
	manager.request_cancel_research(_center.name)


func _construction_manager() -> ConstructionManager:
	var tree := get_tree()
	if tree == null:
		return null
	return tree.get_first_node_in_group("construction_manager") as ConstructionManager

extends Node
## WP-27 (Lastenheft §5.1 F-1 … F-5, U-4, U-5; docs/research.README.md): the Research Center
## and its research flow on the host (offline peer 1 = host, a Runner), the research panel and
## the Tower specialization buttons of the building panel.
##   godot --headless --path . res://tests/research/research_center_test.tscn

const CENTER_SCENE := preload("res://src/buildings/research_center.tscn")
const TOWER_SCENE := preload("res://src/buildings/tower.tscn")
const ActionButton := preload("res://ui/hud/widgets/hotkey_action_button.gd")
const TowerSpecText := preload("res://src/research/tower_spec_text.gd")
const WALL_SCENE := preload("res://src/buildings/wall.tscn")
const MINE_SCENE := preload("res://src/buildings/crystal_mine.tscn")
const OWNER := 1
const BUDGET := 100000.0

var _failures: PackedStringArray = PackedStringArray()

@onready var _construction: ConstructionManager = %ConstructionManager
@onready var _selection: SelectionManager = %SelectionManager
@onready var _panel: BuildingPanel = %BuildingPanel
@onready var _research_panel: ResearchPanel = %ResearchPanel


func _ready() -> void:
	GameManager.prepare_game_test()
	_set_crystals(BUDGET)
	## Drive the panels by hand so the checks never race their own _process.
	_panel.set_process(false)
	_selection.set_process(false)
	_test_one_center_per_player()
	_test_upgrade_requirements()
	_test_mining_research_needs_loops()
	_test_start_rules()
	_test_start_countdown_finish()
	_test_cancel_refund()
	_test_requirement_and_max_level()
	_test_destroy_refunds_and_research_survives()
	_test_demolish_refunds()
	_test_other_player_cannot_research()
	_test_building_panel_research_button()
	_test_research_panel()
	_test_spec_buttons()
	await _test_extractors()
	await _test_collector_rules()
	if _failures.is_empty():
		print("PASS: research center")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _test_one_center_per_player() -> void:
	_check(not _construction.is_capped(OWNER, "research_center", false), "no center yet: not capped")
	var center := _center("CapCenter")
	_check(_construction.owns_research_center(OWNER), "the player owns a Research Center")
	_check(_construction.research_center_for(OWNER) == center, "research_center_for finds it")
	_check(_construction.is_capped(OWNER, "research_center", false), "a second center is capped")
	_check(_construction.place_now(OWNER, "research_center", Vector2i(10, 10)) == ConstructionManager.PlaceResult.REJECTED,
		"the host rejects a second Research Center")
	_check(ConstructionManager.def_for("research_center").kind == BuildingDef.Kind.RESEARCH_CENTER,
		"research_center is a buildable key")
	_free(center)
	_check(not _construction.is_capped(OWNER, "research_center", false), "after it is gone a new one may be built")


## Crystal Extractors (docs/economy.README.md §2.2): every tier has to be researched, costs its own
## price once, is never upgraded, pays its own rate, and only so many may stand at a time.
func _test_extractors() -> void:
	var research := ResearchCatalog.get_def(ResearchCatalog.CRYSTAL_EXTRACTORS)
	var def := ConstructionManager.def_for(ConstructionManager.EXTRACTOR)
	for key in ["crystal_extractor_0", "crystal_extractor_%d" % (def.max_level + 1), "crystal_extractor_x"]:
		_check(ConstructionManager.def_for(key) == null, "%s is not a building" % key)
	_set_crystals(def.cost_for_level(def.max_level) * def.extractor_limit * 2.0)
	GameManager.set_research_level(OWNER, research.id, 0)
	_eq(_place(ConstructionManager.extractor_key(1), 0), ConstructionManager.PlaceResult.REJECTED, "no Extractor without the research")
	GameManager.set_research_level(OWNER, research.id, 2)
	_eq(_place(ConstructionManager.extractor_key(3), 0), ConstructionManager.PlaceResult.REJECTED, "tier 3 needs research level 3")
	var before := GameManager.crystals_for(OWNER)
	_eq(_place(ConstructionManager.extractor_key(2), 0), ConstructionManager.PlaceResult.PLACED, "tier 2 can be placed")
	_near(before - GameManager.crystals_for(OWNER), def.cost_for_level(2), "placing it costs the price of tier 2")
	var extractor := _placed(BuildingDef.Kind.CRYSTAL_EXTRACTOR)
	_eq(extractor.level, 2, "it stands as tier 2")
	_near(extractor.max_health, def.hp_for_level(2), "with the health of tier 2")
	before = GameManager.crystals_for(OWNER)
	extractor.server_tick(def.extractor_interval)
	_near(GameManager.crystals_for(OWNER), before, "it pays nothing while it is being built")
	extractor.server_tick(def.build_seconds_for_level(2))
	_check(extractor.state == Building.State.IDLE and extractor.level == 2, "it is finished as tier 2")
	before = GameManager.crystals_for(OWNER)
	extractor.server_tick(def.extractor_interval)
	_near(GameManager.crystals_for(OWNER) - before, def.income_for_level(2), "a tick pays the output of tier 2")
	_check(not extractor.can_upgrade(), "an Extractor is never upgraded")
	_near(extractor.invested_crystals(), def.cost_for_level(2) * def.extractor_bounty_weight, "the bounty counts its own price only")
	for i in range(1, def.extractor_limit):
		_eq(_place(ConstructionManager.extractor_key(1), i), ConstructionManager.PlaceResult.PLACED, "Extractor %d" % (i + 1))
		await get_tree().physics_frame
	_eq(_place(ConstructionManager.extractor_key(1), def.extractor_limit), ConstructionManager.PlaceResult.REJECTED, "the limit counts every tier")
	## Higher tiers ask for a higher Research Center.
	for level in range(1, research.max_level + 1):
		var levels := {research.id: level - 1}
		var center_level := research.tier_for_level(level)
		_eq(ResearchCatalog.start_status(research.id, levels, center_level, false), ResearchCatalog.Status.OK, "level %d with center Lv %d" % [level, center_level])
		_eq(ResearchCatalog.start_status(research.id, levels, center_level - 1, false), ResearchCatalog.Status.NEEDS_TIER, "level %d not below it" % level)
	_test_extractor_buttons()
	_clear_placed()


## The [E] slot builds the picked tier, keys 1–6 pick it.
func _test_extractor_buttons() -> void:
	_eq(_panel.placed_key(ConstructionManager.EXTRACTOR), ConstructionManager.extractor_key(2), "the best researched tier is picked first")
	_panel._on_tier_pressed(1)
	_eq(_panel.placed_key(ConstructionManager.EXTRACTOR), ConstructionManager.extractor_key(1), "the player picks another one")
	_panel._on_tier_pressed(6)
	_eq(_panel.extractor_tier(), 2, "never more than researched")
	_eq(_panel.placed_key("wall"), "wall", "other structures have no tiers")
	_panel._picked_tier = 0
	_panel._disarm()


## Collector Hub: allowed count = research level.
func _test_collector_rules() -> void:
	var def := ConstructionManager.def_for(ConstructionManager.COLLECTOR_HUB)
	_set_crystals(def.cost_for_level(1) * 4.0)
	GameManager.set_research_level(OWNER, ResearchCatalog.MINERAL_COLLECTORS, 0)
	_eq(_place(ConstructionManager.COLLECTOR_HUB, 0), ConstructionManager.PlaceResult.REJECTED, "no Collector Hub without the research")
	GameManager.set_research_level(OWNER, ResearchCatalog.MINERAL_COLLECTORS, 1)
	_eq(_place(ConstructionManager.COLLECTOR_HUB, 0), ConstructionManager.PlaceResult.PLACED, "research level 1 allows one")
	await get_tree().physics_frame
	_eq(_place(ConstructionManager.COLLECTOR_HUB, 1), ConstructionManager.PlaceResult.REJECTED, "but not two")
	GameManager.set_research_level(OWNER, ResearchCatalog.MINERAL_COLLECTORS, 2)
	_eq(_place(ConstructionManager.COLLECTOR_HUB, 1), ConstructionManager.PlaceResult.PLACED, "level 2 allows the second")
	_test_drone_production(def)
	_clear_placed()
	GameManager.set_research_level(OWNER, ResearchCatalog.MINERAL_COLLECTORS, 0)
	GameManager.set_research_level(OWNER, ResearchCatalog.CRYSTAL_EXTRACTORS, 0)
	_set_crystals(BUDGET)


## The Hub builds drones for Crystals, one after the other, up to a limit per finished Hub.
func _test_drone_production(def: BuildingDef) -> void:
	var hub := _placed(BuildingDef.Kind.COLLECTOR_HUB)
	hub.process_mode = Node.PROCESS_MODE_DISABLED
	_set_crystals(def.collector_drone_cost * (def.collector_drone_limit + 2))
	_check(not _construction._server_drone(OWNER, hub.name), "no drones while the Hub is being built")
	hub.server_tick(def.build_seconds_for_level(1))
	_check(not _construction._server_drone(OWNER + 1, hub.name), "nor for somebody else")
	var before := GameManager.crystals_for(OWNER)
	for i in def.collector_drone_limit:
		_check(_construction._server_drone(OWNER, hub.name), "drone %d is ordered" % (i + 1))
	_near(before - GameManager.crystals_for(OWNER), def.collector_drone_cost * def.collector_drone_limit, "each costs its price")
	_check(not _construction._server_drone(OWNER, hub.name), "not more than the limit")
	hub.server_tick(def.collector_drone_seconds * 0.5)
	_eq(get_tree().get_node_count_in_group(CollectorDrone.GROUP), 0, "a drone takes its time")
	hub.server_tick(def.collector_drone_seconds * 0.5)
	_eq(get_tree().get_node_count_in_group(CollectorDrone.GROUP), 1, "then it leaves the Hub")
	var drone := get_tree().get_first_node_in_group(CollectorDrone.GROUP) as CollectorDrone
	_eq(drone.owner_peer_id, OWNER, "and belongs to the player")
	_eq(hub.drone_factory().queued, def.collector_drone_limit - 1, "the next one is in work")
	_eq(HudMode.resolve(drone, OWNER, true), HudMode.Mode.NONE, "a selected drone builds nothing")
	drone.free()
	_check(hub.drone_factory().has_room(), "a lost drone makes room for a new one")


func _place(key: String, slot: int) -> ConstructionManager.PlaceResult:
	return _construction.place_now(OWNER, key, Vector2i(6 + slot * 3, 20))


func _placed(kind: BuildingDef.Kind) -> Building:
	for node in _construction.buildings_root.get_children():
		var building := node as Building
		if building != null and building.def.kind == kind and not building.is_queued_for_deletion():
			return building
	return null


func _clear_placed() -> void:
	for building: Building in _construction.buildings_root.get_children():
		_free(building)


func _test_start_rules() -> void:
	var center := _center("RulesCenter")
	var lab := center.research_lab()
	_check(lab != null, "a Research Center owns a ResearchLab")
	center.state = Building.State.UNDER_CONSTRUCTION
	_eq(lab.start_status(ResearchCatalog.TOWER_FROST), ResearchCatalog.Status.NOT_READY,
		"no research while the center is being built")
	center.state = Building.State.IDLE
	_eq(lab.start_status(ResearchCatalog.TOWER_WARDEN), ResearchCatalog.Status.NEEDS_TIER,
		"a tier 2 research needs center Lv 2")
	_check(not _construction._server_start_research(OWNER, center.name, ResearchCatalog.TOWER_WARDEN),
		"the host rejects a research above the center's tier")
	_eq(lab.start_status("nonsense"), ResearchCatalog.Status.UNKNOWN, "an unknown id is rejected")
	_eq(lab.start_status(ResearchCatalog.TOWER_FROST), ResearchCatalog.Status.OK, "tier 1 research can start")
	_free(center)


func _test_start_countdown_finish() -> void:
	var center := _center("FlowCenter")
	var lab := center.research_lab()
	var frost := ResearchCatalog.get_def(ResearchCatalog.TOWER_FROST)
	var before := GameManager.crystals_for(OWNER)
	_check(_construction._server_start_research(OWNER, center.name, frost.id), "Frost Lv 1 starts")
	_near(before - GameManager.crystals_for(OWNER), frost.cost_for_level(1), "starting charges the Lv 1 price")
	_eq(center.research_id, frost.id, "the center runs Frost")
	_near(center.research_total, frost.seconds_for_level(1), "the countdown is the Lv 1 time")
	_check(not _construction._server_start_research(OWNER, center.name, ResearchCatalog.TOWER_FOCUS),
		"one research at a time")
	_eq(lab.start_status(ResearchCatalog.TOWER_FOCUS), ResearchCatalog.Status.BUSY, "the others are BUSY")
	center.server_tick(frost.seconds_for_level(1) * 0.5)
	_near(lab.progress(), 0.5, "half the time is half the progress")
	_eq(GameManager.research_level(OWNER, frost.id), 0, "no level before the countdown ends")
	center.server_tick(frost.seconds_for_level(1) * 0.5 + 0.01)
	_eq(GameManager.research_level(OWNER, frost.id), 1, "the finished research is Frost Lv 1")
	_check(center.research_id.is_empty() and not lab.is_running(), "the center is free again")
	_near(lab.cost_of_next(frost.id), frost.cost_for_level(2), "the next start costs the Lv 2 price")
	_free(center)


func _test_cancel_refund() -> void:
	var center := _center("CancelCenter")
	var frost := ResearchCatalog.get_def(ResearchCatalog.TOWER_FROST)
	var level := GameManager.research_level(OWNER, frost.id)
	var price := frost.cost_for_level(level + 1)
	var before := GameManager.crystals_for(OWNER)
	_construction._server_start_research(OWNER, center.name, frost.id)
	var refund := _construction._server_cancel_research(OWNER, center.name)
	_near(refund, roundf(price * center.def.research_cancel_refund), "cancel refunds half the price")
	_near(before - GameManager.crystals_for(OWNER), price - refund, "the owner keeps the other half lost")
	_eq(GameManager.research_level(OWNER, frost.id), level, "a cancelled research adds no level")
	_check(center.research_id.is_empty(), "nothing runs after a cancel")
	_near(_construction._server_cancel_research(OWNER, center.name), 0.0, "cancelling nothing refunds nothing")
	_free(center)


func _test_requirement_and_max_level() -> void:
	var center := _center("GateCenter")
	var lab := center.research_lab()
	center.level = 3
	_eq(lab.start_status(ResearchCatalog.HEAL_SHIELD), ResearchCatalog.Status.NEEDS_REQUIREMENT,
		"Shield Restore needs Wall Shield first")
	GameManager.set_research_level(OWNER, ResearchCatalog.WALL_SHIELD, 1)
	_eq(lab.start_status(ResearchCatalog.HEAL_SHIELD), ResearchCatalog.Status.OK,
		"with Wall Shield researched Shield Restore can start")
	var focus := ResearchCatalog.get_def(ResearchCatalog.TOWER_FOCUS)
	GameManager.set_research_level(OWNER, focus.id, focus.max_level)
	_eq(lab.start_status(focus.id), ResearchCatalog.Status.MAXED, "a maxed research cannot start again")
	_free(center)


func _test_destroy_refunds_and_research_survives() -> void:
	var center := _center("DestroyCenter")
	var toughness := ResearchCatalog.get_def(ResearchCatalog.TOUGHNESS)
	var frost_level := GameManager.research_level(OWNER, ResearchCatalog.TOWER_FROST)
	var price := center.research_lab().cost_of_next(toughness.id)
	_construction._server_start_research(OWNER, center.name, toughness.id)
	var before := GameManager.crystals_for(OWNER)
	center.health.take_damage(center.max_health * 10.0, center.max_health)
	_near(GameManager.crystals_for(OWNER) - before, roundf(price * center.def.research_cancel_refund),
		"a destroyed center refunds half of the running research")
	_eq(GameManager.research_level(OWNER, ResearchCatalog.TOWER_FROST), frost_level,
		"finished research survives the center's destruction")
	_eq(GameManager.research_level(OWNER, toughness.id), 0, "the interrupted research adds no level")
	_free(center)


func _test_demolish_refunds() -> void:
	var center := _center("DemolishCenter")
	var price := center.research_lab().cost_of_next(ResearchCatalog.FIRST_AID)
	_construction._server_start_research(OWNER, center.name, ResearchCatalog.FIRST_AID)
	var before := GameManager.crystals_for(OWNER)
	center.server_demolish()
	_near(GameManager.crystals_for(OWNER) - before, roundf(price * center.def.research_cancel_refund),
		"demolishing the center mid-research refunds half")
	_free(center)


func _test_other_player_cannot_research() -> void:
	var center := _center("ForeignCenter")
	_check(not _construction._server_start_research(2, center.name, ResearchCatalog.TOWER_FROST),
		"another player cannot start research in my center")
	_check(center.research_id.is_empty(), "nothing started")
	_construction._server_start_research(OWNER, center.name, ResearchCatalog.TOWER_FROST)
	_near(_construction._server_cancel_research(2, center.name), 0.0, "another player cannot cancel it")
	_check(not center.research_id.is_empty(), "my research keeps running")
	_construction._server_cancel_research(OWNER, center.name)
	_free(center)


func _test_building_panel_research_button() -> void:
	var build_button := _panel.get_node("%ResearchCenterButton") as ActionButton
	_eq(build_button.caption(), "[R] Research", "the build button is [R] Research")
	var center := _center("PanelCenter")
	_select(center)
	var research_button := _panel.get_node("%ResearchButton") as ActionButton
	_check(research_button.visible, "the own center shows the Research button")
	_eq(research_button.caption(), "[E] Research", "Research is on E")
	_eq(_panel._upgrade_button.caption(), "[R] Upgrade", "the center upgrades with R")
	_unhandled_key(KEY_R)
	_check(center.state == Building.State.IDLE, "R does nothing while the required building is missing")
	var needed := _meet_requirements(center.def, 2)
	_refresh()
	_unhandled_key(KEY_R)
	_check(center.state == Building.State.UPGRADING, "R upgrades the Research Center")
	for building in needed:
		_free(building)
	center.state = Building.State.IDLE
	_unhandled_key(KEY_E)
	_check(_research_panel.is_open(), "E opens the research panel")
	_research_panel.close_panel()
	var tower := _owned(TOWER_SCENE, "NoResearchTower")
	_select(tower)
	_check(not research_button.visible, "a Tower has no Research button")
	_free(tower)
	_selection.clear_selection()
	_refresh()
	_free(center)


func _test_research_panel() -> void:
	var center := _center("ResearchPanelCenter")
	center.level = 1
	_research_panel.open_for(center)
	_check(_research_panel.is_open(), "the panel opens for the own center")
	_eq(_research_panel.current_tab(), ResearchDef.Tab.TOWER, "it starts on the Tower tab")
	_eq(_research_panel._cards.size(), 4, "four Tower research cards")
	var warden := _research_panel.card_for(ResearchCatalog.TOWER_WARDEN)
	_check(warden != null and warden.disabled, "a tier 2 card is dimmed at center Lv 1")
	_check(str(warden.get("_custom_tooltip")).contains("Needs Research Center Lv 2"),
		"the locked card says why (got '%s')" % warden.get("_custom_tooltip"))
	_research_panel.show_tab(ResearchDef.Tab.CHARACTER)
	_check(_research_panel.card_for(ResearchCatalog.DODGE_ROLL) != null, "the Character tab lists Dodge Roll")
	var toughness := _research_panel.card_for(ResearchCatalog.TOUGHNESS)
	_check(toughness != null and not toughness.disabled, "a tier 1 card can be clicked")
	toughness.pressed.emit()
	_eq(center.research_id, ResearchCatalog.TOUGHNESS, "clicking the card starts the research")
	center.server_tick(5.0)
	_research_panel._refresh(true)
	var running := _research_panel.card_for(ResearchCatalog.TOUGHNESS)
	var bar := running.get_node_or_null("ResearchProgress") as ProgressBar
	_check(bar != null and bar.value > 0.0, "the running card shows its progress")
	_check(running.disabled, "the running card cannot be started again")
	_check((_research_panel.get_node("%CancelButton") as Button).visible, "Cancel shows while research runs")
	(_research_panel.get_node("%CancelButton") as Button).pressed.emit()
	_check(center.research_id.is_empty(), "Cancel stops the research")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	_research_panel._unhandled_input(esc)
	_check(not _research_panel.is_open(), "Esc closes the panel")
	_research_panel.open_for(center)
	_free(center)
	_research_panel._refresh(true)
	_check(not _research_panel.is_open(), "the panel closes when the center is gone")
	_check(not ResearchPanel.effect_text(ResearchCatalog.get_def(ResearchCatalog.TOWER_FROST), 2).is_empty(),
		"every research has an effect line")


func _test_spec_buttons() -> void:
	for research_id in ResearchCatalog.SPEC_RESEARCH:
		GameManager.set_research_level(OWNER, research_id, 0)
	var tower := _owned(TOWER_SCENE, "SpecPanelTower")
	_select(tower)
	var section := _panel.get_node("%SpecSection") as Control
	_check(section.visible, "an own Tower shows the specialization section")
	for button_name in ["SpecFocusButton", "SpecFrostButton", "SpecWoundButton", "SpecWardenButton"]:
		_check((_panel.get_node("%" + button_name) as ActionButton).disabled,
			"%s is disabled without its research" % button_name)
	GameManager.set_research_level(OWNER, ResearchCatalog.TOWER_FROST, 1)
	_refresh()
	_check(not (_panel.get_node("%SpecFrostButton") as ActionButton).disabled, "Frost researched: [2] Frost is enabled")
	_check((_panel.get_node("%SpecWoundButton") as ActionButton).disabled, "Wound not researched: [3] Wound is disabled")
	_eq((_panel.get_node("%SpecFrostButton") as ActionButton).caption(), "[2] Frost", "spec buttons are [1]–[4]")
	_unhandled_key(KEY_3)
	_eq(tower.tower_spec, -1, "3 without the Wound research does nothing")
	_unhandled_key(KEY_2)
	_eq(tower.tower_spec, BuildingDef.TowerSpec.FROST, "2 specializes the Tower as Frost")
	_check(not (_panel.get_node("%SpecGrid") as Control).visible, "after the choice the buttons are gone")
	_check((_panel.get_node("%SpecLabel") as Label).text.contains("Frost"), "the panel names the chosen spec")
	_unhandled_key(KEY_1)
	_eq(tower.tower_spec, BuildingDef.TowerSpec.FROST, "a spec is never switched")
	_test_spec_stat_text(tower)
	_free(tower)


## The chosen spec shows as a stat with its researched value, and follows the research level.
func _test_spec_stat_text(tower: Building) -> void:
	var frost := ResearchCatalog.get_def(ResearchCatalog.TOWER_FROST)
	_eq(TowerSpecText.stat_line(tower), "Frost -20 % speed", "Frost Lv 1 shows its value")
	_check(TowerSpecText.tooltip(tower).contains("20 %") and TowerSpecText.tooltip(tower).contains(
		"%s s" % StatIcons.short_number(frost.duration)), "the tooltip names value and duration")
	_check(TowerSpecText.tooltip(tower).contains("Next research level: -30 % speed"), "the tooltip names the next level")
	GameManager.set_research_level(OWNER, ResearchCatalog.TOWER_FROST, 2)
	_refresh()
	_eq(TowerSpecText.stat_line(tower), "Frost -30 % speed", "a higher research level raises the shown value")
	_check((_panel.get_node("%SpecLabel") as Label).text.contains("-30 %"), "the building panel shows the value too")
	_eq(TowerSpecText.icon_stat(tower), frost.icon_stat, "the stat row uses the research's icon")
	var plain := _owned(TOWER_SCENE, "NoSpecTower")
	_eq(TowerSpecText.stat_line(plain), "No spec", "a Tower without a spec says so")
	_free(plain)


## Upgrades that need other buildings and Minerals (docs/construction.README.md §3.1).
func _test_upgrade_requirements() -> void:
	var def := ConstructionManager.def_for("wall")
	var level := 0
	for next in range(2, def.max_level + 1):
		if not def.requirements_for_level(next).is_empty() and def.minerals_for_level(next) > 0.0:
			level = next
			break
	_check(level > 0, "some Wall level needs a building and Minerals")
	var wall := _owned(WALL_SCENE, "RuleWall")
	wall.level = level - 1
	_check(not _construction.unmet_requirements(OWNER, def, level).is_empty(), "the Wall level lacks its buildings")
	GameManager.grant_minerals(OWNER, 1000.0)
	_construction._server_upgrade(OWNER, wall.name)
	_check(wall.state == Building.State.IDLE, "the host rejects the upgrade without the buildings")
	var needed := _meet_requirements(def, level)
	_check(_construction.unmet_requirements(OWNER, def, level).is_empty(), "with the buildings nothing is missing")
	_check(not _construction.unmet_requirements(2, def, level).is_empty(), "a team mate's buildings do not count")
	needed[0].state = Building.State.UNDER_CONSTRUCTION
	_check(not _construction.unmet_requirements(OWNER, def, level).is_empty(), "a building site does not count")
	needed[0].state = Building.State.IDLE
	GameManager.try_spend(OWNER, 0.0, GameManager.minerals_for(OWNER))
	var crystals := GameManager.crystals_for(OWNER)
	_construction._server_upgrade(OWNER, wall.name)
	_check(wall.state == Building.State.IDLE, "the host rejects the upgrade without Minerals")
	_near(GameManager.crystals_for(OWNER), crystals, "a rejected upgrade costs no Crystals")
	GameManager.grant_minerals(OWNER, def.minerals_for_level(level))
	_construction._server_upgrade(OWNER, wall.name)
	_check(wall.state == Building.State.UPGRADING, "with buildings, Crystals and Minerals the upgrade starts")
	_near(GameManager.minerals_for(OWNER), 0.0, "the upgrade takes its Minerals")
	_near(crystals - GameManager.crystals_for(OWNER), def.cost_for_level(level), "and its Crystals")
	for building in needed + [wall] as Array[Building]:
		_free(building)


func _test_mining_research_needs_loops() -> void:
	var center := _center("LoopCenter")
	var lab := center.research_lab()
	var def := ResearchCatalog.get_def(ResearchCatalog.MINERAL_MINING)
	center.level = def.tier
	_check(def.requires_total > 0, "Mineral Mining comes after other research")
	_eq(lab.start_status(def.id), ResearchCatalog.Status.NEEDS_TOTAL, "it is locked at first")
	GameManager.set_research_level(OWNER, ResearchCatalog.TOWER_FROST, def.requires_total)
	_eq(lab.start_status(def.id), ResearchCatalog.Status.OK, "enough finished levels unlock it")
	GameManager.set_research_level(OWNER, ResearchCatalog.TOWER_FROST, 0)
	_free(center)


## Places every building `def` needs for `level`, at the needed level, and grants the Minerals.
func _meet_requirements(def: BuildingDef, level: int) -> Array[Building]:
	var scenes := {
		BuildingDef.Kind.CRYSTAL_MINE: MINE_SCENE, BuildingDef.Kind.RESEARCH_CENTER: CENTER_SCENE,
		BuildingDef.Kind.TOWER: TOWER_SCENE, BuildingDef.Kind.WALL: WALL_SCENE,
	}
	var placed: Array[Building] = []
	for line in def.requirements_for_level(level):
		var building := _owned(scenes[line.needs], "Needed%d" % placed.size())
		building.level = line.needs_level
		placed.append(building)
	GameManager.grant_minerals(OWNER, def.minerals_for_level(level))
	return placed


func _center(node_name: String) -> Building:
	return _owned(CENTER_SCENE, node_name)


func _owned(scene: PackedScene, node_name: String) -> Building:
	var building := scene.instantiate() as Building
	building.name = node_name
	building.owner_peer_id = OWNER
	_construction.buildings_root.add_child(building)
	building.state = Building.State.IDLE
	building.progress_ratio = 0.0
	return building


func _select(building: Building) -> void:
	_selection.select_entity(building)
	_refresh()


func _refresh() -> void:
	_panel._process(BuildingPanel.REFRESH_SECONDS)


func _unhandled_key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	_panel._unhandled_input(event)
	_refresh()


func _free(building: Building) -> void:
	if _selection.selected_group.has(building):
		_selection.clear_selection()
	if is_instance_valid(building) and building.get_parent() != null:
		building.get_parent().remove_child(building)
		building.queue_free()
	_refresh()


func _set_crystals(amount: float) -> void:
	var entry: Dictionary = GameManager.players[OWNER]
	entry["crystals"] = amount
	GameManager.players[OWNER] = entry


func _eq(actual: Variant, expected: Variant, message: String) -> void:
	if actual != expected:
		_failures.append("%s (got %s, expected %s)" % [message, actual, expected])


func _near(actual: float, expected: float, message: String) -> void:
	if not is_equal_approx(actual, expected):
		_failures.append("%s (got %s, expected %s)" % [message, actual, expected])


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)

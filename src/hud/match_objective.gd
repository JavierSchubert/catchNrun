class_name MatchObjective
extends RefCounted
## What the player should do right now: a title (countdown or what is at stake), the next step and
## how to do it. Pure rules on a snapshot (`read` makes one from the running match), shown by
## ObjectivePanel.

## Mine level the first steps lead to, before the Research Center pays off.
const MINE_GOAL_LEVEL := 3
const RUNNER_STEPS := 5

## Snapshot of the local player's match. Counts are own structures.
class Situation:
	var role := RoleConfig.Role.RUNNER
	var preparing := false
	var seconds_left := 0
	var eliminated := false
	var catcher := false
	var returns_in := -1 ## Seconds until a fallen player is back, -1 = he stays out.
	var runners_alive := 0
	var runners_total := 0
	var mine_level := 0 ## 0 = none; a mine that is still being built counts as level 1.
	var walls := 0
	var towers := 0
	var has_research_center := false
	var skill_points := 0
	var can_buy_item := false
	var has_dealt_damage := false


class Objective:
	var title := ""
	var goal := ""
	var how := ""
	## 1-based first step, 0 once the player is past them.
	var step := 0
	## Building key (BuildingIcons) of what to build, "" = no picture.
	var building := ""
	var urgent := false


static func clock(seconds: int) -> String:
	@warning_ignore("integer_division")
	return "%d:%02d" % [seconds / 60, seconds % 60]


static func next(s: Situation) -> Objective:
	var result := Objective.new()
	if s.eliminated and s.returns_in >= 0:
		result.title = "Back in %s" % clock(s.returns_in)
		result.goal = "You get up again" if s.catcher else "You were caught — you come back as a Catcher"
		result.how = "You keep your level and your items." if s.catcher \
			else "You are on the Hunter's side then. Your base falls apart."
		return result
	if s.eliminated:
		result.title = "You are out"
		result.goal = "%s still alive" % _runners(s.runners_alive)
		result.how = "Move the mouse to the edge of the screen or click the minimap to look around."
		return result
	result.urgent = s.preparing and s.seconds_left <= 10
	if s.role == RoleConfig.Role.HUNTER:
		_hunter(s, result)
	else:
		_runner(s, result)
	return result


static func _runner(s: Situation, result: Objective) -> void:
	result.title = "The Hunter arrives in %s" % clock(s.seconds_left) if s.preparing \
		else "Survive the Hunter — %d of %d Runners left" % [s.runners_alive, s.runners_total]
	if s.mine_level <= 0:
		_step(result, 1, "crystal_mine", "Build a Crystal Mine",
			"Press C, then click a free spot on a plateau. It earns your Crystals.")
	elif s.walls <= 0:
		_step(result, 2, "wall", "Close the ramp with Walls",
			"Press W, then click the top of the ramp. The Hunter has to break through.")
	elif s.towers <= 0:
		_step(result, 3, "tower", "Build a Tower behind the Walls",
			"Press T, then click a spot near the ramp. It shoots the Hunter by itself.")
	elif s.mine_level < MINE_GOAL_LEVEL:
		_step(result, 4, "crystal_mine", "Upgrade your Mine to level %d" % MINE_GOAL_LEVEL,
			"Click the Mine, then press C. More income pays for everything else.")
	elif not s.has_research_center:
		_step(result, 5, "research_center", "Build a Research Center",
			"Press R. Its research gives your Towers and Walls new abilities.")
	else:
		result.goal = "Kill the Hunter with your Towers to win"
		result.how = "Upgrade Walls and Towers. Right-click a damaged one to repair it."


static func _step(result: Objective, step: int, building: String, goal: String, how: String) -> void:
	result.step = step
	result.building = building
	result.goal = goal
	result.how = how


static func _hunter(s: Situation, result: Objective) -> void:
	if s.preparing:
		result.title = "You enter in %s" % clock(s.seconds_left)
		result.goal = "Pick your skills"
		result.how = "The Runners are building their bases now. The picked set is good to start with."
		return
	result.title = "Hunt — %s left" % _runners(s.runners_alive)
	if s.catcher:
		result.title = "You are a Catcher — %s left" % _runners(s.runners_alive)
	if s.skill_points > 0:
		result.goal = "Spend your skill point"
		result.how = "Press 1 to 4 or click a card."
	elif s.can_buy_item:
		result.goal = "Buy an item"
		result.how = "Go to the Item Shop, the yellow spot on the minimap, and right-click it."
	elif not s.has_dealt_damage:
		result.goal = "Find a base"
		result.how = "The Runners live on the plateaus. Right-click a Wall to attack it."
	elif s.catcher:
		result.goal = "Help the Hunter to catch the last Runners"
		result.how = "If the Hunter falls, your side loses. Draw the Towers' fire away from him."
	else:
		result.goal = "Break the bases and catch the Runners"
		result.how = "Every hit earns Crystals. Walk away from Towers when your health is low."


static func _runners(count: int) -> String:
	return "%d Runner%s" % [count, "" if count == 1 else "s"]


## The local player's situation in the running match.
static func read(tree: SceneTree) -> Situation:
	var s := Situation.new()
	var peer_id := GameManager.local_peer_id()
	var entry: Dictionary = GameManager.players.get(peer_id, {})
	s.role = int(entry.get("role", RoleConfig.Role.RUNNER)) as RoleConfig.Role
	s.preparing = GameManager.phase == GameManager.Phase.RUNNER_PREPARATION
	s.seconds_left = ceili(GameManager.time_left)
	s.eliminated = GameManager.is_eliminated(peer_id)
	s.catcher = GameManager.is_catcher(peer_id)
	s.returns_in = ceili(GameManager.seconds_until_return(peer_id))
	s.runners_alive = GameManager.living_runner_ids().size()
	for other: Dictionary in GameManager.players.values():
		if GameManager.starting_role(other) == RoleConfig.Role.RUNNER:
			s.runners_total += 1
	var unit := SelectionQueries.unit_for_peer(tree, peer_id, false)
	if s.role == RoleConfig.Role.HUNTER:
		if unit != null:
			s.skill_points = unit.unspent_skill_points()
			s.has_dealt_damage = unit.xp > 0.0 or unit.level > 1
			s.can_buy_item = not HunterBotBrain.next_purchase(
				ShopCatalog.items_for_role(s.role), unit.shop_inventory, GameManager.crystals_for(peer_id)
			).is_empty()
		return s
	var counts := {}
	for node in tree.get_nodes_in_group("buildings"):
		var building := node as Building
		if building == null or building.def == null or building.owner_peer_id != peer_id \
				or building.is_queued_for_deletion():
			continue
		counts[building.def.kind] = int(counts.get(building.def.kind, 0)) + 1
		if building.def.kind == BuildingDef.Kind.CRYSTAL_MINE:
			s.mine_level = maxi(building.level, 1)
	s.walls = int(counts.get(BuildingDef.Kind.WALL, 0))
	s.towers = int(counts.get(BuildingDef.Kind.TOWER, 0))
	s.has_research_center = counts.has(BuildingDef.Kind.RESEARCH_CENTER)
	return s

class_name MineralMining
extends RefCounted
## Rules of digging for Minerals (docs/economy.README.md §2.3), shared by the click, the RPC, the
## host tick (Unit) and the tests. Same shape as RepairSkill.

## Gap (px) between the Runner's body and the outcrop at which it digs.
const REACH := 46.0


static func is_unlocked(peer_id: int) -> bool:
	return GameManager.research_level(peer_id, ResearchCatalog.MINERAL_MINING) > 0


## Host validation of an order. Vision is not asked: digging at a wrong memory just ends.
static func can_mine(caster: Unit, deposit: MineralDeposit) -> bool:
	return caster != null and is_instance_valid(caster) and caster.is_alive() \
		and caster.role() == RoleConfig.Role.RUNNER and is_unlocked(caster.peer_id) \
		and deposit != null and is_instance_valid(deposit) and deposit.remaining > 0.0


## Minerals one load brings at the player's research level.
static func load_size(peer_id: int) -> float:
	var def := ResearchCatalog.get_def(ResearchCatalog.MINERAL_MINING)
	return def.value(GameManager.research_level(peer_id, ResearchCatalog.MINERAL_MINING))


static func in_range(caster: Unit, deposit: MineralDeposit) -> bool:
	return caster.global_position.distance_to(deposit.global_position) \
		<= MineralDeposit.RADIUS + caster.config.body_radius + REACH


static func approach_point(caster: Unit, deposit: MineralDeposit) -> Vector2:
	var away := caster.global_position - deposit.global_position
	if away.is_zero_approx():
		away = Vector2.RIGHT
	return deposit.global_position + away.normalized() \
		* (MineralDeposit.RADIUS + caster.config.body_radius + REACH * 0.5)


## The deposit the local team knows of under the cursor, or null.
static func known_at(tree: SceneTree, world_pos: Vector2) -> MineralDeposit:
	for node in tree.get_nodes_in_group(MineralDeposit.GROUP):
		var deposit := node as MineralDeposit
		if deposit.is_known() and world_pos.distance_to(deposit.global_position) <= MineralDeposit.HIT_RADIUS:
			return deposit
	return null

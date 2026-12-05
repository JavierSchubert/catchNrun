class_name SandboxDummyField
extends RefCounted
## Places the training dummies of the "Hunter training ground" scenario (SandboxScenarios).
##
## Called once by the match scene while the sandbox builds up. The dummies go on the build grid
## in a ring around the Hunter's spawn and pass the same PlacementValidator check as a Runner
## structure, so none of them lands in lava, on a cliff or inside the shop sanctuary. A spot
## that fails simply yields fewer dummies — never a dummy inside terrain.
##
## Sandbox only (GameManager.sandbox_mode) and therefore always offline, which is why the nodes
## are added to BuildingsRoot directly instead of going through the BuildingSpawner.

const SCENE := preload("res://src/sandbox/training_dummy.tscn")

## Distance from the Hunter spawn to the ring of dummies. Far enough that the Hunter has to
## walk (so a charge / dash shows up), close enough to be on the same plateau level.
const RING_RADIUS := 360.0
## Candidate directions tried per dummy before giving up on that slot.
const RETRIES_PER_SLOT := 6


## Adds up to `count` dummies around `centre`. Returns the positions actually used.
## `construction` supplies the grid and the placement rules; without it nothing is placed,
## because then nothing can tell terrain from open ground.
static func populate(
	buildings_root: Node2D, construction: ConstructionManager, centre: Vector2, count: int
) -> Array[Vector2]:
	var placed: Array[Vector2] = []
	if buildings_root == null or construction == null or count <= 0:
		return placed
	var space := _space_state(buildings_root)
	for slot in count:
		var spot := _free_cell(construction, space, centre, slot, count)
		if not bool(spot["ok"]):
			continue
		var cell: Vector2i = spot["cell"]
		var dummy := SCENE.instantiate() as TrainingDummy
		## training_dummy.tscn inherits building.tscn and replaces the root's script — the only
		## place in this project that does so (wall / tower / mine only override `def`). If that
		## override were ever lost, the cast returns null and the scenario would otherwise place
		## silent, ordinary Walls. Say so instead.
		if dummy == null:
			push_error(
				"Sandbox: %s did not instantiate as a TrainingDummy — has the root's script "
				% SCENE.resource_path
				+ "override been lost? No training dummies were placed."
			)
			return placed
		dummy.name = "TrainingDummy%d" % (placed.size() + 1)
		dummy.grid = construction.grid
		dummy.anchor_cell = cell
		## Owned by the sandbox Hunter, so the dummy is inside his team's vision and can be
		## right-clicked without fog getting in the way. A Hunter may attack any structure
		## (Unit._enemy_candidates), his own included, so ownership costs nothing here.
		dummy.owner_peer_id = GameManager.SANDBOX_HUNTER_ID
		buildings_root.add_child(dummy)
		placed.append(construction.grid.footprint_center(cell, TrainingDummy.FOOTPRINT))
	GameLog.info("SANDBOX", "training ground: %d/%d dummies placed" % [placed.size(), count])
	return placed


## First buildable anchor cell for dummy `slot` of `total`, searched outwards from the ring
## position. Returns {"ok": bool, "cell": Vector2i}; ok is false when every candidate of this
## slot is blocked by terrain, a structure or the shop sanctuary.
static func _free_cell(
	construction: ConstructionManager,
	space: PhysicsDirectSpaceState2D,
	centre: Vector2,
	slot: int,
	total: int
) -> Dictionary:
	var grid := construction.grid
	for attempt in RETRIES_PER_SLOT:
		var angle := TAU * float(slot) / float(maxi(total, 1)) + TAU * 0.02 * float(attempt)
		var radius := RING_RADIUS + 96.0 * float(attempt)
		var spot := centre + Vector2.from_angle(angle) * radius
		var cell := grid.snap_anchor_cell(spot, TrainingDummy.FOOTPRINT)
		if construction.validator.can_place(cell, TrainingDummy.FOOTPRINT, space):
			return {"ok": true, "cell": cell}
	return {"ok": false, "cell": Vector2i.ZERO}


static func _space_state(node: Node2D) -> PhysicsDirectSpaceState2D:
	var world := node.get_world_2d()
	return world.direct_space_state if world != null else null


## Every dummy currently in the scene.
static func all(tree: SceneTree) -> Array[TrainingDummy]:
	var result: Array[TrainingDummy] = []
	if tree == null:
		return result
	for node in tree.get_nodes_in_group(TrainingDummy.GROUP):
		if node is TrainingDummy:
			result.append(node as TrainingDummy)
	return result


## Summed total damage and the summed rolling DPS of every dummy, as
## {"total": float, "dps": float, "count": int}. The sandbox readout shows this.
static func readout(tree: SceneTree) -> Dictionary:
	var total := 0.0
	var dps := 0.0
	var dummies := all(tree)
	for dummy in dummies:
		total += dummy.total_damage
		dps += dummy.dps()
	return {"total": total, "dps": dps, "count": dummies.size()}

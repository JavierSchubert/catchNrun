class_name DroneFactory
extends Node
## The part of a Collector Hub that builds drones (docs/economy.README.md §2.4). The owner pays when
## he orders one (ConstructionManager.request_drone); they are finished one after the other and fly to
## the nearest deposit on their own. Host-authoritative, ticked by the Hub; the counts are replicated.

## Drones paid for and not finished yet.
var queued := 0
## How far the current one is, 0..1.
var progress := 0.0
## Loads brought home, so that every peer can show it.
var deliveries := 0


func hub() -> Building:
	return get_parent() as Building


## Drones of the player, finished or ordered.
static func count_for(tree: SceneTree, peer_id: int) -> int:
	var count := 0
	for drone: CollectorDrone in tree.get_nodes_in_group(CollectorDrone.GROUP):
		if drone.owner_peer_id == peer_id and drone.is_alive():
			count += 1
	for building in hubs_of(tree, peer_id):
		count += building.drone_factory().queued
	return count


## Every finished Hub adds room for collector_drone_limit drones.
static func limit_for(tree: SceneTree, peer_id: int) -> int:
	var limit := 0
	for building in hubs_of(tree, peer_id):
		limit += building.def.collector_drone_limit
	return limit


static func hubs_of(tree: SceneTree, peer_id: int) -> Array[Building]:
	var result: Array[Building] = []
	for node in tree.get_nodes_in_group(&"buildings"):
		var building := node as Building
		if building != null and building.is_collector_hub() and building.owner_peer_id == peer_id \
				and building.is_alive() and not building.is_queued_for_deletion() \
				and building.state != Building.State.UNDER_CONSTRUCTION:
			result.append(building)
	return result


## Whether another drone may be ordered here, price aside.
func has_room() -> bool:
	var building := hub()
	return building.is_alive() and building.state != Building.State.UNDER_CONSTRUCTION \
		and count_for(get_tree(), building.owner_peer_id) < limit_for(get_tree(), building.owner_peer_id)


## Host. Takes the price and puts one drone in the queue.
func server_order() -> bool:
	if not has_room() or not GameManager.try_spend_crystals(hub().owner_peer_id, hub().def.collector_drone_cost):
		return false
	queued += 1
	return true


## Host, from Building.server_tick once the Hub stands.
func server_tick(delta: float) -> void:
	if queued <= 0:
		progress = 0.0
		return
	var seconds := 0.0 if GameManager.debug_instant_build else hub().def.collector_drone_seconds
	progress = minf(progress + delta / maxf(seconds, 0.001), 1.0)
	if progress < 1.0:
		return
	var manager := get_tree().get_first_node_in_group("construction_manager") as ConstructionManager
	if manager == null:
		return
	progress = 0.0
	queued -= 1
	manager.spawn_drone(hub())

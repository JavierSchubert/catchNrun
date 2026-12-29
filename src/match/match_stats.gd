class_name MatchStats
extends RefCounted
## What everybody did in the match, for the result screen (docs/ui_audio.README.md). The host
## counts; GameManager sends the numbers along with the result.

enum Stat { EARNED, BUILT, REPAIRED, TOWER_DAMAGE, DAMAGE, DESTROYED, CAUGHT, SURVIVED }

## Title -> {stat, role}: the player of that role with the highest value gets it. One title per
## player, the first in the list first.
const TITLES: Array[Dictionary] = [
	{"title": "Merciless", "stat": Stat.CAUGHT, "role": RoleConfig.Role.HUNTER},
	{"title": "Wrecking ball", "stat": Stat.DESTROYED, "role": RoleConfig.Role.HUNTER},
	{"title": "Persistent", "stat": Stat.DAMAGE, "role": RoleConfig.Role.HUNTER},
	{"title": "Sharpshooter", "stat": Stat.TOWER_DAMAGE, "role": RoleConfig.Role.RUNNER},
	{"title": "Master builder", "stat": Stat.BUILT, "role": RoleConfig.Role.RUNNER},
	{"title": "Caretaker", "stat": Stat.REPAIRED, "role": RoleConfig.Role.RUNNER},
	{"title": "Crystal baron", "stat": Stat.EARNED, "role": RoleConfig.Role.RUNNER},
	{"title": "Escape artist", "stat": Stat.SURVIVED, "role": RoleConfig.Role.RUNNER},
]
## Columns of the result table per role.
const RUNNER_COLUMNS := {
	"Survived": Stat.SURVIVED, "Built": Stat.BUILT, "Tower damage": Stat.TOWER_DAMAGE,
	"Repaired": Stat.REPAIRED, "Crystals": Stat.EARNED,
}
const HUNTER_COLUMNS := {
	"Caught": Stat.CAUGHT, "Destroyed": Stat.DESTROYED, "Damage": Stat.DAMAGE, "Crystals": Stat.EARNED,
}

## peer id -> PackedFloat64Array, one value per Stat. Plain data: sent over the network.
var values := {}


func clear() -> void:
	values.clear()


func add(peer_id: int, stat: Stat, amount := 1.0) -> void:
	if amount <= 0.0:
		return
	if not values.has(peer_id):
		var row := PackedFloat64Array()
		row.resize(Stat.size())
		values[peer_id] = row
	values[peer_id][stat] += amount


static func value(all: Dictionary, peer_id: int, stat: Stat) -> float:
	var row: Variant = all.get(peer_id)
	return float(row[stat]) if row is PackedFloat64Array and row.size() > stat else 0.0


## Whether a player spent time on that side: a Catcher on both.
static func played(entry: Dictionary, role: int) -> bool:
	return bool(entry.get("catcher", false)) or int(entry.get("role", RoleConfig.Role.RUNNER)) == role


## peer id -> title, for everybody who earned one.
static func titles(all: Dictionary, roster: Dictionary) -> Dictionary:
	var given := {}
	for title in TITLES:
		var best := -1
		var best_value := 0.0
		for id: int in roster:
			if not played(roster[id], title.role):
				continue
			var amount := value(all, id, title.stat)
			if amount > best_value:
				best = id
				best_value = amount
		if best >= 0 and not given.has(best):
			given[best] = title.title
	return given


## The side a title is given for: a Catcher shows it in that table only.
static func title_role(title: String) -> int:
	for entry in TITLES:
		if entry.title == title:
			return entry.role
	return -1


static func text(all: Dictionary, peer_id: int, stat: Stat) -> String:
	var amount := value(all, peer_id, stat)
	if stat == Stat.SURVIVED:
		return "%d:%02d" % [int(amount) / 60, int(amount) % 60]
	return "%.1fk" % (amount / 1000.0) if amount >= 10000.0 else str(roundi(amount))

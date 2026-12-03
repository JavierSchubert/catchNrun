extends Node
## WP-27 U-5: Tower specialization rules (Building.can_specialize) — own finished Tower without
## a spec, the matching research at level 1+; once set it never changes.
##   godot --headless --path . res://tests/construction/tower_spec_test.tscn

const TOWER_SCENE := preload("res://src/buildings/tower.tscn")
const WALL_SCENE := preload("res://src/buildings/wall.tscn")

var _failures: PackedStringArray = PackedStringArray()


func _ready() -> void:
	GameManager.prepare_game_test()
	var tower := TOWER_SCENE.instantiate() as Building
	tower.name = "SpecTower"
	tower.owner_peer_id = 1
	add_child(tower)
	tower.state = Building.State.IDLE
	var frost := BuildingDef.TowerSpec.FROST
	_check(tower.tower_spec == -1, "a new Tower has no specialization")
	_check(not Building.can_specialize(tower, frost, {}), "no spec without the research")
	_check(Building.can_specialize(tower, frost, {"tower_frost": 1}), "Frost researched: Frost is available")
	_check(not Building.can_specialize(tower, BuildingDef.TowerSpec.FOCUS, {"tower_frost": 1}),
		"another spec still needs its own research")
	_check(not Building.can_specialize(tower, 99, {"tower_frost": 1}), "an invalid spec is rejected")
	tower.state = Building.State.UNDER_CONSTRUCTION
	_check(not Building.can_specialize(tower, frost, {"tower_frost": 1}), "not while the Tower is being built")
	tower.state = Building.State.IDLE
	tower.tower_spec = frost
	_check(not Building.can_specialize(tower, BuildingDef.TowerSpec.FOCUS, {"tower_focus": 3}),
		"a chosen spec is never switched")
	var wall := WALL_SCENE.instantiate() as Building
	wall.name = "SpecWall"
	add_child(wall)
	_check(not Building.can_specialize(wall, frost, {"tower_frost": 1}), "only Towers specialize")
	tower.free()
	wall.free()
	if _failures.is_empty():
		print("PASS: tower spec")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)

extends Node2D
## Interactive Runner-repair sandbox: a level 1 Wall, a level 15 Wall and your Runner, so
## repair can be watched directly. Since WP-33 a wall gets a shield only from the
## "wall_shield" research (WP-27, not wired yet): neither wall shows one here for now.
##   godot --path . res://tests/construction/wall_repair_playground.tscn
##
## Nothing here depends on the lobby -> role selection -> match flow: the harness puts
## peer 1 in the roster as a Runner and places both walls (already finished) for you.
##
## Controls:
##   RMB on a damaged wall — the Runner walks over and repairs it (green ring on the wall).
##   RMB on the ground — walks there and cancels any repair.
##   "Damage walls" — hits both walls through Building.apply_damage(), the same entry
##   point the Hunter's melee uses.
##
## What to look for (numbers come from balance/buildings/wall.tres and balance/skills/repair.tres):
##   - Neither wall has a shield bar; every hit goes straight to HP (shields: WP-27 research).
##   - Repair restores HP at value_per_second and never touches a shield. It stops by
##     itself at full HP; RMB on a full-HP wall is a plain move.

const WALL_SCENE := preload("res://src/buildings/wall.tscn")
const RUNNER_SCENE := preload("res://src/units/runner/runner.tscn")

const LOCAL_PEER_ID := 1
## Share of a wall's total pool (HP + shield) one press removes: never kills a full wall.
const DAMAGE_SHARE_PER_PRESS := 0.2
const WALL_HALF_GAP_CELLS := 4
const HIGH_WALL_LEVEL := 15

@onready var camera: Camera2D = %Camera2D
@onready var stats_label: Label = %StatsLabel
@onready var damage_button: Button = %DamageButton

var _walls: Array[Building] = []
var _runner: Unit
var _center := Vector2.ZERO


func _ready() -> void:
	GameManager.prepare_game_test()
	## prepare_game_test() picks the role from LaunchOptions; this harness needs a Runner.
	var entry: Dictionary = GameManager.players[LOCAL_PEER_ID]
	entry["role"] = RoleConfig.Role.RUNNER
	GameManager.players[LOCAL_PEER_ID] = entry
	_center = PlateauMap.world_bounds().get_center()
	camera.position = _center
	camera.enabled = DisplayServer.get_name() != "headless"
	if camera.enabled:
		camera.make_current()
	damage_button.pressed.connect(_on_damage_pressed)
	_spawn_wall("WallLv1", Vector2i(-WALL_HALF_GAP_CELLS, 0), 1)
	## A high-level wall next to a fresh one. Since WP-33 a wall gets its shield only from the
	## "wall_shield" research (WP-27), so neither has one here.
	_spawn_wall("WallLv%d" % HIGH_WALL_LEVEL, Vector2i(WALL_HALF_GAP_CELLS, 0), HIGH_WALL_LEVEL)
	_spawn_runner()


func _process(_delta: float) -> void:
	_refresh_readout()


func _spawn_wall(node_name: String, cell_offset: Vector2i, target_level: int) -> void:
	var manager := _construction_manager()
	if manager == null:
		return
	var def := ConstructionManager.WALL_DEF
	var wall := WALL_SCENE.instantiate() as Building
	wall.name = node_name
	wall.owner_peer_id = LOCAL_PEER_ID
	wall.grid = manager.grid
	wall.anchor_cell = manager.grid.snap_anchor_cell(_center, def.footprint) + cell_offset
	manager.buildings_root.add_child(wall)
	## Skip the build timers: run the real upgrade path straight to the wanted level.
	wall.state = Building.State.IDLE
	while wall.level < target_level:
		wall.begin_upgrade()
		wall._complete_construction()
	_walls.append(wall)


func _spawn_runner() -> void:
	_runner = RUNNER_SCENE.instantiate() as Unit
	## Unit reads its peer id from the node name; peer 1 is the local, controllable player.
	_runner.name = str(LOCAL_PEER_ID)
	add_child(_runner)
	_runner.global_position = _center + Vector2(0.0, 160.0)


func _on_damage_pressed() -> void:
	_prune_destroyed_walls()
	for wall in _walls:
		wall.apply_damage(DAMAGE_SHARE_PER_PRESS * (wall.max_health + wall.max_shield))


## A typed-array loop over a freed Building would error, so drop destroyed walls first.
## By index: never hand a freed instance to a typed variable.
func _prune_destroyed_walls() -> void:
	for i in range(_walls.size() - 1, -1, -1):
		if not is_instance_valid(_walls[i]):
			_walls.remove_at(i)


func _refresh_readout() -> void:
	_prune_destroyed_walls()
	var lines: PackedStringArray = PackedStringArray()
	for wall in _walls:
		lines.append("%s  Lv %d" % [wall.name, wall.level])
		lines.append("  HP      %.0f / %.0f" % [wall.health.current, wall.max_health])
		if wall.max_shield > 0.0:
			lines.append("  Shield  %.0f / %.0f" % [wall.shield.current, wall.max_shield])
		else:
			lines.append("  Shield  none (Wall Shield research)")
	lines.append("")
	var repairing := _runner != null and is_instance_valid(_runner) and _runner.is_repairing()
	lines.append("Runner  %s" % ("repairing" if repairing else "idle"))
	lines.append("Repair  %.0f HP/s" % RepairSkill.DEF.value_per_second)
	stats_label.text = "\n".join(lines)


func _construction_manager() -> ConstructionManager:
	return get_tree().get_first_node_in_group("construction_manager") as ConstructionManager

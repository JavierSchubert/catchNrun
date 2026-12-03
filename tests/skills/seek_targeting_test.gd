extends Node
## WP-43: aiming Hunter Seek. Q arms it; LMB on the minimap (real input through
## Viewport.push_input) or on the world (SelectionManager) casts at that spot; RMB / Esc cancel
## without casting.
##   godot --headless --path . res://tests/skills/seek_targeting_test.tscn
##
## SelectionManager ignores input under the headless display server, so the world cases call
## its handlers directly; the minimap case goes through the real GUI input path.

const HUNTER_SCENE := preload("res://src/units/hunter/hunter.tscn")
const MINIMAP_SCENE := preload("res://ui/hud/minimap/minimap.tscn")
const SELECTION_SCRIPT := preload("res://src/selection/selection_manager.gd")
const LOCAL_PEER := 1

var _failures: PackedStringArray = PackedStringArray()
var _world: Node2D
var _selection: SelectionManager
var _minimap: MatchMinimap
var _hunter: Unit
var _seek := -1


func _ready() -> void:
	GameManager.prepare_game_test()
	var entry: Dictionary = GameManager.players[LOCAL_PEER]
	entry["role"] = RoleConfig.Role.HUNTER
	GameManager.players[LOCAL_PEER] = entry
	GameManager._set_phase(GameManager.Phase.HUNTER_ACTIVE)
	SeekPresentation.reset()
	await _build_scene()

	await _test_minimap_click_casts()
	_test_world_click_casts()
	_test_rmb_and_escape_cancel()

	SeekPresentation.reset()
	if _failures.is_empty():
		print("PASS: seek targeting")
		get_tree().quit(0)
	else:
		print("FAIL: %d check(s)" % _failures.size())
		for failure in _failures:
			print(" - %s" % failure)
		get_tree().quit(1)


func _build_scene() -> void:
	_world = Node2D.new()
	add_child(_world)
	_selection = SELECTION_SCRIPT.new() as SelectionManager
	_selection.name = "SelectionManager"
	_world.add_child(_selection)
	_hunter = HUNTER_SCENE.instantiate() as Unit
	_hunter.name = str(LOCAL_PEER) ## Unit reads its peer id from the node name.
	_world.add_child(_hunter)
	_hunter.set_physics_process(false)
	var ui := CanvasLayer.new()
	add_child(ui)
	_minimap = MINIMAP_SCENE.instantiate() as MatchMinimap
	ui.add_child(_minimap)
	_minimap.position = Vector2(100.0, 600.0)
	_minimap.size = Vector2(220.0, 146.0)
	await get_tree().physics_frame
	await get_tree().process_frame
	_seek = _hunter.slot_of(HunterSkills.Index.SEEK)
	_hunter._server_rank_up_skill(HunterSkills.Index.SEEK)


func _ready_to_cast() -> void:
	SeekPresentation.reset()
	_hunter.skill_cooldowns[_seek] = 0.0
	_hunter._seek_active_left = 0.0


func _test_minimap_click_casts() -> void:
	_ready_to_cast()
	_hunter.request_skill(_seek)
	_check(SeekPresentation.aiming, "Q arms Seek")
	var local := Vector2(_minimap.size.x * 0.75, _minimap.size.y * 0.25)
	_click(MOUSE_BUTTON_LEFT, _minimap.global_position + local)
	await get_tree().process_frame
	_check(not SeekPresentation.aiming, "the minimap click ends the aim")
	_check(SeekPresentation.reveal_visible_for_local_peer(), "the minimap click casts Seek")
	var expected := _minimap.minimap_to_world(local)
	_check(SeekPresentation.reveal_center.distance_to(expected) < 40.0,
		"the reveal is at the clicked minimap spot (got %s, expected %s)" % [SeekPresentation.reveal_center, expected])


func _test_world_click_casts() -> void:
	_ready_to_cast()
	_hunter.request_skill(_seek)
	_selection._handle_mouse_button(_button(MOUSE_BUTTON_LEFT))
	_check(not SeekPresentation.aiming, "a world LMB ends the aim")
	_check(SeekPresentation.reveal_visible_for_local_peer(), "a world LMB casts Seek")
	_check(_hunter.skill_cooldowns[_seek] > 0.0, "the host started the cooldown")


func _test_rmb_and_escape_cancel() -> void:
	_ready_to_cast()
	_hunter.request_skill(_seek)
	_selection._handle_mouse_button(_button(MOUSE_BUTTON_RIGHT))
	_check(not SeekPresentation.aiming, "RMB cancels the aim")
	_check(not SeekPresentation.reveal_visible_for_local_peer(), "RMB casts nothing")
	_near(_hunter.skill_cooldowns[_seek], 0.0, "a cancelled aim costs no cooldown")

	_hunter.request_skill(_seek)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	_selection._handle_attack_move_key(esc)
	_check(not SeekPresentation.aiming, "Esc cancels the aim")
	_check(not SeekPresentation.reveal_visible_for_local_peer(), "Esc casts nothing")


func _button(button: MouseButton) -> InputEventMouseButton:
	var press := InputEventMouseButton.new()
	press.button_index = button
	press.pressed = true
	return press


## `logical` is in HUD coordinates (1920×1080, canvas_items stretch); push_input expects window
## coordinates, so apply the stretch transform first.
func _click(button: MouseButton, logical: Vector2) -> void:
	var at := get_viewport().get_final_transform() * logical
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	get_viewport().push_input(motion)
	var press := InputEventMouseButton.new()
	press.button_index = button
	press.pressed = true
	press.position = at
	press.global_position = at
	get_viewport().push_input(press)
	var release := press.duplicate() as InputEventMouseButton
	release.pressed = false
	get_viewport().push_input(release)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _near(actual: float, expected: float, message: String) -> void:
	if absf(actual - expected) > 0.01:
		_failures.append("%s (got %s, expected %s)" % [message, actual, expected])

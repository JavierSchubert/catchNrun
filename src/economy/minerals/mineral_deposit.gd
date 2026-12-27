class_name MineralDeposit
extends StaticBody2D
## One mineral outcrop in the lowland (docs/economy.README.md §2.3). A Runner digs here
## (MineralMining, Unit); MineralField decides which places hold Minerals and replicates it.
## An empty place is invisible and does not block anyone.

const GROUP := &"mineral_deposits"
const RADIUS := 34.0
## Clicks this close to the middle mean the deposit.
const HIT_RADIUS := 62.0
const COLOR := Color(0.72, 0.42, 1.0)

## Seconds between two refreshes of what the player sees here.
const LOOK_SECONDS := 0.05

var _wait := 0.0
## Minerals left here (host truth, replicated by MineralField).
var remaining := 0.0:
	set(value):
		remaining = maxf(value, 0.0)
		if _shape != null:
			_shape.set_deferred("disabled", remaining <= 0.0)

## Role -> whether that team believes there are Minerals here: what it saw last. Kept per team
## because the sandbox switches sides.
var _known := {}
var _shape: CollisionShape2D
var _label: Label
var _progress: ProgressBar


func _init() -> void:
	collision_layer = PhysicsLayers.OBSTACLE
	collision_mask = 0
	add_to_group(GROUP)
	_shape = CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = RADIUS
	_shape.shape = circle
	_shape.disabled = true
	add_child(_shape)
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 15)
	_label.add_theme_color_override("font_color", COLOR.lightened(0.45))
	_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_label.add_theme_constant_override("outline_size", 5)
	_label.size = Vector2(260.0, 44.0)
	_label.position = Vector2(-130.0, -92.0)
	_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	add_child(_label)
	_progress = ProgressBar.new()
	_progress.show_percentage = false
	_progress.max_value = 1.0
	_progress.step = 0.0
	_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	## The build bar of the structures, in violet.
	var fill := preload("res://ui/styles/build_progress_fill.tres").duplicate() as StyleBoxFlat
	fill.bg_color = COLOR
	fill.border_color = COLOR.lightened(0.4)
	_progress.add_theme_stylebox_override("background", preload("res://ui/styles/build_progress_background.tres"))
	_progress.add_theme_stylebox_override("fill", fill)
	_progress.size = Vector2(84.0, 12.0)
	_progress.position = Vector2(-42.0, -44.0)
	add_child(_progress)
	visible = false


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = LOOK_SECONDS
	var vision := VisionSystem.find_in(get_tree())
	var role := vision.viewer_role() if vision != null else RoleConfig.Role.RUNNER
	if vision == null or vision.terrain_state(global_position) == VisionKnowledge.State.VISIBLE:
		_known[role] = remaining > 0.0
	visible = is_known()
	if not visible:
		return
	var digger := _digger()
	_progress.visible = digger != null
	_progress.value = digger.mining_progress if digger != null else 0.0
	_label.text = _label_text() if WorldView.mouse(self).distance_to(global_position) <= HIT_RADIUS else ""


## Whether the local team knows of Minerals here.
func is_known() -> bool:
	var vision := VisionSystem.find_in(get_tree()) if is_inside_tree() else null
	return bool(_known.get(vision.viewer_role() if vision != null else RoleConfig.Role.RUNNER, false))


## Host-only. Takes up to `amount` out; returns what was there.
func take(amount: float) -> float:
	var taken := minf(maxf(amount, 0.0), remaining)
	remaining -= taken
	return taken


## For MoveClickMarker: the ring runs around the outcrop.
func selection_hit_radius() -> float:
	return RADIUS


func _digger() -> Unit:
	for node in get_tree().get_nodes_in_group("units"):
		var unit := node as Unit
		if unit != null and unit.mining_progress > 0.0 and unit.visible and MineralMining.in_range(unit, self):
			return unit
	return null


func _label_text() -> String:
	var gifts: bool = MapCatalog.entry().gifts
	var amount := ("Presents: %d Minerals left" if gifts else "Minerals: %d left") % ceili(remaining)
	var peer_id := GameManager.local_peer_id()
	if not GameManager.players.has(peer_id) \
			or int(GameManager.players[peer_id].get("role", RoleConfig.Role.RUNNER)) != RoleConfig.Role.RUNNER:
		return amount
	return amount + "\n" + (("Right-click to unwrap" if gifts else "Right-click to dig") if MineralMining.is_unlocked(peer_id) \
		else "Needs research: Mineral Mining")

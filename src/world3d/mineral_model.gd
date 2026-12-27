class_name MineralModel
extends EntityModel
## A mineral deposit in 3D: a cluster of violet crystals growing out of dark rock, built here from
## a few faceted shapes; on maps with "gifts" (MapCatalog) a pile of presents. It shrinks while it
## is dug out.

const SHADER := preload("res://src/world3d/mineral.gdshader")
const VARIANTS := 4
const SIZE := 1.15
const EMPTY_SIZE := 0.55
const ROCK := Color(0.13, 0.115, 0.14, 0.0)
const DEEP := Color(0.36, 0.1, 0.78, 0.8)
const BRIGHT := Color(0.86, 0.6, 1.0, 1.0)
## Presents: [paper, ribbon]. A little self-lit, so they stand out in the snow.
const GIFT_LIT := 0.45
const GIFT_COLORS := [
	[Color(0.86, 0.06, 0.12), Color(1.0, 0.76, 0.2)],
	[Color(0.45, 0.16, 0.85), Color(1.0, 0.95, 0.9)],
	[Color(0.05, 0.6, 0.26), Color(0.95, 0.12, 0.16)],
	[Color(0.1, 0.36, 0.9), Color(1.0, 0.8, 0.25)],
]

static var _meshes := {}
static var _material: ShaderMaterial

var deposit: MineralDeposit
var _shown := 1.0


static func create(p_deposit: MineralDeposit) -> MineralModel:
	var model := MineralModel.new()
	model.deposit = p_deposit
	model.adopt(p_deposit, cluster(p_deposit.get_index() % VARIANTS, MapCatalog.entry().gifts), SIZE)
	model.place_at(p_deposit.global_position)
	model.view.rotation.y = float(p_deposit.get_index()) * 1.7
	return model


## The bare shape, also used for the HUD picture.
static func cluster(variant: int, gifts := false) -> ModelView:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
	var key := variant + (VARIANTS if gifts else 0)
	if not _meshes.has(key):
		_meshes[key] = _build_gifts(variant) if gifts else _build(variant)
	return ModelView.from_mesh(_meshes[key], _material)


func is_calm() -> bool:
	return true


func follow(delta: float, on_screen: bool) -> void:
	super(delta, on_screen)
	visible = deposit.visible
	var full := maxf(GameManager.economy_config.mineral_deposit_size, 1.0)
	var wanted := lerpf(EMPTY_SIZE, 1.0, clampf(deposit.remaining / full, 0.0, 1.0))
	_shown = move_toward(_shown, wanted, delta)
	view.scale = Vector3.ONE * SIZE * _shown


static func _build(variant: int) -> ArrayMesh:
	var random := RandomNumberGenerator.new()
	random.seed = 40 + variant
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	for i in 7:
		var turn := TAU * (float(i) + random.randf_range(-0.3, 0.3)) / 7.0
		_rock(tool, random, Vector3(cos(turn), 0.0, sin(turn)) * random.randf_range(0.22, 0.4), random.randf_range(0.14, 0.22))
	_rock(tool, random, Vector3.ZERO, 0.32)
	_crystal(tool, Vector3(0.0, 0.05, 0.0), Vector3(0.06, 1.0, 0.04), 1.0, 0.155)
	for i in 6:
		var turn := TAU * (float(i) + random.randf_range(-0.25, 0.25)) / 6.0
		var out := Vector3(cos(turn), 0.0, sin(turn))
		_crystal(tool, out * random.randf_range(0.12, 0.24), (out * random.randf_range(0.35, 0.8) + Vector3.UP).normalized(),
			random.randf_range(0.4, 0.74), random.randf_range(0.07, 0.115))
	tool.generate_normals()
	return tool.commit()


## Four presents around a fifth on top.
static func _build_gifts(variant: int) -> ArrayMesh:
	var random := RandomNumberGenerator.new()
	random.seed = 90 + variant
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	for i in 5:
		var on_top := i == 4
		var turn := TAU * (float(i) + random.randf_range(-0.15, 0.15)) / 4.0
		var at := Vector3(0.0, 0.4, 0.0) if on_top else Vector3(cos(turn), 0.0, sin(turn)) * 0.33
		var size := Vector3(random.randf_range(0.36, 0.48), random.randf_range(0.34, 0.42), random.randf_range(0.36, 0.48))
		_gift(tool, Transform3D(Basis(Vector3.UP, random.randf_range(-0.5, 0.5)), at), size, GIFT_COLORS[(i + variant) % GIFT_COLORS.size()])
	tool.generate_normals()
	return tool.commit()


static func _gift(tool: SurfaceTool, place: Transform3D, size: Vector3, colors: Array) -> void:
	_box(tool, place, size, colors[0])
	_box(tool, place, size * Vector3(0.2, 1.02, 1.03), colors[1])
	_box(tool, place, size * Vector3(1.03, 1.02, 0.2), colors[1])
	for side in [-1.0, 1.0]:
		var bow := place * Transform3D(Basis(Vector3.BACK, side * 0.45), Vector3(side * size.x * 0.17, size.y * 0.98, 0.0))
		_box(tool, bow, Vector3(size.x * 0.36, 0.07, 0.13), colors[1])


## A box standing on its place; its sides are darker than its lid.
static func _box(tool: SurfaceTool, place: Transform3D, size: Vector3, color: Color) -> void:
	var lid := Color(color, GIFT_LIT)
	var side := Color(color.darkened(0.25), GIFT_LIT)
	var ring: Array[Vector3] = []
	for y in [0.0, size.y]:
		for corner in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
			ring.append(place * Vector3(corner.x * size.x, y, corner.y * size.z))
	for i in 4:
		var j := (i + 1) % 4
		_triangle(tool, [ring[i], ring[j], ring[4 + j]], [side, side, side])
		_triangle(tool, [ring[i], ring[4 + j], ring[4 + i]], [side, side, side])
	_triangle(tool, [ring[4], ring[5], ring[6]], [lid, lid, lid])
	_triangle(tool, [ring[4], ring[6], ring[7]], [lid, lid, lid])


## A six-sided column with a pointed tip, darker at its foot.
static func _crystal(tool: SurfaceTool, foot: Vector3, up: Vector3, length: float, width: float) -> void:
	var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	var other := up.cross(side)
	var tip := foot + up * length
	for i in 6:
		var a := side * cos(TAU * i / 6.0) + other * sin(TAU * i / 6.0)
		var b := side * cos(TAU * (i + 1) / 6.0) + other * sin(TAU * (i + 1) / 6.0)
		var low_a := foot + a * width * 0.8
		var low_b := foot + b * width * 0.8
		var high_a := foot + up * length * 0.7 + a * width
		var high_b := foot + up * length * 0.7 + b * width
		## Every other face a little darker: the facets read from far away.
		var shade := 0.72 if i % 2 == 0 else 1.0
		var top := Color(BRIGHT.r * shade, BRIGHT.g * shade, BRIGHT.b, 1.0)
		var middle := DEEP.lerp(top, 0.55)
		_triangle(tool, [low_a, high_b, low_b], [DEEP, middle, DEEP])
		_triangle(tool, [low_a, high_a, high_b], [DEEP, middle, middle])
		_triangle(tool, [high_a, tip, high_b], [middle, top, middle])


static func _rock(tool: SurfaceTool, random: RandomNumberGenerator, at: Vector3, size: float) -> void:
	var ring: Array[Vector3] = []
	for i in 6:
		var turn := TAU * i / 6.0
		ring.append(at + Vector3(cos(turn), 0.0, sin(turn)) * size * random.randf_range(0.8, 1.2))
	var crown := at + Vector3(random.randf_range(-0.2, 0.2) * size, size * random.randf_range(0.6, 0.95), random.randf_range(-0.2, 0.2) * size)
	for i in 6:
		var a := ring[i]
		var b := ring[(i + 1) % 6]
		var high_a := a.lerp(crown, 0.4) + Vector3.UP * size * 0.32
		var high_b := b.lerp(crown, 0.4) + Vector3.UP * size * 0.32
		var color := ROCK.lightened(random.randf_range(0.0, 0.1))
		color.a = 0.0
		_triangle(tool, [a, high_b, b], [color, color, color])
		_triangle(tool, [a, high_a, high_b], [color, color, color])
		_triangle(tool, [high_a, crown, high_b], [color, color, color])


static func _triangle(tool: SurfaceTool, points: Array, colors: Array) -> void:
	for i in 3:
		tool.set_color(colors[i])
		tool.add_vertex(points[i])

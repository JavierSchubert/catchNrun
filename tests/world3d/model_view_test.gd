extends Node
## The 3D models the game loads (assets/models, ModelView): every model of the catalog opens,
## has its images, tiers and animations.
##   godot --headless --path . res://tests/world3d/model_view_test.tscn

const REQUIRED := {
	"hunter": [&"idle", &"walk", &"sprint", &"attack_a", &"attack_b", &"heavy", &"cast", &"hit", &"death", &"spawn"],
	"runner": [&"idle", &"move", &"dodge", &"build", &"hit", &"death", &"spawn"],
	"building": [&"idle", &"build", &"hit", &"destroy"],
}

var _failed := 0


func _ready() -> void:
	_test_catalog()
	_test_models()
	_test_world_position()
	print("model_view_test: %s" % ("OK" if _failed == 0 else "%d FAILED" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
		push_error("FAILED: " + what)


func _names() -> Array:
	return ((load(ModelView.FOLDER + "models.json") as JSON).data as Dictionary).keys()


func _test_catalog() -> void:
	for prefix in ["hunter", "runner"]:
		var count := _names().filter(func(n: String) -> bool: return n.begins_with(prefix)).size()
		_check(count == Unit.SPRITE_COUNT, "%s: one model per selectable look" % prefix)
	for name in ["wall", "tower", "crystal_mine", "heal_tower", "research_center", "item_shop", "caldera_map"]:
		_check(_names().has(name), "catalog has " + name)


func _test_models() -> void:
	for text: String in _names():
		var view := ModelView.create(text)
		add_child(view)
		var meshes := view.find_children("*", "MeshInstance3D", true, false)
		_check(not meshes.is_empty(), text + " has meshes")
		if text == "caldera_map":
			for mesh: MeshInstance3D in meshes:
				for i in mesh.mesh.get_surface_count():
					_check(_image(mesh.get_surface_override_material(i), "color_image"), "map surface has its image")
			view.free()
			continue
		_check(meshes.size() == ModelView.tier_count(text), text + " has one mesh per tier")
		for tier in range(1, ModelView.tier_count(text) + 1):
			view.set_tier(tier)
			var shown := meshes.filter(func(m: MeshInstance3D) -> bool: return m.visible).size()
			_check(shown == tier, "%s tier %d shows %d parts" % [text, tier, shown])
		for image in ["color_image", "normal_image", "surface_image"]:
			_check(_image((meshes[0] as MeshInstance3D).material_override, image), "%s has %s" % [text, image])
		var group := text.get_slice("_", 0)
		for animation: StringName in REQUIRED.get(group, REQUIRED.building):
			view.play(animation)
			_check(view.current_animation() == animation, "%s plays %s" % [text, animation])
		view.free()


func _test_world_position() -> void:
	var place := ModelView.to_world(Vector2(ModelView.CELL, -2.0 * ModelView.CELL), 1.5)
	_check(place.is_equal_approx(Vector3(1.0, 1.5, -2.0)), "game x / y become 3D x / z, one unit per cell")


func _image(material: Material, parameter: String) -> bool:
	return material is ShaderMaterial and (material as ShaderMaterial).get_shader_parameter(parameter) is Texture2D

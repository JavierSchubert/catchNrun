shader_type canvas_item;
// Light of the structures (red = lit), drawn into a SubViewport only when one of them changes.

#include "res://src/vision/fog_vision.gdshaderinc"

void fragment() {
	COLOR = vec4(vec3(fog_vision_at(fog_world_pos(UV), fog_level_at(UV))), 1.0);
}

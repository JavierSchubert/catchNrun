shader_type canvas_item;
// World fog of war drawn over the whole map rect (UV 0..1 = world_rect). Currently lit areas
// are computed per pixel from the vision circles (round, cliff-exact); explored_tex (alpha =
// explored at least once, accumulated by fog_explored_stamp.gdshader) dims the rest:
// never explored = unexplored_alpha, explored but not lit now = seen_alpha.

#include "res://src/vision/fog_vision.gdshaderinc"

uniform vec4 fog_color : source_color = vec4(0.015, 0.02, 0.035, 1.0);
uniform float unexplored_alpha = 0.72;
uniform float seen_alpha = 0.5;
uniform sampler2D explored_tex : filter_linear, repeat_disable;

void fragment() {
	float vis = fog_vision_at(fog_world_pos(UV), fog_level_at(UV));
	float explored = texture(explored_tex, UV).a;
	float base = mix(unexplored_alpha, seen_alpha, explored);
	COLOR = vec4(fog_color.rgb, base * (1.0 - vis) * fog_color.a);
}

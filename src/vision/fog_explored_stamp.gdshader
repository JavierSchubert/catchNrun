shader_type canvas_item;
// Stamps the currently lit area into the explored render target (a SubViewport that is never
// cleared, so explored terrain only grows). Alpha 1 = lit now; alpha 0 leaves the texel as is.

#include "res://src/vision/fog_vision.gdshaderinc"

void fragment() {
	float vis = fog_vision_at(fog_world_pos(UV), fog_level_at(UV));
	COLOR = vec4(1.0, 1.0, 1.0, step(0.5, vis));
}

shader_type spatial;
// Structures. Stencil 0 marks what may cover a unit (unit_outline.gdshader).
render_mode cull_disabled;
stencil_mode write, compare_always, 0;

#include "res://src/world3d/model_surface.gdshaderinc"

void fragment() {
	surface_look(UV, ALBEDO, EMISSION, ROUGHNESS, METALLIC, NORMAL_MAP);
}

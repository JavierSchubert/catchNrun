shader_type spatial;
// Units: like structures, but they can turn see-through (Phase) and leave stencil 1.
render_mode cull_disabled;
stencil_mode write, compare_always, 1;

#include "res://src/world3d/model_surface.gdshaderinc"

// Thin light edge, so that a dark Hunter stands out from the dark ground.
uniform vec3 edge_color : source_color = vec3(0.78, 0.8, 0.95);
uniform float edge_strength = 0.5;

void fragment() {
	// See-through as a fine dot pattern: no sorting, shadows and outline keep working.
	if (tint.a < 1.0) {
		vec2 cell = floor(mod(FRAGCOORD.xy, 4.0));
		vec2 half_cell = floor(cell * 0.5);
		vec2 fine = cell - half_cell * 2.0;
		float order = (fine.x * 2.0 + fine.y * 3.0 - fine.x * fine.y * 4.0) * 4.0
			+ (half_cell.x * 2.0 + half_cell.y * 3.0 - half_cell.x * half_cell.y * 4.0);
		if (order + 0.5 > tint.a * 16.0) {
			discard;
		}
	}
	surface_look(UV, ALBEDO, EMISSION, ROUGHNESS, METALLIC, NORMAL_MAP);
	float edge = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 2.5);
	EMISSION += edge_color * edge * edge_strength * tint.rgb;
}

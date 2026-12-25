shader_type spatial;
// Units: like structures, but they can turn see-through (Phase) and leave stencil 1.
render_mode cull_disabled;
stencil_mode write, compare_always, 1;

#include "res://src/world3d/model_surface.gdshaderinc"

// Thin light edge, so that a dark Hunter stands out from the dark ground; skills recolour it
// (UnitEffects). Alpha = strength.
instance uniform vec4 edge : instance_index(2) = vec4(0.78, 0.8, 0.95, 0.5);
// Colour the self-lit parts (blades, crystals) take on. Alpha = share.
instance uniform vec4 charge : instance_index(3) = vec4(0.0);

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
	float lit = surface_look(UV, ALBEDO, EMISSION, ROUGHNESS, METALLIC, NORMAL_MAP);
	EMISSION = mix(EMISSION, charge.rgb * (lit * 1.6 + 0.12) * tint.rgb, charge.a);
	float rim = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 2.5);
	EMISSION += edge.rgb * rim * edge.a * tint.rgb;
}

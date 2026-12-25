shader_type spatial;
// Structures. Stencil 0 marks what may cover a unit (unit_outline.gdshader).
render_mode cull_disabled;
stencil_mode write, compare_always, 0;

#include "res://src/world3d/model_surface.gdshaderinc"

// Heal Tower: colour its green light turns to with the level. Alpha 0 = as painted.
instance uniform vec4 energy : source_color, instance_index(1) = vec4(0.0);

void fragment() {
	surface_look(UV, ALBEDO, EMISSION, ROUGHNESS, METALLIC, NORMAL_MAP);
	float green = clamp((EMISSION.g - max(EMISSION.r, EMISSION.b)) / max(EMISSION.g, 0.001) * 2.5, 0.0, 1.0);
	EMISSION = mix(EMISSION, energy.rgb * EMISSION.g * 1.3, green * energy.a);
}

shader_type spatial;
// Preview of a structure before it is placed: only light, green where it may stand, red where not.
render_mode unshaded, blend_add, cull_back, shadows_disabled, depth_draw_always;

instance uniform vec4 color : source_color = vec4(0.35, 1.0, 0.5, 1.0);

void fragment() {
	float edge = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 1.6);
	float line = 0.82 + 0.18 * step(0.5, fract(FRAGCOORD.y * 0.125 - TIME * 1.5));
	ALBEDO = color.rgb * (0.14 + 0.75 * edge) * line;
}

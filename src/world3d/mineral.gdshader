shader_type spatial;
// Mineral outcrop (MineralModel): dark rock and self-lit violet crystals from vertex colours.
// Alpha of the vertex colour = self-lit share. Stencil 0 as in model.gdshader.
stencil_mode write, compare_always, 0;

instance uniform vec4 tint : instance_index(0) = vec4(1.0);

void fragment() {
	float lit = COLOR.a;
	vec3 color = COLOR.rgb;
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	ALBEDO = color * mix(1.0, 0.45, lit) * tint.rgb;
	EMISSION = color * lit * (0.42 + 0.55 * edge) * tint.rgb;
	ROUGHNESS = mix(0.95, 0.18, lit);
	SPECULAR = mix(0.2, 0.7, lit);
}

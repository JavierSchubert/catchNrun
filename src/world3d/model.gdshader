shader_type spatial;
// Units and structures (assets/models, built by art/game/build.mjs).
render_mode cull_disabled;

uniform sampler2D color_image : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_image : hint_normal, filter_linear_mipmap_anisotropic;
// red = self-lit part, green = roughness, blue = metal
uniform sampler2D surface_image : filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.0);
uniform float glow = 1.1;

void fragment() {
	vec3 color = texture(color_image, UV).rgb;
	vec4 surface = texture(surface_image, UV);
	float lit = surface.r;
	ALBEDO = mix(color * tint.rgb, vec3(0.02), lit);
	EMISSION = color * lit * glow;
	ROUGHNESS = mix(surface.g, 0.25, lit);
	METALLIC = surface.b * (1.0 - lit);
	NORMAL_MAP = texture(normal_image, UV).rgb;
}

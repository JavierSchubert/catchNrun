// Shared look of units and structures (assets/models, built by art/game/build.mjs).
uniform sampler2D color_image : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_image : hint_normal, filter_linear_mipmap_anisotropic;
// red = self-lit part, green = roughness, blue = metal
uniform sampler2D surface_image : filter_linear_mipmap;
uniform float glow = 1.1;
// Colour multiplier per model: fog, status effects. Alpha = share of the model that is drawn.
instance uniform vec4 tint : instance_index(0) = vec4(1.0);

// Returns the self-lit share.
float surface_look(vec2 uv, out vec3 albedo, out vec3 emission, out float roughness, out float metallic, out vec3 normal_map) {
	vec3 color = texture(color_image, uv).rgb;
	vec4 surface = texture(surface_image, uv);
	float lit = surface.r;
	albedo = mix(color, vec3(0.02), lit) * tint.rgb;
	emission = color * lit * glow * tint.rgb;
	roughness = mix(surface.g, 0.25, lit);
	metallic = surface.b * (1.0 - lit);
	normal_map = texture(normal_image, uv).rgb;
	return lit;
}

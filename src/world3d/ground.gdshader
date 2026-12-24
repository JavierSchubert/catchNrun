shader_type spatial;
// Map surfaces. Vertex colour = square root of tint and shading, alpha = how much the image glows.
render_mode cull_disabled;

uniform sampler2D color_image : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_image : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;

void fragment() {
	vec3 color = texture(color_image, UV).rgb;
	ALBEDO = color * COLOR.rgb * COLOR.rgb * (1.0 - step(0.5, COLOR.a));
	EMISSION = color * COLOR.a;
	ROUGHNESS = 0.88;
	METALLIC = 0.0;
	NORMAL_MAP = texture(normal_image, UV).rgb;
}

shader_type spatial;
// Map surfaces. Vertex colour = square root of tint and shading, alpha = how much the image glows.
render_mode cull_disabled;
stencil_mode write, compare_always, 0;
// overlay_image: the 2D world (fog, grid, rings, ...) seen from above, colours premultiplied by alpha.

uniform sampler2D color_image : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_image : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D overlay_image : filter_linear, repeat_disable, hint_default_transparent;
// Part of the 2D world the overlay shows: corner, size (game px). Zero size = no overlay.
uniform vec4 overlay_rect = vec4(0.0);
// Left, top, right, bottom of the playable map. The rocks around it take the overlay (fog) of its edge.
uniform vec4 map_bounds = vec4(-1.0e6, -1.0e6, 1.0e6, 1.0e6);

// Share by which lamps (alpha above one half) go up and down.
uniform float twinkle = 0.0;
// How far the image sways (water), share of the image.
uniform float flow = 0.0;

const float CELL = 64.0;
// The overlay (fog) ends exactly at the map edge: read it this far inside (game px).
const float EDGE_INSET = 8.0;

varying vec2 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz * CELL;
}

void fragment() {
	vec2 uv = UV + flow * vec2(sin(TIME * 0.7 + UV.y * 25.0), cos(TIME * 0.6 + UV.x * 25.0));
	vec3 color = texture(color_image, uv).rgb;
	vec4 overlay = vec4(0.0);
	if (overlay_rect.z > 0.0) {
		overlay = texture(overlay_image, (clamp(place, map_bounds.xy + EDGE_INSET, map_bounds.zw - EDGE_INSET) - overlay_rect.xy) / overlay_rect.zw);
	}
	float keep = 1.0 - overlay.a;
	// Behind the border rocks the ground sinks into the dark.
	float outside = length(max(max(map_bounds.xy - place, place - map_bounds.zw), 0.0)) / CELL;
	keep *= 1.0 - smoothstep(1.5, 4.0, outside);
	ALBEDO = color * COLOR.rgb * COLOR.rgb * (1.0 - step(0.5, COLOR.a)) * keep;
	// Lamps shine in their own colour, each in its own rhythm (lava is white here).
	float lamp = step(0.5, COLOR.a);
	vec2 spot = floor(place / 14.0);
	float wave = 1.0 - twinkle * (0.5 + 0.5 * sin(TIME * 2.6 + spot.x * 1.7 + spot.y * 2.9));
	EMISSION = color * COLOR.a * mix(vec3(1.0), COLOR.rgb * COLOR.rgb * wave, lamp) * keep + overlay.rgb;
	SPECULAR = 0.5 * keep;
	ROUGHNESS = 0.88;
	METALLIC = 0.0;
	NORMAL_MAP = texture(normal_image, uv).rgb;
}

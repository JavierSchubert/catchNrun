// Shared by the world fog shaders (docs/vision.README.md §3.1, §10): per-pixel vision circles
// with terrain levels, so the lit area is round and stops exactly at plateau cliffs.
//
// sources[i] = (center.x, center.y, radius, sight_mask) in world pixels; sight_mask 0 sees every
// level. level_tex holds the terrain level bit mask per texel in its red channel (mask / 255),
// 0 everywhere on a flat map.

const int MAX_FOG_SOURCES = 96;

uniform vec4 sources[96];
uniform int source_count = 0;
uniform vec4 world_rect = vec4(0.0, 0.0, 1.0, 1.0); // position.xy, size.xy
uniform sampler2D level_tex : filter_nearest, repeat_disable;
// Width in pixels of the soft rim just inside a vision circle.
uniform float edge_feather = 56.0;

vec2 fog_world_pos(vec2 uv) {
	return world_rect.xy + uv * world_rect.zw;
}

int fog_level_at(vec2 uv) {
	return int(texture(level_tex, uv).r * 255.0 + 0.5);
}

// Light of everything that stands still (structures), drawn once when it changes (fog_lit.gdshader).
uniform sampler2D lit_tex : filter_linear, repeat_disable, hint_default_black;

// 1.0 = fully lit, 0.0 = outside every circle a source on a matching level casts.
float fog_vision_at(vec2 world, int level) {
	float vis = 0.0;
	for (int i = 0; i < MAX_FOG_SOURCES; i++) {
		if (i >= source_count) {
			break;
		}
		vec4 s = sources[i];
		int sight = int(s.w + 0.5);
		if (sight != 0 && level != 0 && (sight & level) == 0) {
			continue;
		}
		float d = distance(world, s.xy);
		vis = max(vis, 1.0 - smoothstep(s.z - edge_feather, s.z, d));
	}
	return vis;
}

// The moving sources drawn live over the light of the structures.
float fog_light_at(vec2 uv) {
	return max(fog_vision_at(fog_world_pos(uv), fog_level_at(uv)), texture(lit_tex, uv).r);
}

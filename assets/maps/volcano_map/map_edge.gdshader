shader_type canvas_item;
// The abyss around the map (docs/volcano_map.README.md §3): dark depth with lava glowing far below,
// drifting smoke and rising embers. The painted border (Border: rim stones, the south wall) lies
// on top of it. Drawn by MapEdge on strips around the map, in map coordinates (0..map_size).
// Purely visual.

uniform vec2 map_size = vec2(4608.0, 3072.0);
uniform vec4 void_color : source_color = vec4(0.05, 0.022, 0.026, 1.0);
uniform vec4 glow_color : source_color = vec4(1.0, 0.32, 0.07, 1.0);
uniform float glow_strength = 0.6;
// Right at the map the abyss lies in the cliff's shadow; the glow grows over this distance.
uniform float shadow_depth = 520.0;

varying vec2 map_pos;

void vertex() {
	map_pos = VERTEX;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec2 hash2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float total = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 4; i++) {
		total += noise(p) * amp;
		p = p * 2.03 + vec2(17.3, 9.1);
		amp *= 0.5;
	}
	return total / 0.9375;
}

void fragment() {
	vec2 p = map_pos;
	float t = TIME;
	// Distance from the map (0 at its edge).
	vec2 outside = max(max(-p, p - map_size), vec2(0.0));
	float dist = length(outside);
	// Far below: lava glow in slow patches and thin glowing rivers that breathe.
	float g = fbm(p / 620.0 + vec2(t * 0.012, t * 0.007));
	float r = 1.0 - abs(fbm(p / 420.0 + vec2(5.2, 1.3)) * 2.0 - 1.0);
	float river = smoothstep(0.9, 0.985, r) * (0.65 + 0.35 * sin(t * 0.9 + g * 9.0));
	float depth = smoothstep(0.0, shadow_depth, dist);
	vec3 c = void_color.rgb;
	c += glow_color.rgb * glow_strength * depth * (0.32 * g * g + 0.55 * river);
	// Smoke drifting over it.
	float smoke = fbm(p / 300.0 + vec2(t * 0.035, -t * 0.05));
	c = mix(c, vec3(0.1, 0.075, 0.075), smoothstep(0.55, 0.9, smoke) * 0.55);
	// Embers rising out of the depth.
	vec2 q = p + vec2(sin(p.y / 140.0 + t * 0.6) * 12.0, t * 34.0);
	vec2 cell = floor(q / 80.0);
	float h = hash(cell);
	if (h > 0.82) {
		vec2 spot = (cell + hash2(cell + 3.1) * 0.8 + 0.1) * 80.0;
		float spark = smoothstep(3.2, 0.0, length(q - spot));
		float flicker = 0.55 + 0.45 * sin(t * 3.0 + h * 40.0);
		c += glow_color.rgb * vec3(1.0, 1.25, 1.4) * spark * flicker * (0.4 + 0.6 * depth);
	}
	COLOR = vec4(c, 1.0);
}

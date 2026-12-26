shader_type spatial;
// Snowflakes (Snowfall). The instance origin is a random place 0..1 in a box around `center`.
render_mode unshaded, cull_disabled, depth_draw_never, skip_vertex_transform, shadows_disabled;

uniform vec3 center = vec3(0.0);

// Size of the box in cells: covers the ground at the furthest zoom.
const vec3 BOX = vec3(76.0, 20.0, 64.0);

varying float strength;

void vertex() {
	vec3 seed = MODEL_MATRIX[3].xyz;
	float own = fract(seed.x * 57.3 + seed.z * 31.7);
	vec3 place = seed * BOX;
	place.y -= TIME * (1.1 + own * 1.1);
	place.x += TIME * 0.45 + sin(TIME * (0.5 + own) + own * 40.0) * 0.45;
	place.z += cos(TIME * (0.4 + own * 0.8) + own * 25.0) * 0.35;
	vec3 low = vec3(center.x - BOX.x * 0.5, 0.0, center.z - BOX.z * 0.5);
	place = low + mod(place - low, BOX);
	// Flakes appear at the top and melt at the ground.
	strength = smoothstep(0.0, 1.0, place.y) * smoothstep(BOX.y, BOX.y - 3.0, place.y);
	VERTEX = (VIEW_MATRIX * vec4(place, 1.0)).xyz + vec3(VERTEX.xy * (0.07 + 0.09 * own), 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	ALBEDO = vec3(0.96, 0.98, 1.0);
	ALPHA = smoothstep(0.5, 0.15, length(UV - 0.5)) * strength * 0.85;
}

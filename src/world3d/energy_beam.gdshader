shader_type spatial;
// A line of energy that always faces the camera (EnergyBeam). The mesh is a square from -1 to 1;
// the node's x axis runs from the start to the end of the beam.
render_mode unshaded, cull_disabled, blend_premul_alpha, shadows_disabled, depth_draw_never, fog_disabled;

// Alpha = strength.
instance uniform vec4 color : source_color, instance_index(0) = vec4(0.12, 0.77, 0.94, 1.0);
// Cells: x = half width, y = radius of the glow at the start, z = at the end; w = 1: pointed start (a shot).
instance uniform vec4 shape : instance_index(1) = vec4(0.05, 0.1, 0.15, 0.0);
// How much the beam waves and flows, and an offset so that beams differ.
instance uniform vec2 motion : instance_index(2) = vec2(1.0, 0.0);

// Drawn a little in front of its place, so that the glow is not cut off by the surface it hits.
const float LIFT = 0.3;

varying vec2 at;
varying flat float span;

void vertex() {
	vec3 from = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 to = (MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 1.0)).xyz;
	vec2 way = to.xy - from.xy;
	span = length(way);
	way = span > 0.001 ? way / span : vec2(1.0, 0.0);
	float reach = max(max(shape.y, shape.z), shape.x * 3.0);
	at = vec2(mix(-reach, span + reach, VERTEX.x * 0.5 + 0.5), VERTEX.y * reach);
	vec3 place = mix(from, to, span > 0.001 ? clamp(at.x / span, 0.0, 1.0) : 0.0);
	place.xy = from.xy + way * at.x + vec2(-way.y, way.x) * at.y;
	POSITION = PROJECTION_MATRIX * vec4(place, 1.0);
	vec4 lifted = PROJECTION_MATRIX * vec4(place + vec3(0.0, 0.0, LIFT), 1.0);
	POSITION.z = lifted.z / lifted.w * POSITION.w;
}

float ball(vec2 place, float radius, out float core) {
	float r = length(place) / max(radius, 0.001);
	core = smoothstep(0.42, 0.18, r);
	return radius > 0.001 ? exp(-r * r * 5.0) : 0.0;
}

void fragment() {
	float share = span > 0.001 ? clamp(at.x / span, 0.0, 1.0) : 0.0;
	float time = TIME + motion.y;
	float wave = sin(at.x * 5.0 - time * 11.0) + 0.6 * sin(at.x * 11.0 + time * 17.0);
	float off = at.y - wave * shape.x * 0.55 * motion.x * sin(3.14159 * share);
	float width = shape.x * mix(1.0, share, shape.w) + 0.0001;
	float inside = span > 0.001 ? step(0.0, at.x) * step(at.x, span) : 0.0;
	float flow = 1.0 - 0.3 * motion.x * (0.5 + 0.5 * sin(at.x * 8.0 - time * 22.0));
	float fade = mix(1.0, sqrt(share), shape.w);
	float line = exp(-off * off / (width * width) * 1.1) * inside * fade * flow;
	float core = smoothstep(0.62, 0.2, abs(off) / width) * inside * fade;
	float start_core;
	float end_core;
	float start = ball(at, shape.y, start_core);
	float end = ball(at - vec2(span, 0.0), shape.z, end_core);
	float glow = min(max(max(line, start), end), 1.0);
	core = max(max(core * 0.8, start_core), end_core);
	ALBEDO = mix(color.rgb, vec3(1.0), core * 0.5) * max(glow, core) * color.a;
	// Covers part of the ground, otherwise the light turns white on bright stone.
	ALPHA = max(glow * 0.65, core) * color.a;
}

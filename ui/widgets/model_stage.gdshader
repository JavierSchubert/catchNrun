shader_type canvas_item;
// Fades the edges of a model picture out, so that it melts into the panel behind it.

// Share of the size over which each edge fades: left, top, right, bottom. 0 = hard edge.
uniform vec4 edges = vec4(0.0);

float fade(float distance_to_edge, float width) {
	return width > 0.0 ? smoothstep(0.0, width, distance_to_edge) : 1.0;
}

void fragment() {
	vec4 picture = texture(TEXTURE, UV);
	picture.a *= fade(UV.x, edges.x) * fade(UV.y, edges.y) * fade(1.0 - UV.x, edges.z) * fade(1.0 - UV.y, edges.w);
	COLOR = picture;
}

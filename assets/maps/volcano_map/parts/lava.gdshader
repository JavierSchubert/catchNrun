shader_type canvas_item;
// Glowing lava (docs/volcano_map.README.md): the painted lava stays, and its hot parts pulse in
// sequences. Slow waves of heat roll across the pool, and every lava cell flares on its own beat, so
// the cells light up one after another. `heat` (built by tools/volcano_map_art.py) marks the hot
// pixels (lava and glowing seams); the dark rock around stays as painted. Purely visual, per client.

uniform sampler2D heat : filter_linear, repeat_disable;
// Seconds of one heat wave across the pool.
uniform float wave_period = 3.2;
// Wave length in texture px; smaller = more waves at once.
uniform float wave_length = 260.0;
// Size of a flaring cell in texture px (about one painted lava cell).
uniform float cell_size = 26.0;
// Seconds of one cell flare.
uniform float cell_period = 2.4;
// How strongly the hot parts brighten at the peak of a pulse.
uniform float glow = 0.55;
// How much they dim in the trough (0 = never darker than painted).
uniform float dim = 0.16;
uniform vec4 hot_color : source_color = vec4(1.0, 0.72, 0.22, 1.0);

vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

// Random 0..1 per Voronoi cell (the cell the pixel belongs to).
float cell_phase(vec2 px) {
	vec2 g = px / cell_size;
	vec2 i = floor(g);
	vec2 f = fract(g);
	float best = 9.0;
	vec2 id = i;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			vec2 r = o + hash2(i + o) - f;
			float d = dot(r, r);
			if (d < best) {
				best = d;
				id = i + o;
			}
		}
	}
	return hash2(id + vec2(17.0, 3.0)).x;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float h = texture(heat, UV).r;
	if (h > 0.003) {
		vec2 px = UV / TEXTURE_PIXEL_SIZE;
		float t = TIME;
		// Waves roll diagonally (south-east) across the pool.
		float along = (px.x * 0.8 + px.y) / wave_length;
		float wave = 0.5 + 0.5 * sin(6.2831 * (t / wave_period - along));
		// Each cell flares on its own beat: short bright peaks, one cell after another.
		float beat = fract(t / cell_period + cell_phase(px));
		float flare = pow(max(0.0, 1.0 - abs(beat - 0.5) * 2.0), 3.0);
		float pulse = clamp(wave * 0.6 + flare * 0.8, 0.0, 1.4);
		c.rgb *= 1.0 - dim * h * (1.0 - wave);
		c.rgb += hot_color.rgb * h * pulse * glow * c.a;
	}
	COLOR = c;
}

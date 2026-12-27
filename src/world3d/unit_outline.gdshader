shader_type spatial;
// Second pass of units: a flat team-coloured shape where a structure or rock covers them.
render_mode unshaded, depth_test_disabled, shadows_disabled, blend_mix, cull_disabled;
stencil_mode read, write, compare_not_equal, 1;

// Set together with the values of the body (ModelView.set_shader_value).
uniform vec4 team_color : source_color = vec4(1.0, 1.0, 1.0, 0.0);

void fragment() {
	ALBEDO = team_color.rgb;
	ALPHA = team_color.a;
}

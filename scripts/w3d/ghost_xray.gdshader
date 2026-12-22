shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_back, shadows_disabled, fog_disabled;
uniform vec4 col : source_color = vec4(0.4, 1.0, 0.5, 0.45);
void fragment() {
	float l = dot(COLOR.rgb, vec3(0.33));
	ALBEDO = col.rgb * (0.65 + 0.6 * l);
	ALPHA = col.a * 0.35;
}

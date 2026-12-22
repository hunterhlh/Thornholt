// Unshaded flat overlays: selection rings, highlights, light pools. Vertex colour * col.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec4 col : source_color = vec4(1.0);
uniform float pulse = 0.0;
void fragment() {
	float p = 1.0 - pulse * 0.35 * (0.5 + 0.5 * sin(TIME * 5.0));
	ALBEDO = col.rgb * COLOR.rgb;
	ALPHA = col.a * COLOR.a * p;
}

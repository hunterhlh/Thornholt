// Expanding water ring (flat quad).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
varying vec4 icol;
void vertex() { icol = COLOR; }
void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float r = smoothstep(0.78, 0.9, d) * (1.0 - smoothstep(0.9, 1.0, d));
	ALBEDO = vec3(0.92, 0.97, 1.0);
	ALPHA = r * icol.a;
}

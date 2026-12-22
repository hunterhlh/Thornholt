// Warm light pool on the ground at night (additive radial falloff).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float amount = 0.0;
uniform vec4 col : source_color = vec4(1.0, 0.62, 0.28, 1.0);
void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float a = (1.0 - smoothstep(0.0, 1.0, d));
	a = a * a;
	ALBEDO = col.rgb * a * amount * 0.55;
}

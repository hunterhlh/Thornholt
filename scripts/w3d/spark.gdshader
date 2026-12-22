// Particles: camera-facing quads coloured per instance.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
varying vec4 icol;
void vertex() {
	icol = COLOR;
	vec3 c = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec3 wp = c + (right * VERTEX.x + up * VERTEX.y) * s;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
}
void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	if (d > 1.0) { discard; }
	ALBEDO = icol.rgb;
	ALPHA = icol.a * (1.0 - smoothstep(0.6, 1.0, d));
}

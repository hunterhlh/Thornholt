// Water: depth tint from vertex colour (r = depth 0 shore .. 1 deep), scrolling ripples,
// shoreline foam, winter ice at the edges.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx, shadows_disabled;
#include "res://scripts/w3d/common.gdshaderinc"

uniform sampler2D noise : filter_linear, repeat_enable;
uniform vec3 shallow : source_color = vec3(0.35, 0.54, 0.52);
uniform vec3 deep : source_color = vec3(0.16, 0.3, 0.38);
uniform vec3 foam : source_color = vec3(0.85, 0.88, 0.82);
uniform float ice = 0.0;
uniform float night = 0.0;
uniform vec2 msize = vec2(56.0, 42.0);
uniform vec3 edge_col : source_color = vec3(0.16, 0.2, 0.17);
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(TIME * 1.3 + wpos.x * 1.7 + wpos.z * 1.1) * 0.012;
}

void fragment() {
	float d = COLOR.r;
	vec2 tp = wpos.xz;
	vec4 a = texture(noise, tp * 0.11 + vec2(TIME * 0.012, TIME * 0.007));
	vec4 b = texture(noise, tp * 0.23 - vec2(TIME * 0.009, -TIME * 0.015));
	vec2 nn = (a.gb + b.gb - 1.0);
	vec3 col = mix(shallow, deep, smoothstep(0.05, 0.9, d));
	// glints
	float gl = smoothstep(0.8, 0.86, a.r * 0.5 + b.r * 0.5) * (1.0 - night * 0.7);
	col += vec3(0.12) * gl * smoothstep(0.1, 0.4, d);
	// foam line
	float fl = (1.0 - smoothstep(0.0, 0.14 + 0.05 * sin(TIME * 1.4 + tp.x * 2.0 + tp.y), d)) * (0.55 + 0.45 * b.r);
	col = mix(col, foam, fl * 0.7);
	// ice
	float ic = smoothstep(0.0, 0.08, ice * 0.75 - d + (a.r - 0.5) * 0.25);
	col = mix(col, mix(vec3(0.78, 0.86, 0.92), vec3(0.9, 0.95, 0.98), b.g), ic);
	vec2 o = max(max(-tp, tp - msize), vec2(0.0));
	float out_k = smoothstep(0.0, 9.0, length(o) + (a.r - 0.5) * 3.0);
	col = mix(col, edge_col, out_k * 0.85);
	ALBEDO = to_lin(col);
	NORMAL_MAP = normalize(vec3(nn * (0.55 * (1.0 - ic)), 1.0)) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.0;
	ROUGHNESS = mix(0.22, 0.6, ic);
	SPECULAR = 0.45 * (1.0 - night * 0.7);
	ALPHA = clamp(mix(0.5, 0.94, smoothstep(0.0, 0.55, d)) + fl * 0.3 + ic, 0.0, 1.0);
}

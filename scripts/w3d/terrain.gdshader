// Painterly ground: tile fields (sand/rock/water/trodden) blended through noise,
// season palette uniforms, snow cover, wet/underwater darkening.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
#include "res://scripts/w3d/common.gdshaderinc"

uniform sampler2D fields : filter_linear, repeat_disable;
uniform sampler2D noise : filter_linear, repeat_enable;
uniform vec2 msize = vec2(56.0, 42.0);
uniform vec3 g0 : source_color;
uniform vec3 g1 : source_color;
uniform vec3 g2 : source_color;
uniform vec3 heath : source_color;
uniform float heath_amt = 0.0;
uniform vec3 soil : source_color;
uniform vec3 sand0 : source_color;
uniform vec3 sand1 : source_color;
uniform vec3 rock0 : source_color;
uniform vec3 rock1 : source_color;
uniform vec3 bed : source_color;
uniform float snow = 0.0;
uniform float water_y = -0.07;
uniform vec3 edge_col : source_color = vec3(0.16, 0.2, 0.17);

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = NORMAL;
}

void fragment() {
	vec2 tp = wpos.xz;
	vec4 n = texture(noise, tp * 0.035);
	vec4 m = texture(noise, tp * 0.17 + vec2(0.37, 0.11));
	vec4 f2 = texture(noise, tp * 0.9);
	vec2 warp = (n.gb - 0.5) * 0.9 + (m.gb - 0.5) * 0.25;
	vec4 f = texture(fields, (tp + warp) / msize);
	// --- grass
	vec3 c = mix(g0, g1, smoothstep(0.28, 0.72, n.r));
	c = mix(c, g2, smoothstep(0.55, 0.85, m.r) * 0.55);
	c = mix(c, heath * (0.85 + 0.3 * f2.b), heath_amt * smoothstep(0.52, 0.68, n.a) * (0.55 + 0.45 * smoothstep(0.4, 0.7, m.a)));
	c *= 0.9 + 0.2 * f2.r;
	// trodden earth around buildings / paths
	float tr = smoothstep(0.25, 0.65, f.a + (m.b - 0.5) * 0.5);
	c = mix(c, soil * (0.92 + 0.16 * m.g), tr * 0.7);
	// --- rocky highland
	float rk = smoothstep(0.38, 0.62, f.g + (m.r - 0.5) * 0.35);
	vec3 rc = mix(rock0, rock1, smoothstep(0.3, 0.7, m.g) );
	rc *= 0.9 + 0.2 * mix(f2.b, m.b, 0.6);
	float crack = smoothstep(0.64, 0.7, texture(noise, tp * 0.45).a) * 0.25;
	rc *= 1.0 - crack;
	c = mix(c, rc, rk * (1.0 - smoothstep(0.75, 0.95, wnrm.y) * 0.25 * (1.0 - snow)));
	// --- sand / shore
	float sd = smoothstep(0.3, 0.6, f.r + (m.g - 0.5) * 0.4);
	vec3 sc = mix(sand0, sand1, f2.g) ;
	c = mix(c, sc, sd);
	// --- wet + underwater
	float wet = 1.0 - smoothstep(water_y - 0.01, water_y + 0.012, wpos.y);
	c = mix(c, c * 0.62, wet);
	float deep = smoothstep(water_y - 0.05, water_y - 0.45, wpos.y);
	c = mix(c, bed, deep);
	// --- snow
	float sn = snow * (0.55 + 0.45 * smoothstep(0.55, 0.9, wnrm.y));
	float sv = n.r * 0.45 + m.b * 0.35 + f2.r * 0.2;
	sn = smoothstep(0.25, 0.55, sn + (sv - 0.5) * 0.6 + snow * 0.2) * clamp(snow * 4.0, 0.0, 1.0);
	sn *= 1.0 - wet;
	vec3 snc = mix(vec3(0.74, 0.78, 0.85), vec3(0.88, 0.9, 0.93), smoothstep(0.2, 0.8, f2.g * 0.6 + m.r * 0.4));
	c = mix(c, snc, sn);
	// soft vignette outside the playable map
	vec2 o = max(max(-tp, tp - msize), vec2(0.0));
	float out_k = smoothstep(0.0, 9.0, length(o) + (n.r - 0.5) * 3.0);
	c = mix(c, edge_col, out_k * 0.85);
	ALBEDO = to_lin(c);
	ROUGHNESS = 1.0;
}

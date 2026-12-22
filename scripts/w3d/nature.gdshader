// Trees, bushes, rocks, grass: vertex colours with flags in alpha
//   a>0.95 solid (bark, rock)   ~0.9 shrub leaves   ~0.75 broadleaf foliage
//   ~0.5 conifer needles        ~0.3 berries/flowers (fixed colour)   ~0.62 grass blades
// Season colours come from uniforms; INSTANCE_CUSTOM.x = per-tree variety (0..1).
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
#include "res://scripts/w3d/common.gdshaderinc"

uniform vec3 leaf_a : source_color;
uniform vec3 leaf_b : source_color;
uniform vec3 leaf_c : source_color;
uniform vec3 blossom : source_color;
uniform float blossom_amt = 0.0;
uniform float autumn_mix = 0.0;
uniform vec3 needle : source_color;
uniform vec3 shrub : source_color;
uniform vec3 grass : source_color;
uniform float leaf_cover = 1.0;
uniform float snow = 0.0;
uniform float sway = 1.0;
uniform float flowers = 1.0;

varying vec3 wpos;
varying vec3 wnrm;
varying float vari;
varying float lh;

void vertex() {
	vec3 org = MODEL_MATRIX[3].xyz;
	float ph = org.x * 0.73 + org.z * 1.37;
	float hh = max(VERTEX.y, 0.0);
	float s = sway * hh * hh * 0.035 * (sin(TIME * 1.6 + ph) * 0.7 + sin(TIME * 2.7 + ph * 1.9) * 0.3);
	if (COLOR.a > 0.55 && COLOR.a < 0.7) {
		s = sway * hh * 0.25 * (sin(TIME * 2.2 + ph + VERTEX.x * 3.0) * 0.6 + sin(TIME * 3.7 + ph * 1.3) * 0.4);
	}
	VERTEX.x += s;
	VERTEX.z += s * 0.5;
	vari = INSTANCE_CUSTOM.x;
	lh = VERTEX.y;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float fa = COLOR.a;
	vec3 shade = COLOR.rgb;
	vec3 c = shade;
	float snowable = 1.0;
	if (fa > 0.93) {
		c = shade;
	} else if (fa > 0.84) {
		c = shrub * shade.r * 1.15;
	} else if (fa > 0.69) {
		// broadleaf: per-blob leaf fall in autumn/winter
		float cell = h21(floor(wpos.xz * 3.1) + floor(wpos.y * 3.1) * 7.13);
		if (cell > leaf_cover * 1.05 - 0.02) {
			discard;
		}
		vec3 lc = leaf_a;
		float v2 = fract(vari * 7.31);
		vec3 au = vari < 0.34 ? leaf_a : (vari < 0.67 ? leaf_b : leaf_c);
		vec3 sm = mix(leaf_a, leaf_b, v2 * 0.6);
		lc = mix(sm, au, autumn_mix);
		lc = mix(lc, blossom, blossom_amt * step(0.72, vari) * (0.55 + 0.45 * smoothstep(0.3, 0.6, vnoise(wpos.xz * 7.0 + wpos.y * 5.0))));
		c = lc * shade.r * 1.2;
	} else if (fa > 0.55) {
		if (vari < snow * 0.75) { discard; }
		c = grass * shade.r * 1.1;
		snowable = 0.0;
	} else if (fa > 0.4) {
		c = needle * shade.r * 1.2;
	} else if (fa > 0.2) {
		if (vari > flowers) { discard; }
		c = shade;
		snowable = 0.3;
	}
	vec3 lin = to_lin(c);
	float sn = snow * smoothstep(0.25, 0.7, wnrm.y) * snowable;
	sn *= smoothstep(0.2, 0.5, vnoise(wpos.xz * 6.0 + wpos.y * 3.0) * 0.7 + snow * 0.45);
	lin = mix(lin, to_lin(vec3(0.84, 0.87, 0.92)), clamp(sn, 0.0, 1.0));
	ALBEDO = lin;
	ROUGHNESS = 1.0;
}

// Banners, flags, sails: vertex colour, waving by UV.x (0 at the pole).
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;
#include "res://scripts/w3d/common.gdshaderinc"

uniform float wind = 1.0;
uniform float cut_y = 1000.0;
varying vec3 wpos;

void vertex() {
	vec3 org = MODEL_MATRIX[3].xyz;
	float ph = org.x * 0.9 + org.z * 1.7 + VERTEX.y * 2.0;
	float k = UV.x;
	float w = sin(TIME * 4.2 + ph - k * 7.0) * 0.06 + sin(TIME * 7.3 + ph * 1.3 - k * 11.0) * 0.025;
	VERTEX += UV.y > 0.5 ? vec3(0.0, 0.0, w * k * wind) : vec3(w * k * wind * 0.6, 0.0, w * k * wind * 0.4);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (wpos.y > cut_y) {
		discard;
	}
	ALBEDO = to_lin(COLOR.rgb);
	ROUGHNESS = 1.0;
}

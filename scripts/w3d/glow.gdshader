// Windows: dark glass by day, warm light at night.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
#include "res://scripts/w3d/common.gdshaderinc"

uniform float night = 0.0;
uniform float cut_y = 1000.0;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (wpos.y > cut_y) {
		discard;
	}
	float fl = 0.9 + 0.1 * sin(TIME * 7.0 + wpos.x * 13.0) * sin(TIME * 3.1 + wpos.z * 7.0);
	ALBEDO = mix(to_lin(COLOR.rgb), vec3(0.02), night);
	EMISSION = to_lin(vec3(1.0, 0.68, 0.3)) * night * 2.4 * fl;
	ROUGHNESS = 0.6;
}

// Buildings, props, characters: vertex-coloured flat shading, snow on upward faces,
// optional height cut (construction), optional tint.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
#include "res://scripts/w3d/common.gdshaderinc"

uniform float snow = 0.0;
uniform float cut_y = 1000.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform float night = 0.0;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	if (wpos.y > cut_y) {
		discard;
	}
	vec3 c = to_lin(COLOR.rgb);
	float sn = snow * smoothstep(0.35, 0.75, wnrm.y) * step(0.15, COLOR.a);
	float nz = vnoise(wpos.xz * 4.0) * 0.6 + vnoise(wpos.xz * 11.0) * 0.4;
	sn *= smoothstep(0.15, 0.45, nz + snow * 0.45 - 0.25);
	c = mix(c, to_lin(vec3(0.84, 0.87, 0.92)), clamp(sn, 0.0, 1.0));
	ALBEDO = c * to_lin(tint.rgb);
	ROUGHNESS = 1.0;
}

shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

// The bell of a drifter: clear in the middle, bright where one looks along its skin, with
// ribs running down from the crown and a frilled hem. It breathes as it swims.
#include "res://shaders/air.gdshaderinc"
uniform vec3 tint = vec3(0.8, 0.5, 1.2);
varying vec3 v_o;
varying float v_lit;

void vertex() {
	NORMAL = unit(NORMAL);
	v_o = VERTEX;
	float beat = sin(TIME * 2.2 + MODEL_MATRIX[3].x * 1.7 + MODEL_MATRIX[3].y);
	float low = smoothstep(0.24, 0.0, VERTEX.y);
	VERTEX.xz *= 1.0 + beat * 0.13 * low;
	VERTEX.y *= 1.0 - beat * 0.07;
	v_lit = cave_light(MODEL_MATRIX[3].xy);
}

void fragment() {
	float up = clamp(v_o.y / 0.27, 0.0, 1.0);
	float a = atan(v_o.z, v_o.x);
	float rib = pow(0.5 + 0.5 * cos(a * 16.0), 6.0) * smoothstep(1.0, 0.75, up);
	float skin = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 1.7);
	float hem = smoothstep(0.16, 0.0, up);
	vec3 hue = in_air(tint, 0.30);
	vec3 pale = mix(hue, cave_spark(), 0.5);
	ALBEDO = max(hue * (0.22 + 0.45 * up) + pale * (skin * 0.55 + rib * 0.16 + hem * 0.45) * (1.0 + 0.8 * v_lit), vec3(0.0));
	ALPHA = clamp(0.16 + 0.60 * skin + 0.14 * rib + 0.35 * hem, 0.0, 0.92);
}

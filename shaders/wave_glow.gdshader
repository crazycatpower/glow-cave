shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

// The wave itself, as dust in the air it lights in passing: a soft broken ring.
#include "res://shaders/air.gdshaderinc"
uniform vec4 wave = vec4(0.0);
varying vec3 v_wp;

float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_wp.xy;
	float d = distance(p, wave.xy) - wave.z;
	float front = exp(-d * d * (d > 0.0 ? 2.2 : 0.30));
	mat2 turn = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	vec2 s = p - wave.xy;
	float dust = noise(s * 0.7 + TIME * 0.2) * 0.5 + noise(turn * s * 1.7 - TIME * 0.3) * 0.3 + noise(turn * turn * s * 3.9) * 0.2;
	ALBEDO = cave_spark() * front * wave.w * (0.015 + 0.16 * dust * dust * dust) * smoothstep(0.3, 2.5, wave.z);
	// Never below black: the glow would make a flash of it.
	ALBEDO = max(ALBEDO, vec3(0.0));
}

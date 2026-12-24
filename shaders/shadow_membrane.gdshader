shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley, specular_schlick_ggx;

// Living shadow membrane: slow-breathing glossy obsidian-violet goo with pulsing veins.
#include "res://shaders/air.gdshaderinc"
uniform vec3 vein_color : source_color = vec3(0.68, 0.22, 1.15);
uniform vec3 deep_color : source_color = vec3(0.02, 0.012, 0.045);

varying vec3 v_world_pos;

float hash31(vec3 p) {
	vec3 q = fract(p * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float value3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash31(i), hash31(i + vec3(1, 0, 0)), f.x), mix(hash31(i + vec3(0, 1, 0)), hash31(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash31(i + vec3(0, 0, 1)), hash31(i + vec3(1, 0, 1)), f.x), mix(hash31(i + vec3(0, 1, 1)), hash31(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	NORMAL = unit(NORMAL);
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float undul = sin(TIME * 2.1 + wp.y * 2.4 + wp.x * 1.9) * 0.055;
	VERTEX += NORMAL * undul;
	v_world_pos = wp;
}

void fragment() {
	// Dark, wet strands. The light in them runs down inside, in threads that part and meet.
	vec3 p = v_world_pos;
	p.x += 0.30 * sin(p.y * 0.8 + TIME * 0.25) + 0.12 * sin(p.y * 2.1 - TIME * 0.4);
	float sink = TIME * 0.22;
	float body = value3(vec3(p.x * 2.1, p.y * 0.45 + sink, p.z * 1.3));
	float thread = abs(value3(vec3(p.x * 3.4 + body * 1.6, p.y * 0.62 + sink * 1.4, p.z * 1.6 + 5.0)) - 0.5);
	float vein = smoothstep(0.085, 0.0, thread) * smoothstep(0.28, 0.62, body);
	float drop = value3(vec3(p.x * 1.2, p.y * 0.55 + TIME * 0.75, 9.0));
	float glowing = smoothstep(0.45, 0.85, drop);
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float key = pow(clamp(dot(n, normalize(vec3(-0.45, 0.55, 0.70))), 0.0, 1.0), 3.0);
	float fresnel = pow(1.0 - clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0), 2.2);
	vec3 hue = in_air(vein_color, 0.30);
	ALBEDO = deep_color;
	ROUGHNESS = 0.32;
	SPECULAR = 0.3;
	EMISSION = hue * (0.012 + 0.030 * key + vein * (0.05 + 0.38 * glowing) + body * body * 0.022 + fresnel * 0.16)
		+ cave_air() * (fresnel * 0.10 + key * 0.04);
	ALPHA = 1.0;
	// Never below black: the glow would make a flash of it.
	ALBEDO = max(ALBEDO, vec3(0.0));
	EMISSION = max(EMISSION, vec3(0.0));
}

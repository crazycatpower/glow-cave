shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/air.gdshaderinc"
uniform sampler2D swell : hint_default_black, filter_linear, repeat_disable;  // height along x
uniform vec2 span = vec2(0.0, 1.0);  // where it begins, how wide it is
uniform vec4 shallow_color : source_color = vec4(0.18, 0.74, 0.82, 0.86);
uniform vec4 deep_color : source_color = vec4(0.03, 0.18, 0.28, 0.92);
uniform vec3 glow_color : source_color = vec3(0.42, 1.22, 1.32);

varying vec3 v_world_pos;
varying vec2 v_uv;
varying float v_swell;

float swell_at(float x) {
	return textureLod(swell, vec2((x - span.x) / span.y, 0.5), 0.0).r;
}

float hash21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float value2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x), mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

// A bright thread where the noise crosses its middle, soft on both sides.
float light_thread(vec2 p, float wide) {
	return exp(-pow((value2(p) - 0.5) / wide, 2.0));
}

void vertex() {
	v_uv = UV;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float wave = sin(wp.x * 2.0 + TIME * 2.1) * 0.036
		+ cos(wp.z * 2.7 - TIME * 1.7) * 0.022
		+ sin((wp.x + wp.z) * 3.8 - TIME * 2.8) * 0.012;
	v_swell = swell_at(wp.x);
	VERTEX.y += wave + v_swell * (1.0 - 0.09 * abs(wp.z));
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Wave-perturbed normal so surrounding crystals & lanterns glint across ripples.
	float nx = cos(v_world_pos.x * 2.4 + TIME * 2.1) * 0.08 + cos(v_world_pos.x * 4.6 - TIME * 2.8) * 0.05;
	float nz = -sin(v_world_pos.z * 2.9 - TIME * 1.7) * 0.08;
	float slope = (swell_at(v_world_pos.x + 0.15) - swell_at(v_world_pos.x - 0.15)) / 0.30;
	vec3 wn = normalize(vec3(-nx - slope, 1.0, -nz));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);

	float ndotv = clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 2.2);

	// Light on the water: long soft threads that drift, part and fade out again.
	vec2 q = v_world_pos.xz * vec2(0.55, 1.35);
	q += 0.30 * vec2(value2(q * 1.7 + TIME * 0.25), value2(q * 1.7 + 40.0 - TIME * 0.21));
	float gone = value2(q * vec2(0.6, 0.9) + vec2(TIME * 0.10, 9.0));
	float caustic = light_thread(q + vec2(TIME * 0.10, -TIME * 0.13), 0.07) * smoothstep(0.35, 0.75, gone)
		+ light_thread(q * 1.9 - vec2(TIME * 0.12, TIME * 0.10), 0.09) * smoothstep(0.65, 0.30, gone) * 0.55;

	// The crests of moving water catch the light.
	float ring_glow = clamp(abs(slope) * 0.9 + max(v_swell, 0.0) * 2.2, 0.0, 1.0);

	// Hug rock banks cleanly on X while feathering front/back Z edges smoothly.
	float edge_z = smoothstep(0.0, 0.20, v_uv.y) * smoothstep(1.0, 0.80, v_uv.y);
	float edge_x = smoothstep(0.0, 0.025, v_uv.x) * smoothstep(1.0, 0.975, v_uv.x);
	float mask = edge_z * edge_x;

	// Luminous meniscus foam line where the water laps against left/right rock walls & front lip.
	float bank_foam = (smoothstep(0.11, 0.015, v_uv.x) + smoothstep(0.89, 0.985, v_uv.x)) * edge_z;
	float lip_glint = smoothstep(0.32, 0.12, edge_z) * edge_z * 0.55;
	float shore = clamp(bank_foam * 0.85 + lip_glint, 0.0, 1.2);

	// Mostly it mirrors the air of the cave, darker toward the viewer, where one looks into it.
	vec3 air = cave_air();
	vec3 glint = mix(in_air(glow_color, 0.55), cave_spark(), 0.35);
	float away = smoothstep(1.0, 0.0, v_uv.y);
	ALBEDO = in_air(mix(deep_color.rgb, shallow_color.rgb, fresnel * 0.5 + caustic * 0.2), 0.35) * 0.6;
	ROUGHNESS = 0.10;
	SPECULAR = 0.6;
	EMISSION = (air * (0.22 + 0.42 * away + 0.35 * fresnel) + glint * (caustic * (0.12 + 0.16 * away) + shore * 0.30 + ring_glow * 0.50
		+ 0.30 * clamp(cave_light(v_world_pos.xy), 0.0, 1.5))) * mask;
	ALPHA = clamp(mix(deep_color.a, shallow_color.a, fresnel) * mask, 0.0, 1.0);
	// Never below black: the glow would make a flash of it.
	ALBEDO = max(ALBEDO, vec3(0.0));
	EMISSION = max(EMISSION, vec3(0.0));
}

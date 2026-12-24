shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Carved stone / old root for the stage relics (bud, gate, seal). The pattern lives in
// object space, so it stays put on parts that move.
// COLOR.r = glowing seam, COLOR.g = worn edge.
#include "res://shaders/air.gdshaderinc"
uniform vec3 stone_dark : source_color = vec3(0.10, 0.16, 0.22);
uniform vec3 stone_light : source_color = vec3(0.33, 0.45, 0.53);
uniform vec3 moss_color : source_color = vec3(0.13, 0.42, 0.33);
uniform vec3 glow_color : source_color = vec3(1.0, 0.76, 0.32);
uniform float glow = 0.6;
uniform float veins = 0.0;
uniform float moss = 0.7;
uniform float detail = 1.0;
uniform float grain_stretch = 1.0;

varying vec3 v_obj;
varying vec3 v_wn;
varying vec3 v_wp;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x),
			mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x),
			mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	return noise3(p) * 0.55 + noise3(p * 2.1 + 7.3) * 0.29 + noise3(p * 4.4 + 3.1) * 0.16;
}

void vertex() {
	NORMAL = unit(NORMAL);
	v_obj = VERTEX + vec3(20.0);
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wn = unit(MODEL_NORMAL_MATRIX * NORMAL);  // right for stretched roots too
}

void fragment() {
	vec4 tone = clamp(COLOR, 0.0, 1.0);  // at an edge they can overshoot
	vec3 p = v_obj * detail * vec3(1.0, 1.0 / grain_stretch, 1.0);
	float n = fbm(p * 2.2);
	float fine = fbm(p * 7.0);
	// Finer patterns get shallower relief, so small things stay as smooth as big ones.
	float px = length(fwidth(v_obj)) * detail;
	// Never thinner than a few pixels, or a crack breaks up into dots; fainter instead.
	float crack = (1.0 - smoothstep(0.0, 0.05 + 6.0 * px, abs(noise3(p * 2.6 + n) - 0.5))) / (1.0 + 30.0 * px);
	float h = (n * 0.65 * (1.0 - smoothstep(0.05, 0.16, px)) + fine * 0.35 * (1.0 - smoothstep(0.02, 0.07, px)) - crack * 0.16 * (1.0 - smoothstep(0.004, 0.02, px))) * 0.16 / max(detail, 1.0);

	vec3 dx = dFdx(v_wp);
	vec3 dy = dFdy(v_wp);
	vec3 r1 = cross(dy, v_wn);
	vec3 r2 = cross(v_wn, dx);
	float det = dot(dx, r1);
	vec3 wn = v_wn;
	if (abs(det) > 0.0000001) {
		vec3 g = (dFdx(h) * r1 + dFdy(h) * r2) / det;
		wn = unit(v_wn - g / max(1.0, length(g) * 0.7));
	}
	NORMAL = unit((VIEW_MATRIX * vec4(wn, 0.0)).xyz);

	vec3 col = mix(stone_dark, stone_light, clamp(n * 0.8 + fine * 0.35 - 0.1, 0.0, 1.0));
	col *= 1.0 - crack * 0.5;
	col = mix(col, stone_light * 1.35, tone.g * (0.35 + 0.65 * fine));
	float up = smoothstep(0.25, 0.8, wn.y + (n - 0.5) * 0.9) * moss;
	vec3 moss_c = mix(moss_color * 0.45, moss_color * 1.25, fine);
	col = mix(col, moss_c, up * 0.9);

	float vein = (1.0 - smoothstep(0.0, 0.028, abs(noise3(p * 1.7 + 11.0) - 0.5))) * veins;
	float seam = clamp(tone.r + vein, 0.0, 1.0) * (1.0 - up * 0.55);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	col = in_air(col, 0.32 + 0.45 * stage_biome.x);
	ALBEDO = mix(col, glow_color * 0.3, seam * 0.7);
	ROUGHNESS = mix(0.72, 0.94, up);
	SPECULAR = 0.35;
	EMISSION = glow_color * seam * glow
		+ cave_air() * rim * 0.34
		+ moss_c * up * 0.07;
	// Never below black: the glow would make a flash of it.
	ALBEDO = max(ALBEDO, vec3(0.0));
	EMISSION = max(EMISSION, vec3(0.0));
}

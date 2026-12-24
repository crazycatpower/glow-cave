shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// The slick "=" walls: flowstone, clear as wet glass, poured down in folds (see Flowstone).
// Water never stops running over it; the painted distance shines through the thin crowns.
#include "res://shaders/air.gdshaderinc"
#include "res://shaders/vista.gdshaderinc"
#include "res://shaders/outlook.gdshaderinc"
uniform vec3 glass_tint : source_color = vec3(0.30, 0.62, 0.78);

varying vec3 v_world_pos;
varying vec3 v_world_n;

float hash1(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash1(i), hash1(i + vec2(1.0, 0.0)), f.x), mix(hash1(i + vec2(0.0, 1.0)), hash1(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	NORMAL = unit(NORMAL);
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (MAIN_CAM_INV_VIEW_MATRIX[3].z > 12.0) {
		vec2 shift = (MAIN_CAM_INV_VIEW_MATRIX[3].xy - v_world_pos.xy) * (0.82 * v_world_pos.z / MAIN_CAM_INV_VIEW_MATRIX[3].z);
		VERTEX += (inverse(MODEL_MATRIX) * vec4(shift, 0.0, 0.0)).xyz;
	}
	v_world_n = unit(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec4 tone = clamp(COLOR, 0.0, 1.0);
	float crown = tone.r;
	float own = tone.g;
	float lip = tone.b;
	float open = tone.a;
	vec3 wn = unit(v_world_n);
	float flat_top = smoothstep(0.55, 0.95, wn.y);

	// The film of water: long runs sliding down, quicker on some folds than on others.
	vec2 q = vec2(UV.x, UV.y);
	float bent = q.x + 0.10 * sin(q.y * 0.9 + own * 6.0);
	float fall = TIME * (0.55 + 0.5 * own);
	float film = vnoise(vec2(bent * 5.5, (q.y + fall) * 0.55));
	float thread = vnoise(vec2(bent * 13.0 + 7.0, (q.y + fall * 1.7) * 0.42));
	float run = smoothstep(0.62, 0.86, thread) * smoothstep(0.35, 0.75, crown) * (1.0 - flat_top);
	float bead = smoothstep(0.80, 0.97, vnoise(vec2(bent * 9.0, (q.y + fall * 3.2) * 1.6))) * run;
	// Thin mineral bands from its slow growth.
	float band = 0.5 + 0.5 * sin(q.y * 7.0 + 2.4 * vnoise(q * vec2(0.8, 0.5)) + crown * 2.2);

	// The youngest pour: it ran over the rim and froze in tongues of different lengths.
	float below = UV2.x;
	float reach = (0.30 + 2.1 * own * own + stage_biome.x * (0.5 + 1.5 * (0.5 + 0.5 * sin(own * 9.0 + 1.0)))) * pow(crown, 0.55) + 0.10 * sin(q.x * 5.0);
	float pour = (1.0 - smoothstep(reach - 0.05, reach + 0.05, below)) * step(below, 50.0);
	float bulge = pour * smoothstep(reach - 0.42, reach - 0.06, below);  // thick at the tip
	float under = (1.0 - pour) * (1.0 - smoothstep(reach + 0.03, reach + 0.40, below)) * step(below, 50.0);

	vec3 air = cave_air();
	vec3 glass = mix(glass_tint, air * 1.25, 0.6);
	glass = mix(glass, vec3(0.95, 0.46, 0.09), 0.85 * stage_biome.x);  // clear amber
	vec3 pale = mix(glass, mix(vec3(0.75, 0.92, 1.0), vec3(1.0, 0.78, 0.42), stage_biome.x), 0.35);

	float lit_side = clamp(dot(wn, normalize(vec3(-0.62, 0.42, 0.66))), 0.0, 1.0);
	float ndotv = clamp(dot(unit(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - ndotv, 2.4);
	float thin = smoothstep(0.15, 1.0, crown);

	// Deep and dark in the creases, light gathering in the crowns.
	vec3 col = glass * (0.020 + 0.17 * lit_side * lit_side * (0.35 + 0.65 * thin)) * (0.45 + 0.85 * open);
	col *= 0.72 + 0.38 * film;
	col *= 0.90 + 0.14 * band * thin * (1.0 - stage_biome.x);
	col += glass * lip * thin * 0.10 * (0.4 + 0.6 * open);

	// What lies behind bends in the folds like in thick glass.
	vec2 bend = NORMAL.xy * vec2(-0.13, 0.09) + (vec2(film, thread) - 0.5) * vec2(0.020, 0.012) + (own - 0.5) * vec2(0.05, 0.02);
	vec3 behind = painting(clamp(outlook(SCREEN_UV + bend, CAMERA_POSITION_WORLD.xy), 0.02, 0.98), 1.0) * energy;
	float bright = dot(behind, vec3(0.3, 0.6, 0.1));
	vec3 same = glass / max(dot(glass, vec3(0.3, 0.6, 0.1)), 0.05) * mix(1.0, 0.8, stage_biome.x);
	behind = mix(behind, same * bright, 0.62 + 0.13 * max(stage_biome.x, moods.x) + 0.10 * biomes.w);
	behind *= (mix(0.75, 0.35, stage_biome.x) + 1.5 * bright) / (1.0 + 2.2 * bright * bright);
	float clear = thin * (0.45 + 0.55 * ndotv) * (0.28 + 0.72 * open);
	col = col * (1.0 - 0.35 * clear) + behind * mix(vec3(1.0), glass * 1.6, 0.35) * mix(0.52, 0.66, stage_biome.x) * clear;
	if (stage_biome.x > 0.01) {
		// In the amber wells it is resin: honey that holds the light, deep orange in the folds,
		// with bubbles caught in it. Nothing in it runs in straight fibres.
		float cloud = vnoise(q * vec2(0.55, 0.40) + 3.0) * 0.65 + vnoise(q * vec2(1.3, 0.9) + 11.0) * 0.35;
		float deep = clamp(thin * 0.75 + 0.45 * lit_side - 0.25 + 0.35 * (cloud - 0.5), 0.0, 1.0);
		vec3 honey = mix(vec3(0.060, 0.030, 0.030), vec3(0.40, 0.140, 0.018), smoothstep(-0.10, 0.80, deep));
		honey = mix(honey, vec3(0.86, 0.46, 0.10), smoothstep(0.60, 1.05, deep) * (0.25 + 0.65 * open));
		honey *= (0.18 + 0.40 * open) * (0.45 + 0.95 * cloud);
		honey = mix(honey, air * dot(honey, vec3(0.5, 0.6, 0.2)) * 2.2, 0.08);
		honey += behind * vec3(1.0, 0.56, 0.16) * 0.34 * clear;
		honey += cave_dusk() * (0.10 * (1.0 - thin) + 0.22 * rim) * (0.4 + 0.6 * open);  // the blue of the hall in its creases
		vec2 cell = q * vec2(2.1, 1.5) + bend * 9.0;
		vec2 id = floor(cell);
		vec2 off = vec2(hash1(id + 5.0), hash1(id + 17.0)) * 0.6 + 0.2;
		float size = 0.04 + 0.11 * pow(hash1(id + 31.0), 3.0);
		vec2 to = (cell - id - off) * vec2(1.0, 1.4);
		float r = length(to) / size;
		float here = step(0.55, hash1(id + 43.0)) * smoothstep(1.05, 0.9, r);
		float ball = here * (0.10 + 0.55 * smoothstep(0.55, 1.0, r) + 0.9 * smoothstep(0.45, 0.0, length(to / size - vec2(-0.35, 0.35))));
		honey += vec3(1.0, 0.72, 0.30) * ball * 0.42 * (0.35 + 0.65 * open);
		col = mix(col, honey, stage_biome.x);
	}

	// Light wanders about inside clear stone: its folds are deep blue-green, never black.
	float drift = vnoise(q * vec2(0.42, 0.28) + 5.0);
	col += glass * (1.0 - stage_biome.x) * (0.055 + 0.085 * drift * drift) * (0.30 + 0.70 * open) * (1.0 - 0.45 * thin);
	col *= 1.0 - 0.38 * under;
	col += pale * (0.050 * pour + 0.13 * bulge * (0.45 + 0.55 * lit_side)) * (0.35 + 0.65 * open);

	// Light on the wet skin: one soft highlight along each fold, and the runs glittering in it.
	float gleam = pow(clamp(dot(wn, normalize(vec3(-0.42, 0.20, 0.88))), 0.0, 1.0), 26.0) * thin;
	col += pale * gleam * (0.10 + 0.22 * mix(film, 0.9, stage_biome.x)) * (0.35 + 0.65 * open);
	col += pale * (run * 0.10 * (1.0 - 0.8 * stage_biome.x) + bead * 0.30) * (0.30 + 0.70 * open) * (0.4 + 0.6 * lit_side);
	col += pale * (rim * 0.07 * (0.35 + 0.65 * open) + flat_top * (0.17 + 0.10 * film));

	// A wave of light goes down with the water.
	float lit = cave_light(v_world_pos.xy);
	col += (glass * (0.10 + 0.30 * thin * film) + cave_spark() * (0.30 * run + 0.35 * bead + 0.16 * gleam + 0.10 * rim)) * lit;
	col = max(col, vec3(0.0));
	ALBEDO = col * 0.25;
	ROUGHNESS = 0.14;
	METALLIC = 0.0;
	SPECULAR = 0.12;
	EMISSION = col * 0.80;
}

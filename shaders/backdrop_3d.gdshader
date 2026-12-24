shader_type spatial;
render_mode unshaded, fog_disabled, cull_back;

// Painterly aerial-perspective shader for multi-layer background cavern architecture.
// Uses MODEL_NORMAL_MATRIX so tall non-uniformly scaled columns shade with silky accuracy.

#include "res://shaders/air.gdshaderinc"
uniform vec3 base_tint : source_color = vec3(0.048, 0.085, 0.132);
uniform vec3 fog_tint : source_color = vec3(0.115, 0.215, 0.305);
uniform vec3 ambient_tint : source_color = vec3(0.24, 0.38, 0.50);
uniform float layer_haze : hint_range(0.0, 1.0) = 0.45;
uniform float rim_strength : hint_range(0.0, 1.5) = 0.45;
uniform float sway_amount : hint_range(0.0, 1.0) = 0.0;
uniform float crag = 0.0;  // metres a silhouette wanders off its straight line
#include "res://shaders/vista.gdshaderinc"
#include "res://shaders/outlook.gdshaderinc"

varying vec3 v_world_pos;
varying vec3 v_world_n;
varying vec3 v_round_n;  // the normal before the mesh was stretched: tells how near the outline is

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
			mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y),
		f.z
	);
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (sway_amount > 0.001) {
		float drop = clamp(-VERTEX.y, 0.0, 1.0);
		wp.x += sin(TIME * 0.95 + wp.x * 0.35 + wp.z * 0.5) * 0.22 * drop * drop * sway_amount;
		VERTEX = (inverse(MODEL_MATRIX) * vec4(wp, 1.0)).xyz;
	}
	if (crag > 0.0) {
		float s = MODEL_MATRIX[3].x * 3.7 + MODEL_MATRIX[3].z;
		vec2 off = vec2(noise3(vec3(s, wp.y * 0.13, 1.0)), noise3(vec3(s, wp.y * 0.13, 9.0))) - 0.5;
		off += (vec2(noise3(vec3(s, wp.y * 0.42, NORMAL.x * 1.5)), noise3(vec3(s, wp.y * 0.42, 5.0 + NORMAL.z))) - 0.5) * 0.5;
		wp.xz += off * crag;
		VERTEX = (inverse(MODEL_MATRIX) * vec4(wp, 1.0)).xyz;
	}
	v_world_pos = wp;
	v_world_n = unit(MODEL_NORMAL_MATRIX * NORMAL);
	v_round_n = normalize(MODEL_MATRIX[0].xyz) * NORMAL.x + normalize(MODEL_MATRIX[1].xyz) * NORMAL.y + normalize(MODEL_MATRIX[2].xyz) * NORMAL.z;
}

void fragment() {
	// Subtle geological flutes & horizontal strata so distant columns read as carved stone.
	float n1 = noise3(v_world_pos * vec3(0.24, 0.11, 0.24));
	float n2 = noise3(v_world_pos * vec3(0.75, 0.32, 0.75));
	float strata = sin(v_world_pos.y * 0.72 + n1 * 3.4) * 0.5 + 0.5;
	float relief = n1 * 0.52 + n2 * 0.26 + strata * 0.22;

	// Directional sculptural shading from upper-left cavern light + soft silhouette rim.
	vec3 key_dir = normalize(vec3(-0.38, 0.52, 0.76));
	float ndotl = clamp(dot(v_world_n, key_dir) * 0.5 + 0.5, 0.0, 1.0);
	vec3 view_world = normalize((INV_VIEW_MATRIX * vec4(normalize(VIEW), 0.0)).xyz);
	float view_dot = clamp(dot(v_world_n, view_world), 0.0, 1.0);
	float rim = pow(1.0 - view_dot, 2.5) * (0.35 + 0.65 * ndotl);

	vec3 stone = base_tint * mix(0.72, 1.24, relief * 0.48 + ndotl * 0.52);
	stone += ambient_tint * (0.12 * ndotl + rim * rim_strength * 0.42);

	// Vertical vault gradient: deeper abyss shadow far below, misty vault glow mid-height.
	float h_band = smoothstep(-58.0, 18.0, v_world_pos.y) * (1.0 - 0.30 * smoothstep(52.0, 98.0, v_world_pos.y));
	vec3 hazed = mix(stone, fog_tint * (0.70 + 0.36 * h_band), layer_haze);

	// Subtle bioluminescent moss cap only on genuinely upward-facing arch crowns.
	float moss = smoothstep(0.62, 0.94, v_world_n.y) * smoothstep(0.42, 0.78, n2);
	hazed += mix(vec3(0.05, 0.20, 0.22), ambient_tint * 0.36, 0.4) * moss * (1.0 - layer_haze * 0.7);

	// The distant landscape spans one viewport plus a margin for camera travel.
	vec2 uv = outlook(SCREEN_UV, CAMERA_POSITION_WORLD.xy);
	uv = alive_at(uv, TIME);
	vec3 view_color = alive(painting(uv, 1.0), uv, TIME, 0.55);
	float shafts = pow(0.5 + 0.5 * sin(uv.x * 33.0 + uv.y * 8.5 + TIME * 0.29), 6.);
	float depth = 1.0 - 0.32 * smoothstep(0.32, 0.76, SCREEN_UV.y);
	vec3 art = view_color * (0.23 + 0.07 * shafts) * energy * depth + fog_tint * 0.44;
	if (moods.y > 0.01) {
		// Over the void a curtain of cold light hangs and slowly folds; it brightens as the cave wakes.
		vec3 aurora = vec3(0.0);
		for (int i = 0; i < 2; i++) {
			float k = float(i);
			float x = uv.x * (2.6 + 1.1 * k) + 0.35 * sin(uv.y * 3.0 + TIME * 0.11 + k * 2.0) + TIME * (0.013 - 0.022 * k);
			float hem = 0.50 - 0.13 * k + 0.24 * (noise3(vec3(x * 1.7, TIME * 0.05, 3.0 + k * 9.0)) - 0.5) * 2.0 + 0.030 * sin(x * 11.0 + TIME * 0.2);
			float above = hem - uv.y;
			float folds = 0.18 + 0.82 * pow(noise3(vec3(x * 17.0 + 0.6 * sin(x * 5.0), uv.y * 0.5, TIME * 0.13 + k * 5.0)), 1.6) * 1.5;
			float light = smoothstep(-0.015, 0.03, above) * exp(-max(above, 0.0) * (4.2 + 1.6 * k)) * folds * smoothstep(0.10, 0.55, noise3(vec3(x * 0.9 + 4.0, 0.0, TIME * 0.04 + k)));
			aurora += light * mix(vec3(0.16, 0.85, 0.80), vec3(0.62, 0.30, 1.0), clamp(above * 4.5 + 0.35 * k, 0.0, 1.0));
		}
		art += aurora * moods.y * (0.24 + 0.12 * max(cave_awake, 0.0));
	}
	float coverage = smoothstep(0.15,0.82,layer_haze);
	// Far stone has no hard outline: its edges melt into the painting behind it.
	float body = smoothstep(0.05, 0.85, abs(dot(normalize(v_round_n), view_world)));
	ALBEDO = mix(art, hazed * 0.63, 0.20 * (1.0 - coverage) * body);
	// Never below black: the glow would make a flash of it.
	ALBEDO = max(ALBEDO, vec3(0.0));
}

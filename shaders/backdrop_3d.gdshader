shader_type spatial;
render_mode unshaded, fog_disabled, cull_back;

// Painterly aerial-perspective shader for multi-layer background cavern architecture.
// Uses MODEL_NORMAL_MATRIX so tall non-uniformly scaled columns shade with silky accuracy.

uniform vec3 base_tint : source_color = vec3(0.048, 0.085, 0.132);
uniform vec3 fog_tint : source_color = vec3(0.115, 0.215, 0.305);
uniform vec3 ambient_tint : source_color = vec3(0.24, 0.38, 0.50);
uniform float layer_haze : hint_range(0.0, 1.0) = 0.45;
uniform float rim_strength : hint_range(0.0, 1.5) = 0.45;
uniform float sway_amount : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D vistas : source_color, filter_linear, repeat_disable;
uniform vec4 biomes = vec4(1., 0., 0., 0.);
uniform float energy = 1.0;

varying vec3 v_world_pos;
varying vec3 v_world_n;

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
	v_world_pos = wp;
	v_world_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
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
	vec2 pan = clamp((CAMERA_POSITION_WORLD.xy - vec2(60.,22.)) / vec2(184.,-78.), vec2(-1.), vec2(1.));
	vec2 uv = (SCREEN_UV - 0.5) * 0.416 + 0.25 + pan * 0.037;
	vec3 view_color = texture(vistas, uv).rgb * biomes.x
		+ texture(vistas, uv + vec2(0.5,0.)).rgb * biomes.y
		+ texture(vistas, uv + vec2(0.,0.5)).rgb * biomes.z
		+ texture(vistas, uv + vec2(0.5)).rgb * biomes.w;
	float shafts = pow(0.5 + 0.5 * sin(uv.x * 66.0 + uv.y * 17.0 + TIME * 0.29), 6.);
	float depth = 1.0 - 0.32 * smoothstep(0.32, 0.76, SCREEN_UV.y);
	vec3 art = view_color * (0.23 + 0.07 * shafts) * energy * depth + fog_tint * 0.44;
	float coverage = smoothstep(0.15,0.82,layer_haze);
	ALBEDO = mix(hazed * 0.63, art, 0.49 + 0.51 * coverage);
}

shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec3 player_pos = vec3(0.0, -100.0, 0.0);
uniform vec3 base_color : source_color = vec3(0.095, 0.28, 0.27);
uniform vec3 tip_color : source_color = vec3(0.24, 0.64, 0.56);
uniform vec3 glow_tip_color : source_color = vec3(0.46, 1.08, 0.94);

varying float v_tip;
varying float v_glow;
varying float v_tint;
varying vec3 v_world_root;

vec3 srgb(vec3 c) {
	return pow(c, vec3(2.2));
}

void vertex() {
	// UV.y = 1 at the root, 0 at the tip.
	v_tip = clamp(1.0 - UV.y, 0.0, 1.0);
	v_glow = COLOR.r;
	v_tint = COLOR.g;
	float bend = v_tip * v_tip;

	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	v_world_root = root;

	// Gentle rolling cave draft sway in world metres.
	vec3 disp = vec3(0.0);
	float gust = sin(TIME * 0.68 + root.x * 0.20 + root.y * 0.12) * 0.5 + 0.5;
	disp.x += sin(TIME * 1.85 + root.x * 1.15 + root.z * 1.8) * (0.036 + 0.052 * gust) * bend;
	disp.z += cos(TIME * 1.45 + root.x * 0.9 - root.z * 1.4) * 0.022 * bend;

	// Part softly around the slime as it crawls through.
	vec3 diff = root - (player_pos + vec3(0.0, 0.12, 0.0));
	diff.y *= 0.5;
	float dist = length(diff);
	float push = smoothstep(1.2, 0.2, dist) * bend;
	if (dist > 0.001) {
		vec3 dir = normalize(vec3(diff.x, 0.0, diff.z * 0.6) + vec3(0.0001, 0.0, 0.0));
		disp += dir * push * 0.36;
		disp.y -= push * 0.16;
	}
	VERTEX += inverse(mat3(MODEL_MATRIX)) * disp;
}

void fragment() {
	vec2 bp = v_world_root.xy;
	float m_amber = smoothstep(-122.0, -112.0, bp.x) * smoothstep(-66.0, -76.0, bp.x) * smoothstep(22.0, 30.0, bp.y) * smoothstep(92.0, 82.0, bp.y);
	float m_spire = smoothstep(30.0, 40.0, bp.y) * (1.0 - m_amber);
	float m_abyss = smoothstep(16.0, 24.0, bp.x) * smoothstep(144.0, 136.0, bp.x) * smoothstep(-4.0, -12.0, bp.y);
	float m_rail = smoothstep(138.0, 146.0, bp.x) * smoothstep(208.0, 200.0, bp.x) * smoothstep(-8.0, -16.0, bp.y);
	float m_fungal = smoothstep(56.0, 68.0, bp.x) * smoothstep(38.0, 30.0, bp.y) * (1.0 - m_abyss) * (1.0 - m_rail);
	float m_grotto = clamp(smoothstep(22.0, 12.0, bp.x) * smoothstep(24.0, -2.0, bp.y) + m_rail, 0.0, 1.0) * (1.0 - m_abyss);

	vec3 b_col = base_color;
	vec3 t_col = tip_color;
	vec3 g_col = glow_tip_color;
	b_col = mix(b_col, srgb(vec3(0.05, 0.24, 0.22)), m_grotto * 0.7);
	t_col = mix(t_col, srgb(vec3(0.12, 0.58, 0.46)), m_grotto * 0.7);
	b_col = mix(b_col, srgb(vec3(0.12, 0.30, 0.34)), m_spire);
	t_col = mix(t_col, srgb(vec3(0.50, 0.86, 0.80)), m_spire);
	g_col = mix(g_col, srgb(vec3(0.70, 1.15, 1.20)), m_spire);
	b_col = mix(b_col, srgb(vec3(0.16, 0.20, 0.42)), m_fungal);
	t_col = mix(t_col, srgb(vec3(0.52, 0.62, 0.95)), m_fungal);
	g_col = mix(g_col, srgb(vec3(0.78, 0.55, 1.20)), m_fungal);
	b_col = mix(b_col, srgb(vec3(0.26, 0.20, 0.07)), m_amber);
	t_col = mix(t_col, srgb(vec3(0.68, 0.54, 0.20)), m_amber);
	g_col = mix(g_col, srgb(vec3(1.15, 0.88, 0.35)), m_amber);
	b_col = mix(b_col, srgb(vec3(0.05, 0.10, 0.20)), m_abyss);
	t_col = mix(t_col, srgb(vec3(0.14, 0.34, 0.50)), m_abyss * 0.8);
	g_col = mix(g_col, srgb(vec3(0.30, 0.55, 1.0)), m_abyss);

	vec3 warm_tip = mix(srgb(vec3(0.28, 0.72, 0.48)), t_col * 1.2, max(max(m_fungal, m_spire), max(m_abyss, m_grotto)));
	vec3 varied_tip = mix(t_col, warm_tip, v_tint * 0.65);
	float grad = smoothstep(0.04, 0.90, v_tip);
	ALBEDO = mix(b_col, varied_tip, grad);
	ROUGHNESS = 0.54;
	BACKLIGHT = mix(varied_tip, g_col, v_glow * 0.5) * (0.38 + 0.62 * v_tip);
	float pulse = 0.88 + 0.12 * sin(TIME * 2.1 + v_tint * 6.28);
	EMISSION = mix(varied_tip * 0.11, g_col * 0.52 * pulse, v_glow) * v_tip * v_tip;
}


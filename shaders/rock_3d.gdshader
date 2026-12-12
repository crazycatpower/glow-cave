shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 rock_dark : source_color = vec3(0.062, 0.095, 0.145);
uniform vec3 rock_mid : source_color = vec3(0.165, 0.232, 0.315);
uniform vec3 rock_warm : source_color = vec3(0.165, 0.188, 0.245);
uniform vec3 moss_deep : source_color = vec3(0.085, 0.27, 0.26);
uniform vec3 moss_tint : source_color = vec3(0.125, 0.42, 0.38);
uniform vec3 moss_tip : source_color = vec3(0.21, 0.56, 0.48);
uniform vec3 rim_tint : source_color = vec3(0.28, 0.52, 0.70);

varying vec3 v_world_pos;
varying vec3 v_world_normal;

// Palette literals are authored in sRGB like the source_color uniforms.
vec3 srgb(vec3 c) {
	return pow(c, vec3(2.2));
}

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
		mix(mix(hash3(i + vec3(0, 0, 0)), hash3(i + vec3(1, 0, 0)), f.x),
			mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x),
			mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y),
		f.z
	);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise3(p);
		p = p * 2.03 + vec3(13.1, 7.7, 5.3);
		a *= 0.5;
	}
	return v;
}

// Ridged multifractal rock fracture pattern for chiseled cave facets.
float ridged(vec3 p) {
	float n1 = 1.0 - abs(noise3(p) * 2.0 - 1.0);
	float n2 = 1.0 - abs(noise3(p * 2.15 + vec3(7.3, 3.1, 11.7)) * 2.0 - 1.0);
	return n1 * n1 * 0.68 + n2 * n2 * 0.32;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Keep the apparent outline close to the z=0 collision plane. Without
	// this correction the thick foreground face can hide a narrow opening.
	if (CAMERA_POSITION_WORLD.z > 12.0) {
		vec2 shift = (CAMERA_POSITION_WORLD.xy - v_world_pos.xy) * (0.82 * v_world_pos.z / CAMERA_POSITION_WORLD.z);
		VERTEX += (inverse(MODEL_MATRIX) * vec4(shift, 0.0, 0.0)).xyz;
	}
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// Macro geological forms + diagonal sedimentary strata + chiseled fracture ridges.
	float macro = fbm(v_world_pos * 0.19);
	float n1 = fbm(v_world_pos * 0.55);
	float chip = ridged(v_world_pos * 0.62 + macro * 1.4);
	float strata_wave = sin(v_world_pos.y * 1.85 + v_world_pos.x * 0.30 + macro * 4.8 + n1 * 1.7) * 0.5 + 0.5;
	float strata = smoothstep(0.16, 0.86, strata_wave);
	float grain = fbm(v_world_pos * 2.1);
	// Crevice lines where strata folds & rock fractures meet.
	float crevice = max(
		smoothstep(0.24, 0.06, abs(strata_wave - 0.5)) * (0.45 + 0.55 * grain),
		smoothstep(0.84, 0.97, chip) * 0.65
	);
	float h = macro * 0.30 + n1 * 0.28 + chip * 0.20 + strata * 0.16 + grain * 0.08 - crevice * 0.16;

	// Screen-space procedural rock bump so lights carve authentic chiseled stone facets.
	vec3 dpdx = dFdx(v_world_pos);
	vec3 dpdy = dFdy(v_world_pos);
	float dhdx = dFdx(h);
	float dhdy = dFdy(h);
	vec3 r1 = cross(dpdy, v_world_normal);
	vec3 r2 = cross(v_world_normal, dpdx);
	float det = dot(dpdx, r1);
	vec3 world_n = v_world_normal;
	if (abs(det) > 0.00001) {
		vec3 surf_grad = sign(det) * (dhdx * r1 + dhdy * r2);
		world_n = normalize(v_world_normal - surf_grad * 0.68);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	// Painterly stone tone: dark crevices, rich twilight slate midtones, subtle warm mineral bands.
	float tone = clamp(macro * 0.42 + strata * 0.32 + chip * 0.18 + n1 * 0.22, 0.0, 1.0);

	// Smooth world-space biome masks (match expanded WorldZone bounds).
	vec2 bp = v_world_pos.xy;
	float m_amber = smoothstep(-122.0, -112.0, bp.x) * smoothstep(-66.0, -76.0, bp.x) * smoothstep(22.0, 30.0, bp.y) * smoothstep(92.0, 82.0, bp.y);
	float m_spire = smoothstep(30.0, 40.0, bp.y) * (1.0 - m_amber);
	float m_abyss = smoothstep(16.0, 24.0, bp.x) * smoothstep(144.0, 136.0, bp.x) * smoothstep(-4.0, -12.0, bp.y);
	float m_rail = smoothstep(138.0, 146.0, bp.x) * smoothstep(208.0, 200.0, bp.x) * smoothstep(-8.0, -16.0, bp.y);
	float m_fungal = smoothstep(56.0, 68.0, bp.x) * smoothstep(38.0, 30.0, bp.y) * (1.0 - m_abyss) * (1.0 - m_rail);
	float m_grotto = clamp(smoothstep(22.0, 12.0, bp.x) * smoothstep(24.0, -2.0, bp.y) + m_rail, 0.0, 1.0) * (1.0 - m_abyss);

	vec3 s_dark = rock_dark;
	vec3 s_mid = rock_mid;
	s_dark = mix(s_dark, srgb(vec3(0.040, 0.075, 0.115)), m_grotto * 0.75);
	s_mid = mix(s_mid, srgb(vec3(0.115, 0.185, 0.255)), m_grotto * 0.75);
	s_dark = mix(s_dark, srgb(vec3(0.075, 0.12, 0.185)), m_spire);
	s_mid = mix(s_mid, srgb(vec3(0.20, 0.30, 0.40)), m_spire);
	s_dark = mix(s_dark, srgb(vec3(0.125, 0.095, 0.205)), m_fungal);
	s_mid = mix(s_mid, srgb(vec3(0.285, 0.215, 0.415)), m_fungal);
	s_dark = mix(s_dark, srgb(vec3(0.145, 0.095, 0.055)), m_amber);
	s_mid = mix(s_mid, srgb(vec3(0.34, 0.23, 0.13)), m_amber);
	s_dark = mix(s_dark, srgb(vec3(0.032, 0.036, 0.068)), m_abyss);
	s_mid = mix(s_mid, srgb(vec3(0.095, 0.105, 0.175)), m_abyss);

	vec3 base = mix(s_dark, s_mid, tone);
	base = mix(base, rock_warm, smoothstep(0.55, 0.88, macro) * 0.38 * (1.0 - m_fungal - m_abyss));
	// Faint eerie indigo mineral seams in the abyss.
	base += vec3(0.05, 0.04, 0.16) * crevice * m_abyss * 0.6;
	base *= mix(1.0, 0.56, crevice * 0.78);

	// Subtle damp mineral seepage streaks on steep cave walls.
	float wallness = clamp(1.0 - abs(v_world_normal.y), 0.0, 1.0);
	float seep_noise = noise3(vec3(v_world_pos.x * 1.4, v_world_pos.y * 0.22, v_world_pos.z * 1.4) + n1 * 0.8);
	float seep = smoothstep(0.60, 0.86, seep_noise) * wallness;
	base *= mix(1.0, 0.82, seep * 0.55);

	// Damp mineral vein glint.
	float sheen = smoothstep(0.62, 0.88, n1 * 0.55 + grain * 0.45);
	base += vec3(0.025, 0.050, 0.075) * sheen;

	// Lush multi-toned moss & lichen carpet on upward-facing surfaces (with rich velvety shadows
	// so swaying grass blades blend seamlessly into the mossy turf instead of floating over bright cyan).
	float up = smoothstep(0.34, 0.82, world_n.y);
	float moss_patch = smoothstep(0.24, 0.78, n1 * 0.62 + grain * 0.38);
	float moss_tuft = smoothstep(0.35, 0.80, noise3(v_world_pos * 3.4));
	float moss_mask = up * mix(0.42, 0.94, moss_patch);
	vec3 m_deep = moss_deep;
	vec3 m_tint = moss_tint;
	vec3 m_tip = moss_tip;
	m_deep = mix(m_deep, srgb(vec3(0.04, 0.22, 0.20)), m_grotto * 0.7);
	m_tint = mix(m_tint, srgb(vec3(0.06, 0.36, 0.30)), m_grotto * 0.7);
	m_tip = mix(m_tip, srgb(vec3(0.12, 0.50, 0.40)), m_grotto * 0.7);
	m_deep = mix(m_deep, srgb(vec3(0.10, 0.26, 0.28)), m_spire);
	m_tint = mix(m_tint, srgb(vec3(0.15, 0.36, 0.42)), m_spire);
	m_tip = mix(m_tip, srgb(vec3(0.30, 0.58, 0.62)), m_spire);
	m_deep = mix(m_deep, srgb(vec3(0.10, 0.12, 0.30)), m_fungal);
	m_tint = mix(m_tint, srgb(vec3(0.18, 0.24, 0.44)), m_fungal);
	m_tip = mix(m_tip, srgb(vec3(0.46, 0.26, 0.68)), m_fungal);
	m_deep = mix(m_deep, srgb(vec3(0.22, 0.18, 0.06)), m_amber);
	m_tint = mix(m_tint, srgb(vec3(0.44, 0.36, 0.12)), m_amber);
	m_tip = mix(m_tip, srgb(vec3(0.72, 0.58, 0.22)), m_amber);
	m_deep = mix(m_deep, srgb(vec3(0.04, 0.08, 0.16)), m_abyss);
	m_tint = mix(m_tint, srgb(vec3(0.07, 0.14, 0.26)), m_abyss);
	m_tip = mix(m_tip, srgb(vec3(0.12, 0.22, 0.38)), m_abyss);
	vec3 moss_col = mix(m_deep, m_tint, moss_patch);
	moss_col = mix(moss_col, m_tip, moss_tuft * smoothstep(0.58, 0.96, world_n.y));
	// Tiny warm golden-olive lichen flecks for organic color richness.
	float lichen = smoothstep(0.76, 0.93, grain) * up;
	moss_col = mix(moss_col, vec3(0.24, 0.52, 0.36), lichen * 0.45);
	base = mix(base, moss_col, moss_mask);

	// Soft atmospheric rim light on silhouettes + gentle front-face sculptural lift.
	float ndotv = clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - ndotv, 2.3) * smoothstep(-0.2, 0.85, world_n.y);
	float rim_side = pow(1.0 - ndotv, 2.8) * (1.0 - smoothstep(-0.2, 0.85, world_n.y));
	float lip = smoothstep(0.50, 0.90, v_world_normal.y) * (1.0 - smoothstep(0.92, 0.995, v_world_normal.y) * 0.45);
	float front_lift = smoothstep(0.25, 0.92, abs(v_world_normal.z)) * (0.042 + 0.052 * tone) * (1.0 - crevice * 0.55);

	// Fungal mycelium veins on top ledges.
	float myc = smoothstep(0.62, 0.9, noise3(v_world_pos * 1.7 + 3.0)) * up * m_fungal;
	vec3 extra_emit = vec3(0.35, 0.22, 0.6) * myc * (0.10 + 0.08 * sin(TIME * 1.4 + v_world_pos.x));
	// Illuminated patches of lichen spill over the edge toward the camera.
	float turf = smoothstep(0.03, 0.52, v_world_normal.y + 0.48 * (grain - 0.5));
	vec3 tip = mix(vec3(0.12, 0.56, 0.31), vec3(0.08, 0.49, 0.58), m_grotto);
	tip = mix(tip, vec3(0.59, 0.25, 0.69), m_fungal);
	tip = mix(tip, vec3(0.80, 0.53, 0.20), m_spire);
	tip = mix(tip, vec3(0.24, 0.20, 0.61), m_abyss);
	extra_emit += tip * turf * (0.025 + 0.22 * moss_tuft * moss_patch);
	// Branching seams run across connected rock faces, broken by inclusions.
	float fault = abs(noise3(v_world_pos * vec3(0.42, 0.52, 0.34) + 0.42 * n1) - 0.5);
	float vein = 1.0 - smoothstep(0.002, 0.014 + fwidth(fault), fault);
	float fleck = smoothstep(0.59, 0.81, grain * 0.35 + chip * 0.65);
	extra_emit += tip * vein * fleck * (0.14 + 0.065 * sin(TIME * 0.87 + v_world_pos.x));

	// Spire quartz / mica micro-sparkles (view dependent).
	float spark_h = hash3(vec3(floor(v_world_pos.xy * 16.0), 1.0));
	vec2 sf = fract(v_world_pos.xy * 16.0) - 0.5;
	float spark = step(0.975, spark_h) * smoothstep(0.38, 0.0, length(sf))
		* (0.5 + 0.5 * sin(TIME * 2.5 + spark_h * 40.0)) * m_spire;
	extra_emit += vec3(0.55, 0.9, 1.0) * spark * 0.45;

	// Grotto: faint animated water-caustic reflection on undersides / walls near the lake.
	float near_water = smoothstep(2.0, -6.0, v_world_pos.y) * m_grotto;
	float cw = sin(v_world_pos.x * 2.3 + TIME * 1.3) * sin(v_world_pos.y * 3.1 - TIME * 1.1);
	float caust = smoothstep(0.35, 0.95, cw * 0.5 + 0.5) * smoothstep(0.3, -0.8, world_n.y) * near_water;
	extra_emit += vec3(0.20, 0.75, 0.85) * caust * 0.06;

	ALBEDO = base;
	ROUGHNESS = mix(0.86, 0.26, seep * 0.65 + sheen * 0.45 + moss_mask * 0.15) - 0.15 * m_grotto;
	METALLIC = 0.05;
	EMISSION = base * front_lift
		+ rim_tint * (rim * 0.26 + rim_side * 0.15)
		+ moss_col * lip * (0.07 + 0.06 * moss_tuft)
		+ extra_emit;
}


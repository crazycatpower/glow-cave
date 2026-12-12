shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Translucent glassy obsidian-aquamarine mineral wall ("=" slick surfaces).
// Smooth faceted ice-crystal sheen + natural clustered internal veins (no wireframe grid look).

uniform vec3 deep_tint : source_color = vec3(0.028, 0.078, 0.128);
uniform vec3 glass_tint : source_color = vec3(0.095, 0.29, 0.40);
uniform vec3 vein_glow : source_color = vec3(0.32, 0.88, 1.05);
uniform vec3 rim_glow : source_color = vec3(0.46, 0.94, 1.10);

varying vec3 v_world_pos;
varying vec3 v_world_n;

vec3 hash33(vec3 p) {
	p = vec3(
		dot(p, vec3(127.1, 311.7, 74.7)),
		dot(p, vec3(269.5, 183.3, 246.1)),
		dot(p, vec3(113.5, 271.9, 124.6))
	);
	return fract(sin(p) * 43758.5453123);
}

vec4 voronoi3(vec3 x) {
	vec3 n = floor(x);
	vec3 f = fract(x);
	float md = 8.0;
	float md2 = 8.0;
	vec2 id = vec2(0.0);
	for (int k = -1; k <= 1; k++) {
		for (int j = -1; j <= 1; j++) {
			for (int i = -1; i <= 1; i++) {
				vec3 g = vec3(float(i), float(j), float(k));
				vec3 o = hash33(n + g);
				vec3 r = g + (0.15 + 0.70 * o) - f;
				float d = dot(r, r);
				if (d < md) {
					md2 = md;
					md = d;
					id = o.xy;
				} else if (d < md2) {
					md2 = d;
				}
			}
		}
	}
	return vec4(id, sqrt(md), sqrt(md2) - sqrt(md));
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (CAMERA_POSITION_WORLD.z > 12.0) {
		vec2 shift = (CAMERA_POSITION_WORLD.xy - v_world_pos.xy) * (0.82 * v_world_pos.z / CAMERA_POSITION_WORLD.z);
		VERTEX += (inverse(MODEL_MATRIX) * vec4(shift, 0.0, 0.0)).xyz;
	}
	v_world_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	// Broad crystalline mineral cleavage planes (subtle faceted tone & normal tilt, no grid lines!).
	vec3 warped = v_world_pos * vec3(0.52, 0.34, 0.52) + vec3(sin(v_world_pos.y * 0.45) * 0.35, 0.0, 0.0);
	vec4 v_outer = voronoi3(warped);
	vec3 facet_tilt = vec3((v_outer.x - 0.5) * 0.24, (v_outer.y - 0.5) * 0.16, 0.0);
	vec3 world_n = normalize(v_world_n + facet_tilt);
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	// Parallax-shifted deep crystal interior with natural diagonal vein clusters.
	vec3 view_world = normalize((INV_VIEW_MATRIX * vec4(normalize(VIEW), 0.0)).xyz);
	vec3 inner_pos = v_world_pos - view_world * 0.48;
	vec4 v_inner = voronoi3(inner_pos * vec3(0.85, 0.48, 0.85) + vec3(4.1, 2.3, 1.7));

	// Cluster mask so veins appear in organic mineral pockets instead of uniform chicken-wire!
	float pocket = sin(v_world_pos.y * 0.55 + v_world_pos.x * 0.42 + v_outer.y * 3.1) * 0.5 + 0.5;
	float pocket_mask = smoothstep(0.28, 0.82, pocket);
	float inner_vein = smoothstep(0.085, 0.010, v_inner.w) * pocket_mask;
	float bevel_glint = smoothstep(0.045, 0.006, v_outer.w) * (0.25 + 0.55 * pocket_mask);
	float facet_shade = 0.25 + 0.75 * v_outer.x;

	// Vertical wet-ice glaze streaks so players immediately read "slick glassy crystal".
	float glaze_wave = sin(v_world_pos.x * 4.8 + sin(v_world_pos.y * 0.9) * 0.7) * 0.5 + 0.5;
	float glaze_wave2 = cos(v_world_pos.x * 9.5 - v_world_pos.y * 0.35) * 0.5 + 0.5;
	float wet_glaze = smoothstep(0.55, 0.95, glaze_wave * 0.65 + glaze_wave2 * 0.35);

	vec3 col = mix(deep_tint, glass_tint, facet_shade * 0.62 + wet_glaze * 0.34);
	col += vein_glow * inner_vein * 0.14;

	float ndotv = clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 2.4);
	float shimmer = 0.88 + 0.12 * sin(TIME * 1.6 + v_world_pos.y * 1.1 + v_outer.x * 6.28);

	ALBEDO = col;
	ROUGHNESS = mix(0.12, 0.035, wet_glaze);
	METALLIC = 0.28;
	SPECULAR = 0.92;
	CLEARCOAT = 0.95;
	CLEARCOAT_ROUGHNESS = 0.05;
	EMISSION = vein_glow * (inner_vein * 0.24 + bevel_glint * 0.10) * shimmer
		+ rim_glow * (fresnel * 0.34 + wet_glaze * 0.08);
}

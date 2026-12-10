shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley, specular_schlick_ggx;

// Living shadow membrane: slow-breathing glossy obsidian-violet goo with pulsing veins.
uniform vec3 vein_color : source_color = vec3(0.68, 0.22, 1.15);
uniform vec3 deep_color : source_color = vec3(0.02, 0.012, 0.045);

varying vec3 v_world_pos;

vec3 hash33(vec3 p) {
	p = vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)), dot(p, vec3(113.5, 271.9, 124.6)));
	return fract(sin(p) * 43758.5453123);
}

float vor_edge(vec3 x) {
	vec3 n = floor(x);
	vec3 f = fract(x);
	float md = 8.0;
	float md2 = 8.0;
	for (int k = -1; k <= 1; k++) {
		for (int j = -1; j <= 1; j++) {
			for (int i = -1; i <= 1; i++) {
				vec3 g = vec3(float(i), float(j), float(k));
				vec3 o = hash33(n + g);
				vec3 r = g + (0.2 + 0.6 * o) - f;
				float d = dot(r, r);
				if (d < md) {
					md2 = md;
					md = d;
				} else if (d < md2) {
					md2 = d;
				}
			}
		}
	}
	return sqrt(md2) - sqrt(md);
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float undul = sin(TIME * 2.1 + wp.y * 2.4 + wp.x * 1.9) * 0.055;
	VERTEX += NORMAL * undul;
	v_world_pos = wp;
}

void fragment() {
	float edge = vor_edge(v_world_pos * 1.3 + vec3(0.0, TIME * 0.12, 0.0));
	float vein = smoothstep(0.14, 0.01, edge);
	float pulse = 0.6 + 0.4 * sin(TIME * 2.3 + v_world_pos.y * 1.7);
	float ndotv = clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 2.4);
	ALBEDO = deep_color;
	ROUGHNESS = 0.12;
	METALLIC = 0.15;
	CLEARCOAT = 0.85;
	CLEARCOAT_ROUGHNESS = 0.08;
	EMISSION = vein_color * (vein * 0.55 * pulse + fresnel * 0.35);
	ALPHA = 1.0;
}

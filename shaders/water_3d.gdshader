shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform float ripple_x = 0.0;
uniform float ripple_age = 100.0;
uniform vec4 shallow_color : source_color = vec4(0.18, 0.74, 0.82, 0.86);
uniform vec4 deep_color : source_color = vec4(0.03, 0.18, 0.28, 0.92);
uniform vec3 glow_color : source_color = vec3(0.42, 1.22, 1.32);

varying vec3 v_world_pos;
varying vec2 v_uv;

vec2 hash22(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

// Crisp animated Voronoi water caustics.
float caustic_cell(vec2 uv, float t) {
	vec2 n = floor(uv);
	vec2 f = fract(uv);
	float md = 8.0;
	float md2 = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = hash22(n + g);
			o = 0.5 + 0.42 * sin(t + 6.2831 * o);
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < md) {
				md2 = md;
				md = d;
			} else if (d < md2) {
				md2 = d;
			}
		}
	}
	return smoothstep(0.18, 0.0, sqrt(md2) - sqrt(md));
}

void vertex() {
	v_uv = UV;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float wave = sin(wp.x * 2.0 + TIME * 2.1) * 0.036
		+ cos(wp.z * 2.7 - TIME * 1.7) * 0.022
		+ sin((wp.x + wp.z) * 3.8 - TIME * 2.8) * 0.012;
	float d = abs(wp.x - ripple_x);
	float ring = sin((d - ripple_age * 5.5) * 4.5) * exp(-d * 0.35) * exp(-ripple_age * 1.1) * 0.14;
	VERTEX.y += wave + ring;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Wave-perturbed normal so surrounding crystals & lanterns glint across ripples.
	float nx = cos(v_world_pos.x * 2.4 + TIME * 2.1) * 0.08 + cos(v_world_pos.x * 4.6 - TIME * 2.8) * 0.05;
	float nz = -sin(v_world_pos.z * 2.9 - TIME * 1.7) * 0.08;
	vec3 wn = normalize(vec3(-nx, 1.0, -nz));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);

	float ndotv = clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 2.2);

	// Dual-scale Voronoi caustic network + gentle surface shimmer.
	float c1 = caustic_cell(v_world_pos.xz * 0.68 + vec2(TIME * 0.12, -TIME * 0.08), TIME * 1.35);
	float c2 = caustic_cell(v_world_pos.xz * 1.15 - vec2(TIME * 0.09, TIME * 0.14), TIME * 1.75);
	float caustic = clamp(c1 * 0.65 + c2 * 0.55, 0.0, 1.0);

	float d = abs(v_world_pos.x - ripple_x);
	float ring_glow = smoothstep(0.45, 0.0, abs(d - ripple_age * 5.5)) * exp(-ripple_age * 0.85);

	// Hug rock banks cleanly on X while feathering front/back Z edges smoothly.
	float edge_z = smoothstep(0.0, 0.20, v_uv.y) * smoothstep(1.0, 0.80, v_uv.y);
	float edge_x = smoothstep(0.0, 0.025, v_uv.x) * smoothstep(1.0, 0.975, v_uv.x);
	float mask = edge_z * edge_x;

	// Luminous meniscus foam line where the water laps against left/right rock walls & front lip.
	float bank_foam = (smoothstep(0.11, 0.015, v_uv.x) + smoothstep(0.89, 0.985, v_uv.x)) * edge_z;
	float lip_glint = smoothstep(0.32, 0.12, edge_z) * edge_z * 0.55;
	float shore = clamp(bank_foam * 0.85 + lip_glint, 0.0, 1.2);

	ALBEDO = mix(deep_color.rgb, shallow_color.rgb, clamp(fresnel * 0.55 + caustic * 0.45, 0.0, 1.0));
	ROUGHNESS = 0.04;
	SPECULAR = 0.96;
	EMISSION = glow_color * (0.08 + caustic * 0.28 + fresnel * 0.24 + shore * 0.42 + ring_glow * 0.80) * mask;
	ALPHA = clamp(mix(deep_color.a, shallow_color.a, fresnel) * mask, 0.0, 1.0);
}

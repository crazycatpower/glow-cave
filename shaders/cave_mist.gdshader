shader_type spatial;
render_mode unshaded, fog_disabled, blend_mix, depth_draw_never, cull_disabled;

// Slow-drifting low-lying cave mist ribbon (purely decorative).
uniform vec4 mist_color : source_color = vec4(0.22, 0.56, 0.68, 0.22);
uniform float scroll_speed = 0.045;
uniform float noise_scale = 2.6;
uniform float seed_offset = 0.0;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm2(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		v += a * vnoise(p);
		p = p * 2.04 + vec2(7.3, 3.1);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 uv = UV * vec2(noise_scale * 2.0, noise_scale) + vec2(seed_offset, seed_offset * 0.37);
	float n1 = fbm2(uv + vec2(TIME * scroll_speed, 0.0));
	float n2 = fbm2(uv * 1.7 + vec2(-TIME * scroll_speed * 1.4, TIME * scroll_speed * 0.3) + 11.0);
	float cloud = smoothstep(0.25, 0.85, n1 * 0.7 + n2 * 0.4);
	float feather = smoothstep(0.0, 0.25, UV.x) * smoothstep(1.0, 0.75, UV.x)
		* smoothstep(0.0, 0.35, UV.y) * smoothstep(1.0, 0.65, UV.y);
	float ndotv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float view_fade = smoothstep(0.05, 0.4, ndotv);
	ALBEDO = mist_color.rgb;
	ALPHA = clamp(cloud * feather * view_fade * mist_color.a, 0.0, 1.0);
}


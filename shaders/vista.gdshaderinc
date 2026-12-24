// The four paintings of the cave on one sheet, and two moods of the last one.
uniform sampler2D vistas : source_color, filter_linear, repeat_disable;
uniform vec4 biomes = vec4(1., 0., 0., 0.);  // forest, drowned halls, fungus wood, star spires
uniform vec2 moods = vec2(0.);  // the star spires seen from the amber wells, from the abyss

// Part of one painting (0..1 across it), slightly out of focus like the far distance
// behind a sharp stage. `at` keeps the sample inside its own quarter of the sheet.
vec3 view_of(vec2 corner, vec2 at, float soft) {
	at = clamp(at, vec2(0.004 + 0.008 * soft), vec2(0.996 - 0.008 * soft));
	vec2 d = vec2(0.0007, 0.0012) * soft;
	vec2 uv = corner + at * 0.5;
	if (soft > 1.5) {  // a wide blur needs more looks, turned a golden angle each
		vec3 sum = vec3(0.0);
		for (int i = 0; i < 20; i++) {
			float a = float(i) * 2.39996;
			sum += texture(vistas, uv + d * vec2(cos(a), sin(a)) * sqrt((float(i) + 0.5) / 20.0) * 1.3).rgb;
		}
		return sum / 20.0;
	}
	vec3 c = texture(vistas, uv).rgb * 0.28;
	c += (texture(vistas, uv + d * vec2(1.0, 0.4)).rgb + texture(vistas, uv - d * vec2(1.0, 0.4)).rgb
		+ texture(vistas, uv + d * vec2(-0.4, 1.0)).rgb + texture(vistas, uv - d * vec2(-0.4, 1.0)).rgb) * 0.18;
	return c;
}

vec3 painting(vec2 uv, float soft) {
	vec3 view_color = vec3(0.0);
	if (biomes.x > 0.002) { view_color += view_of(vec2(0.0), uv, soft) * biomes.x; }
	if (biomes.y > 0.002) { view_color += view_of(vec2(0.5, 0.0), uv, soft) * biomes.y; }
	if (biomes.z > 0.002) { view_color += view_of(vec2(0.0, 0.5), uv, soft) * biomes.z; }
	if (biomes.w > 0.002) { view_color += view_of(vec2(0.5), uv, soft) * biomes.w; }
	// The same painting from elsewhere: mirrored and closer to the hall of gold for the
	// amber wells, low among the cloud-filled bridges for the abyss.
	if (moods.x > 0.002) {
		vec3 c = view_of(vec2(0.5), vec2(0.62 - uv.x * 0.62, 0.02 + uv.y * 0.66), soft);
		float l = dot(c, vec3(0.3, 0.6, 0.1));
		// Gold where the light falls, the blue of the deep cave everywhere else.
		float sunlit = smoothstep(0.05, 0.34, l + 0.35 * (c.r - c.b));
		view_color += mix(c, l * mix(vec3(0.50, 0.92, 1.42), vec3(1.55, 1.03, 0.46), sunlit), 0.72) * moods.x;
	}
	if (moods.y > 0.002) {
		vec3 c = view_of(vec2(0.5), vec2(1.0 - uv.x * 0.72, 0.30 + uv.y * 0.70), soft);
		float l = dot(c, vec3(0.3, 0.6, 0.1));
		view_color += mix(c, l * vec3(0.72, 0.80, 1.75), 0.72) * moods.y;
	}
	return view_color;
}

float vista_hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float vista_noise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(vista_hash(i), vista_hash(i + vec2(1.0, 0.0)), f.x),
		mix(vista_hash(i + vec2(0.0, 1.0)), vista_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Seen through water the drowned halls never hold quite still, and their fish seem to swim.
vec2 alive_at(vec2 uv, float t) {
	return uv + vec2(sin(uv.y * 38.0 + t * 0.9) + 0.6 * sin(uv.y * 91.0 - t * 1.3), cos(uv.x * 27.0 + t * 0.7)) * vec2(0.0011, 0.0013) * biomes.y;
}

// The painting lives: lamps and glowing caps breathe, falling water runs.
vec3 alive(vec3 c, vec2 uv, float t, float run) {
	float most = max(c.r, max(c.g, c.b));
	float least = min(c.r, min(c.g, c.b));
	float ember = smoothstep(0.04, 0.30, c.r - max(c.b, c.g * 0.75)) + smoothstep(0.25, 0.7, c.r) * biomes.z * 0.6;
	float own = vista_noise(uv * 5.0);
	c *= 1.0 + ember * (0.20 * sin(t * 0.9 + own * 7.0) + 0.10 * sin(t * 3.7 + own * 11.0));
	float falls = smoothstep(0.30, 0.62, most) * smoothstep(0.26 + 0.24 * biomes.x, 0.52 + 0.20 * biomes.x, least / max(most, 0.01)) * (biomes.x + 0.5 * biomes.y) * smoothstep(0.10, 0.25, uv.y);
	return c * (1.0 + falls * run * (vista_noise(vec2(uv.x * 260.0, uv.y * 26.0 - t * 2.6)) - 0.5));
}

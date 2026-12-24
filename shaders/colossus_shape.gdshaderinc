// The giant (see colossus.gdshader), in metres, nose toward +x, 54 m to the root of its
// tail. `air`: the light it swims in. `lamps`: how much of its row burns, from the head
// back. `shut`: 1 when its eye is closed. Returns its colour and how much of it is there.

float skin_hash2(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float skin_hash(float x) {
	return skin_hash2(vec2(x, 4.0));
}

float skin_noise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(skin_hash2(i), skin_hash2(i + vec2(1.0, 0.0)), f.x),
		mix(skin_hash2(i + vec2(0.0, 1.0)), skin_hash2(i + vec2(1.0, 1.0)), f.x), f.y);
}

float skin_line(float d, float w) {
	return exp(-d * d / (w * w));
}

float hump(float u, float peak, float power) {
	return pow(max(sin(PI * pow(clamp(u, 0.0, 1.0), peak)), 0.0), power);
}

// A long tapering limb from `a`, bending as it goes; x: coverage, y: how far along it.
vec2 limb(vec2 p, vec2 a, float angle, float len, float wide, float bend) {
	vec2 q = p - a;
	float along = q.x * cos(angle) + q.y * sin(angle);
	float across = -q.x * sin(angle) + q.y * cos(angle);
	float k = clamp(along / len, 0.0, 1.0);
	across -= bend * k * k;
	float w = wide * pow(max(sin(PI * pow(k, 0.55)), 0.0), 0.75) + 0.02;
	return vec2(smoothstep(w, w - 0.55 - 0.1 * wide, abs(across)) * step(0.0, along) * step(along, len), k);
}

vec4 giant(vec2 p, float t, vec3 air, float lamps, float shut) {
	float x = 30.0 - p.x;                    // 0 at the nose, 54 at the root of the tail
	float u = x / 54.0;
	float sway = sin(x * 0.075 - t * 0.62);
	float y = p.y - sway * mix(0.25, 3.0, u * u) - 1.0;
	float top = 4.0 * hump(u, 0.52, 0.80) + 0.20 + 0.55 * skin_line(x - 7.5, 3.6) - 0.45 * skin_line(x - 13.5, 3.0);
	float low = 4.6 * hump(u, 0.40, 0.80) + 0.15 + 0.70 * skin_line(x - 11.0, 5.5);
	low *= 1.0 - 0.42 * smoothstep(0.30, 0.72, u) * smoothstep(1.02, 0.86, u);  // drawn in behind the ribs
	low += (0.16 * sin(x * 0.62 + 0.8) + 0.45 * skin_line(x - 37.0, 2.6)) * smoothstep(0.34, 0.5, u) * smoothstep(1.0, 0.85, u);
	// A muzzle worn round, the lower jaw a little behind the upper.
	float snout = 1.0 - clamp((x + 0.05) / 3.2, 0.0, 1.0);
	top *= 0.04 + 0.96 * pow(max(1.0 - snout * snout, 0.0), 0.30);
	float chin = 1.0 - clamp((x - 0.15) / 3.6, 0.0, 1.0);
	low *= 0.04 + 0.96 * pow(max(1.0 - chin * chin, 0.0), 0.36);
	float d = y > 0.0 ? y / top : -y / low;
	float within = smoothstep(-0.1, 0.6, x) * step(x, 56.0);
	float body = within * smoothstep(1.03, y > 0.0 ? 0.93 : mix(0.86, 0.30, smoothstep(0.30, 0.6, u)), d);  // behind the ribs the belly fades into the mist

	// Fins: a great wing that beats once in a long while, a small one behind, the flukes.
	float beat = sin(t * 0.52);
	vec2 wing = limb(vec2(-p.x, p.y - sway * 0.4), vec2(-14.0, -1.6), -0.62 - 0.30 * beat, 22.0, 3.0, 5.0 + 2.4 * beat);
	vec2 rear = limb(vec2(-p.x, p.y), vec2(8.0, -1.2 + sway * 1.2), -0.75 - 0.2 * sin(t * 0.52 - 1.2), 10.0, 1.4, 2.2);
	float root = -24.0;
	float at = sin(54.0 * 0.075 - t * 0.62) * 3.0 + 1.0;
	float flick = 0.25 * sin(t * 0.62 - 4.6);
	vec2 up_fluke = limb(vec2(-p.x, p.y), vec2(-root - 1.0, at), 0.50 + flick, 15.0, 1.9, 2.2);
	vec2 low_fluke = limb(vec2(-p.x, p.y), vec2(-root - 1.0, at), -0.42 + flick, 13.0, 1.7, -2.0);
	// Two long feelers stream back from the chin.
	float feel = 0.0;
	for (int i = 0; i < 2; i++) {
		float k = float(i);
		float s = x - 3.0 - k * 1.2;
		float fall = -low * 0.55 - s * (0.20 + 0.10 * k) + 0.012 * s * s + 0.9 * sin(s * 0.33 - t * 0.9 + k * 1.7) * smoothstep(0.0, 9.0, s);
		feel = max(feel, smoothstep(0.30, 0.05, abs(y - fall) / (1.0 + 0.6 * (1.0 - clamp(s / 18.0, 0.0, 1.0)))) * step(0.0, s) * smoothstep(19.0, 14.0, s));
	}
	// Weed has grown along its back and streams behind it.
	float mane = 0.0;
	for (int i = 0; i < 3; i++) {
		float k = float(i);
		float over = y - top * 0.96;
		float lean = x - over * (1.1 + 0.25 * sin(t * 0.8 + k * 2.0 + x * 0.2)) + k * 0.7;
		float id = floor(lean / 1.15);
		float tall = (0.7 + 2.3 * skin_hash(id + k * 31.0)) * hump((id * 1.15 - 8.0) / 42.0, 0.8, 0.6);
		float thin = 0.30 * (1.0 - clamp(over / max(tall, 0.05), 0.0, 1.0));
		float off = lean - (id + 0.5) * 1.15 + 0.16 * sin(over * 2.2 - t * 1.5 + id);
		mane = max(mane, smoothstep(thin, thin * 0.4, abs(off)) * step(0.0, over + 0.2) * step(over, tall) * step(0.15, tall));
	}
	mane *= within;

	float fins = max(max(wing.x, rear.x), max(up_fluke.x, low_fluke.x) * 0.95);
	float cover = max(max(body, fins * 0.92), max(mane * 0.70, feel * 0.7));

	vec3 hue = air / max(air.r, max(air.g, air.b));
	// Darkness with the mist in it; paler toward the belly, where the haze stands.
	float skin = skin_noise(vec2(x * 0.55, y * 0.9)) * 0.6 + skin_noise(vec2(x * 1.7 + 9.0, y * 2.3)) * 0.4;
	vec3 col = air * (0.040 + 0.050 * smoothstep(3.0, -7.0, y)) * (0.70 + 0.60 * skin);
	// Pale old scars and spots, thickest on the brow.
	col += air * 0.10 * smoothstep(0.52, 0.85, 0.6 * skin_noise(vec2(x * 0.9 + y * 0.6, y * 1.1 - x * 0.4 + 40.0)) + 0.4 * skin_noise(vec2(x * 2.3 - y, y * 2.5 + x * 0.9))) * smoothstep(0.75, 0.0, u) * smoothstep(-1.5, 2.5, y) * body;
	// The cave's light lies along the back and the leading edge of the wing.
	float back = body * smoothstep(0.62, 0.99, d) * step(0.0, y);
	float shade = 0.75 + 0.25 * sin(x * 0.9 + 2.0 * sin(y * 0.6));
	col += air * back * (0.40 + 0.25 * skin) * shade;
	col += air * 0.12 * pow(wing.y, 3.0) * wing.x * (0.8 + 0.4 * skin) + air * 0.07 * max(up_fluke.x * up_fluke.y, low_fluke.x * low_fluke.y);
	col *= 1.0 - 0.45 * fins * (1.0 - body) * (1.0 - 0.6 * wing.y);
	// Throat grooves.
	float groove = skin_line(fract(d * 5.0 + 0.1) - 0.5, 0.12) * step(y, -0.6) * smoothstep(0.42, 0.28, u) * smoothstep(0.04, 0.10, u) * body;
	col *= 1.0 - 0.30 * groove;
	col += air * 0.05 * skin_line(fract(d * 5.0 + 0.32) - 0.5, 0.14) * step(y, -0.6) * smoothstep(0.42, 0.28, u) * smoothstep(0.04, 0.10, u) * body;

	// A long mouth, turned up a little at its corner.
	float lip = y + 1.55 - 0.05 * x + 0.55 * smoothstep(3.0, 9.0, x) - 1.5 * smoothstep(8.0, 11.5, x);
	float mouth = smoothstep(0.2, 1.2, x) * smoothstep(11.4, 9.5, x) * body;
	col *= 1.0 - 0.75 * skin_line(lip, 0.13) * mouth;
	col += air * 0.16 * skin_line(lip + 0.30, 0.16) * mouth;

	// The lamps: one to every two metres, the light wandering down them like breath.
	float row = -0.10 * low * (1.0 - 0.4 * u);
	for (int i = -1; i <= 1; i++) {
		float cell = floor(x / 2.0) + float(i);
		float cx = (cell + 0.5) * 2.0;
		vec2 q = vec2(x - cx, y - row - 0.25 * (skin_hash(cell + 3.0) - 0.5));
		float r = length(q * vec2(1.0, 1.25));
		float burn = smoothstep(0.02, -0.02, cx / 54.0 - 0.24 - 0.76 * lamps);
		float on = step(8.9, cx) * step(cx, 52.0);
		float glow = 0.62 + 0.38 * sin(t * 1.1 - cx * 0.22);
		float size = 0.32 * (1.0 - 0.45 * u) * (0.8 + 0.4 * skin_hash(cell + 7.0));
		float lamp = skin_line(r, size) * 1.5 + skin_line(r, size * 2.8) * 0.28;
		col += mix(hue, vec3(1.0, 0.90, 0.72), 0.35) * lamp * glow * mix(0.045, 1.0, burn) * on * body;
	}
	float breath = 0.62 + 0.38 * sin(t * 1.1 - x * 0.22);
	// Light spilling from the lamps onto the flank.
	col += hue * 0.10 * skin_line(y - row, 1.7) * smoothstep(0.02, -0.10, u - 0.24 - 0.76 * lamps) * body * breath * smoothstep(0.10, 0.22, u);

	// The eye, old and warm, under a heavy lid.
	vec2 e = vec2(x - 6.3, y - 0.55);
	float open = 1.0 - shut;
	float upper = 0.50 * open - 0.62 * e.x * e.x;      // half lowered, never a slit
	float under = -0.56 * open + 0.85 * e.x * e.x;
	float ball = smoothstep(0.0, 0.10, upper - e.y) * smoothstep(0.0, 0.10, e.y - under) * smoothstep(0.02, 0.2, open);
	float socket = skin_line(length(e * vec2(0.8, 1.0)), 1.15);
	col *= 1.0 - 0.55 * socket;
	float far = length(e - vec2(-0.05, 0.0));
	vec3 iris = mix(vec3(1.0, 0.78, 0.40), vec3(0.75, 0.30, 0.08), smoothstep(0.12, 0.48, far));
	iris *= 0.85 + 0.3 * skin_noise(vec2(atan(e.y, e.x) * 7.0, 3.0));
	iris *= smoothstep(0.20, 0.30, far);
	iris += vec3(1.0) * skin_line(length(e - vec2(-0.20, 0.16)), 0.10);
	col = mix(col, iris, ball);
	col += air * 0.35 * skin_line(e.y - upper - 0.10, 0.07) * smoothstep(1.2, 0.6, abs(e.x));  // the lid catches light
	col += vec3(1.0, 0.62, 0.26) * skin_line(length(e), 1.9) * 0.10 * open;

	// Shafts of light pass over it, and it comes out of the mist and goes back into it.
	col += air * 0.05 * pow(0.5 + 0.5 * sin(p.x * 0.30 + p.y * 0.42 + t * 0.12), 4.0) * cover;
	float mist = 0.86 + 0.10 * sin(p.x * 0.13 - t * 0.21) + 0.06 * sin(p.x * 0.31 + p.y * 0.2 + t * 0.17);
	return vec4(max(col, vec3(0.0)), clamp(cover * mist, 0.0, 1.0));
}

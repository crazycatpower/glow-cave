// The shapes of the old swimmers, in metres, nose toward +x. x: flesh and veils, y: bones and eye.

float line(float d, float w) {
	return exp(-d * d / (w * w));
}

vec2 fish(vec2 p, float t) {
	float x = 7.0 - p.x;                       // 0 at the nose, 10 where the tail begins
	float u = clamp(x / 10.0, 0.0, 1.0);
	float spine = sin(x * 0.55 - t * 1.9) * mix(0.05, 0.62, smoothstep(0.0, 9.0, x)) + 0.10 * sin(t * 0.7);
	float y = p.y - spine;
	float wide = 1.02 * pow(max(sin(PI * pow(u, 0.60)), 0.0), 0.92) + 0.04;
	float in_body = step(0.0, x) * step(x, 10.0);
	float d = abs(y) / wide;
	float skin = in_body * smoothstep(1.02, 0.94, d);
	float glow = skin * (0.13 + 0.16 * (1.0 - d * d) + 0.75 * pow(min(d, 1.0), 5.0));
	// Bones, still there inside the light.
	float joint = abs(fract(x * 2.1) - 0.5);
	float bones = line(y, 0.075 - 0.045 * u) * smoothstep(0.5, 0.32, joint);
	float back = x - 0.55 * pow(abs(y), 1.35);
	bones += 0.55 * line(abs(fract(back * 2.1) - 0.5) / 2.1, 0.035) * smoothstep(0.80, 0.55, d);
	bones *= in_body * smoothstep(1.5, 2.1, x) * smoothstep(9.8, 8.0, x);
	// Veils: along the back, under the belly, and the long tail.
	float ruffle = 0.10 * sin(x * 2.7 - t * 3.1);
	float high = (2.35 + ruffle * 2.5) * pow(max(sin(PI * clamp((x - 2.0) / 8.6, 0.0, 1.0)), 0.0), 0.7);
	float v = (y - wide * 0.85) / max(high, 0.01);
	float veil = step(0.0, v) * smoothstep(1.0, 0.1, v) * step(0.02, high)
		* (0.62 + 0.38 * sin((x - v * high * 0.9) * 6.0 + ruffle * 6.0)) * (1.0 + 0.5 * smoothstep(0.75, 0.98, v));
	float low = (1.75 + ruffle * 1.6) * pow(max(sin(PI * clamp((x - 3.4) / 7.0, 0.0, 1.0)), 0.0), 0.8);
	v = (-y - wide * 0.85) / max(low, 0.01);
	veil += 0.8 * step(0.0, v) * smoothstep(1.0, 0.1, v) * step(0.02, low)
		* (0.62 + 0.38 * sin((x - v * low * 1.1) * 6.0 - ruffle * 6.0));
	float tail = x - 8.8;
	float fan = 0.16 + tail * 0.62 + 0.12 * sin(tail * 2.0 - t * 2.3);
	v = y / max(fan, 0.01);
	float split = smoothstep(0.02, 0.45, abs(v) + 0.35 * smoothstep(2.6, 0.5, tail));
	veil += step(0.0, tail) * smoothstep(1.0, 0.72, abs(v)) * pow(clamp(1.0 - tail / 6.4, 0.0, 1.0), 0.9) * split
		* (0.55 + 0.75 * pow(0.5 + 0.5 * sin(v * 13.0 + 0.9 * sin(tail * 1.3 - t * 1.7)), 2.0));
	// A side fin that beats slowly, and a kind eye.
	float beat = 0.75 + 0.35 * sin(t * 1.5);
	vec2 f = vec2(x - 2.7, -y - 0.15);
	f = vec2(f.x * cos(beat) + f.y * sin(beat), -f.x * sin(beat) + f.y * cos(beat));
	float wing = 0.62 * pow(max(sin(PI * pow(clamp(f.x / 2.7, 0.0, 1.0), 0.8)), 0.0), 0.7);
	veil += 0.8 * step(0.0, f.x) * step(f.x, 2.7) * smoothstep(wing, wing * 0.5, abs(f.y)) * (0.35 + 0.65 * pow(0.5 + 0.5 * sin(f.y / max(wing, 0.05) * 9.0), 2.0));
	vec2 e = vec2(x - 0.95, y - 0.16);
	float eye = line(length(e), 0.085) * 2.2 + line(length(e), 0.30) * 0.35;
	return vec2(glow + veil * 0.52, bones * 0.55 + eye);
}

vec2 coil(vec2 p, float t) {
	const float GROW = 0.52;
	vec2 q = p - vec2(1.4, 0.25);
	float tilt = 0.10 * sin(t * 1.2) - 0.35;
	q = vec2(q.x * cos(tilt) - q.y * sin(tilt), q.x * sin(tilt) + q.y * cos(tilt));
	vec2 s = vec2(-q.x, q.y);
	float len = max(length(s), 0.02);
	float a = fract(atan(s.y, s.x) / TAU);
	float u = log(len / 1.75) / GROW - a;
	float f = fract(u);
	float inside = step(u, 0.0) * smoothstep(0.03, 0.12, len);
	float whorl = pow(max(sin(f * PI), 0.0), 0.6);
	float seam = line(min(f, 1.0 - f) * GROW * len, 0.05);
	float rib = pow(0.5 + 0.5 * cos((a * TAU + 0.45 * f) * 18.0), 3.0);
	float glow = inside * (0.12 + 0.18 * whorl + 0.20 * rib * smoothstep(0.3, 1.0, len));
	float edge = line((u) * GROW * len, 0.07) + inside * seam * 0.65;
	// Arms and a soft hood stream out of the mouth, behind it as it goes.
	float arms = 0.0;
	vec2 m = p - vec2(-1.0, -0.15);
	float along = -m.x;
	for (int i = 0; i < 9; i++) {
		float k = float(i) / 8.0 - 0.5;
		float far = 4.6 + 1.6 * sin(float(i) * 2.4);
		float w = along / far;
		float y = k * (1.2 + 1.5 * w) + 0.42 * sin(along * 0.95 - t * 2.1 + float(i) * 0.8) * w - 0.5 * w * w;
		arms += line(m.y - y, mix(0.075, 0.02, clamp(w, 0.0, 1.0))) * step(0.0, along) * smoothstep(1.0, 0.2, w);
	}
	float hood = smoothstep(1.0, 0.2, length(m * vec2(0.8, 1.0)) / 1.05) * step(u, 9.0) * 0.32;
	vec2 e = p - vec2(-1.05, 0.28);
	float eye = line(length(e), 0.10) * 2.0 + line(length(e), 0.32) * 0.3;
	return vec2(glow + hood * (1.0 - inside) + arms * 0.42, edge * 0.55 + eye);
}

// Gathers from the head back and leaves the same way; y is the bright seam where it forms.
vec2 gathering(float along, float whole) {
	float here = smoothstep(along - 0.02, along + 0.30, whole * 1.32);
	float seam = exp(-pow((along + 0.10 - whole * 1.32) * 14.0, 2.0)) * step(whole, 0.98) * step(0.02, whole);
	return vec2(here, seam);
}

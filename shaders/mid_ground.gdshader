shader_type spatial;
render_mode unshaded, fog_disabled, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;

// What stands in the mist between the stage and the painting, at two distances that slide
// past each other as the camera moves. Every part of the cave has its own: great trunks in
// the forest, worn columns and lotus stems in the drowned halls, mushrooms, spires of
// crystal, the ribs of something that died long ago in the abyss. Nothing hovers: it
// runs on out of the picture, or its foot is lost in the mist.
#include "res://shaders/air.gdshaderinc"
#include "res://shaders/vista.gdshaderinc"
uniform float energy = 1.0;
uniform float lot = 0.0;                  // another stand of them for every stage
uniform vec2 depth = vec2(-10.0, -23.0);  // how far away the two rows seem
uniform float strength = 1.0;

varying vec3 v_wp;

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float h2(float a, float b) {
	return vista_hash(vec2(a * 1.37 + 3.1, b * 2.11 + 17.3 + lot * 0.73));
}

float wob(float a, float b) {
	return vista_noise(vec2(a, b * 7.3 + 5.0 + lot)) * 2.0 - 1.0;
}

// x: how much of it is there, y: light along its edge, z: its own glow.
void put(inout vec3 s, float cover, float lit, float glow) {
	cover = clamp(cover, 0.0, 1.0);
	s.yz = mix(s.yz, vec2(max(lit, 0.0), max(glow, 0.0)), cover);
	s.x = max(s.x, cover);
}

vec3 trunks(vec2 q, float e, float row) {
	vec3 s = vec3(0.0);
	const float S = 31.0;
	for (int i = -1; i <= 1; i++) {
		float id = floor(q.x / S) + float(i);
		float a = h2(id, row);
		float cx = (id + 0.5 + (a - 0.5) * 0.6) * S;
		float bend = 2.6 * wob(q.y * 0.040, id + row * 9.0) + 0.7 * wob(q.y * 0.13, id + row * 5.0);
		float w = mix(1.1, 2.9, h2(id, row + 4.0)) * (0.95 + 0.30 * wob(q.y * 0.15, id + 31.0));
		float dx = q.x - cx - bend;
		for (int j = 0; j <= 1; j++) {  // limbs reach up and out, with moss hanging from them
			const float T = 19.0;
			float k = floor(q.y / T) - float(j);
			float b = h2(id * 3.0 + row, k);
			float way = h2(id + row, k + 9.0) < 0.5 ? -1.0 : 1.0;
			float len = mix(9.0, 17.0, h2(id, k + 21.0));
			float u = dx * way / len;
			if (u > 0.0 && u < 1.0) {
				float yc = (k + 0.2 + 0.5 * b) * T + len * (0.16 * u + 0.40 * u * u) + 0.7 * wob(q.x * 0.22, k);
				float th = w * 0.46 * pow(1.0 - u, 0.8) + 0.06;
				float over = q.y - yc;
				float moss = (0.5 + 0.5 * wob(q.x * 1.3, k + 3.0)) * (0.5 + 0.5 * wob(q.x * 0.35, k + 8.0)) * 8.0 * (1.0 - u);
				put(s, 0.75 * smoothstep(-moss, -moss * 0.3, over) * step(over, 0.0) * smoothstep(0.0, 0.5, moss), 0.0, 0.0);
				float bark = vista_noise(vec2(over * 3.0, dx * 0.5 + k)) * vista_noise(vec2(dx * 1.7, over * 2.0 + 9.0));
				put(s, smoothstep(-e, e, th - abs(over)), (0.25 + 1.8 * bark) * smoothstep(-0.1, 1.0, over / th) * (1.0 - u), 0.0);
			}
		}
		// The trunk: great strands grown round each other, like the roots in front.
		if (abs(dx) < w * 1.5 + 1.0) {
			float best = -9.0;
			vec3 it = vec3(0.0);
			for (int n = 0; n < 5; n++) {
				float turn = q.y * (0.085 + 0.03 * a) + float(n) * 1.2566 + 1.1 * wob(q.y * 0.05, float(n) + id);
				float r = w * (0.44 + 0.13 * wob(q.y * 0.12, float(n) * 3.0 + id));
				float off = (dx - w * 0.60 * sin(turn)) / r;
				float round_ = sqrt(max(1.0 - off * off, 0.0));
				float high = cos(turn) + 0.7 * round_;
				float c = smoothstep(-e, e, (1.0 - abs(off)) * r);
				if (c > 0.02 && high > best) {
					best = high;
					float bark = vista_noise(vec2(off * 3.2 + float(n) * 9.0 + 0.5 * wob(q.y * 0.4, id), q.y * 0.42));
					float l = smoothstep(0.30, 1.0, -off * 0.75 + round_ * 0.30) * (0.45 + 0.75 * bark) + 0.10 * bark * round_;
					it = vec3(max(it.x, c), l * smoothstep(-1.2, 0.6, high), 0.0);
				}
			}
			put(s, it.x, it.y, 0.0);
		}
	}
	return s;
}

vec3 columns(vec2 q, float e, float row, float lotus) {
	vec3 s = vec3(0.0);
	if (lotus > 0.5) {  // ribbons of weed stand up in the water and sway
		const float P = 5.2;
		const float T = 27.0;
		for (int j = 1; j >= 0; j--) {
			for (int i = -1; i <= 1; i++) {
				float id = floor(q.x / P) + float(i);
				float k = floor(q.y / T) + float(j);
				if (vista_noise(vec2(id * 0.5 + row * 11.0, k * 3.0 + lot)) < 0.50) { continue; }
				float hy = (k + 0.1 + 0.8 * h2(id, k + 5.0)) * T;
				float down = hy - q.y;
				if (down < -1.0) { continue; }
				float free = smoothstep(26.0, 0.0, down);
				float cx = (id + 0.5 + 0.6 * (h2(id, k + 11.0) - 0.5)) * P + 0.9 * free * sin(TIME * 0.45 + id * 1.7 - down * 0.16) + 0.5 * sin(down * 0.23 + id);
				float dx = q.x - cx;
				float fade = smoothstep(26.0, 8.0, down) * smoothstep(-0.2, 0.6, down);
				put(s, smoothstep(-e, e, 0.10 - abs(dx)) * fade, 0.25, 0.0);
				float way = dx < 0.0 ? -1.0 : 1.0;
				float leaf = down / 1.35 + 0.25 * way + abs(dx) * 0.42;  // blades in pairs, pointing up
				float n = floor(leaf);
				float len = (0.7 + 1.1 * h2(n, id + k)) * smoothstep(0.0, 5.0, down);
				float t = abs(dx) / max(len, 0.05);
				float blade = 0.23 * sin(3.1416 * clamp(t, 0.0, 1.0)) * 1.35 - abs(fract(leaf) - 0.5) * 1.35;
				put(s, smoothstep(-e * 0.7, e * 0.7, blade) * step(t, 1.0) * fade, 0.55 * (1.0 - t) * (way < 0.0 ? 1.0 : 0.35), 0.0);
			}
		}
	}
	const float S = 29.0;
	for (int i = -1; i <= 1; i++) {
		float id = floor(q.x / S) + float(i);
		float a = h2(id, row + 2.0);
		float cx = (id + 0.5 + (a - 0.5) * 0.6) * S + 0.9 * wob(q.y * 0.06, id + row * 3.0);
		float waist = 0.5 + 0.5 * sin(q.y * 0.105 + a * 6.28);  // floor and roof stone, grown together
		float tier = fract(q.y * 0.21 + 0.4 * wob(q.y * 0.1, id));
		tier *= smoothstep(1.0, 0.78, tier);
		float w = mix(1.3, 3.0, h2(id, row + 6.0)) * (0.55 + 0.95 * waist * waist) * (0.94 + 0.12 * tier) + 0.25 * wob(q.y * 0.5, id + 3.0);
		float dx = q.x - cx;
		float flute = 0.70 + 0.30 * sin(dx / w * 9.0 + wob(q.y * 0.2, id) * 2.0);
		put(s, smoothstep(-e, e, w - abs(dx)), smoothstep(0.1, 1.05, -dx / w) * flute, 0.0);
	}
	return s;
}

vec3 mushrooms(vec2 q, float e, float row) {
	vec3 s = vec3(0.0);
	const float S = 15.0;
	const float T = 25.0;
	for (int j = 2; j >= 0; j--) {
		for (int i = -1; i <= 1; i++) {
			float id = floor(q.x / S) + float(i);
			float k = floor(q.y / T) - 0.0 + float(j) - 0.0;
			float a = h2(id + row * 5.0, k);
			if (a < 0.42) { continue; }
			float r = mix(3.4, 7.6, h2(id, k + 3.0 + row));
			float hy = (k + 0.1 + 0.7 * h2(id, k + 7.0)) * T;
			float cx = (id + 0.5 + 0.6 * (h2(id, k + 13.0) - 0.5)) * S;
			float down = clamp(hy - q.y, -8.0, 40.0);
			float dx = q.x - cx - 0.9 * sin(down * 0.10 + a * 9.0) * smoothstep(0.0, 8.0, down);
			float fade = smoothstep(27.0, 9.0, down);
			float sw = r * (0.085 + 0.05 * smoothstep(4.0, 24.0, down) + 0.05 * exp(-max(down, 0.0) * 0.9));
			put(s, smoothstep(-e, e, sw - abs(dx)) * step(-0.14 * r - 0.1, down) * fade, 0.7 * smoothstep(0.0, 1.0, -dx / sw), 0.45 * exp(-max(down + 0.12 * r, 0.0) * 0.55));
			float u = (q.x - cx) / r;
			if (abs(u) < 1.15) {
				float dome = sqrt(max(1.0 - u * u, 0.0));
				float top = hy + r * (0.40 * dome - 0.10 * u * u) + 0.25 * wob(q.x * 0.5, id + k);
				float low = hy + r * (0.12 * dome - 0.16 * u * u) + 0.30 * wob(q.x * 0.9, id * 3.0 + k);
				float d = min(top - q.y, q.y - low) - 0.10 * r * smoothstep(0.90, 1.08, abs(u));
				float gill = exp(-max(q.y - low, 0.0) / (0.10 * r)) * (0.55 + 0.75 * vista_noise(vec2(u * 34.0 / (0.6 + 0.8 * dome), (q.y - low) * 0.8 + id * 5.0)));
				put(s, smoothstep(-e, e, d), smoothstep(0.30 * r, 0.0, top - q.y) * (0.6 - 0.4 * u), gill);
			}
		}
	}
	return s;
}

vec3 spires(vec2 q, float e, float row) {
	vec3 s = vec3(0.0);
	const float S = 7.0;
	const float T = 31.0;
	for (int j = 2; j >= 0; j--) {
		for (int i = -2; i <= 2; i++) {
			float id = floor(q.x / S) + float(i);
			float k = floor(q.y / T) + float(j);
			float clump = vista_noise(vec2(id * 0.45 + row * 9.0, k * 5.0 + lot));  // they stand in groups
			if (clump < 0.46) { continue; }
			float hy = (k - 0.15 + 0.75 * clump + 0.25 * h2(id, k)) * T;
			float down = clamp(hy - q.y, -2.0, 30.0);
			float lean = (h2(id, k + 5.0) - 0.5) * 0.30;
			float cx = (id + h2(id, k + 9.0)) * S + down * lean;
			float w = max(min(down * 0.20, mix(0.7, 2.1, h2(id, k + 17.0)) * (1.0 + down * 0.012)), 0.0);
			float dx = q.x - cx;
			float side = dx / max(w, 0.05);
			float cut = (h2(id, k + 23.0) - 0.5) * 0.8;  // where two of its faces meet
			float face = side < cut ? 0.75 : 0.10;
			face += 0.6 * exp(-abs(side - cut) * w * 7.0) + 0.5 * smoothstep(0.75, 1.0, abs(side));
			put(s, smoothstep(-e * 0.6, e * 0.6, w - abs(dx)) * smoothstep(0.0, 0.8, down) * smoothstep(29.0, 9.0, down), face * exp(-down * 0.06), 0.35 * exp(-down * 0.5));
		}
	}
	return s;
}

vec3 bones(vec2 q, float e, float row) {
	vec3 s = vec3(0.0);
	const float S = 66.0;
	const float T = 36.0;
	for (int j = 0; j <= 1; j++) {
		float id = floor(q.x / S);
		float k = floor(q.y / T) + float(j);
		float hy = (k + 0.25 + 0.3 * h2(id + row, k)) * T;
		float cx = (id + 0.42 + 0.16 * h2(id, k + 4.0)) * S;
		float way = h2(id, k + 8.0) < 0.5 ? -1.0 : 1.0;
		float x = (q.x - cx) * way;
		float back = hy + 3.4 * cos(clamp(x / 30.0, -1.0, 1.0) * 2.2) - 0.10 * x;
		float t = (back - q.y) / (15.5 * sqrt(max(1.0 - pow(x / 27.0, 2.0), 0.02)));
		// Ribs, each a long curve that closes a little at its end.
		float at = x - 5.2 * sin(clamp(t, 0.0, 1.0) * 2.7);
		float n = floor(at / 3.5 + 0.5);
		if (abs(n) <= 6.0 && t > 0.0 && t < 1.0) {
			float off = at - n * 3.5;
			float th = 0.46 * (1.0 - 0.72 * t) * (0.85 + 0.3 * h2(n, k + 2.0));
			float gone = step(h2(n + id * 9.0, k + 6.0), 0.16) * smoothstep(0.35, 0.42, t);  // some are broken off
			put(s, smoothstep(-e * 0.6, e * 0.6, th - abs(off)) * (1.0 - gone) * smoothstep(1.0, 0.72, t), smoothstep(0.2, -1.0, off / th * way) * (1.0 - 0.7 * t), 0.0);
		}
		// The spine runs on past them, thinner and thinner, into the mist.
		float far = abs(x) / 27.0;
		float knob = 0.30 + 0.70 * abs(sin(x * 1.7952));
		float w = 0.85 * (1.0 - 0.6 * far) * (0.62 + 0.45 * knob);
		put(s, smoothstep(-e * 0.6, e * 0.6, w - abs(q.y - back)) * smoothstep(1.0, 0.65, far), smoothstep(-0.2, 1.0, (q.y - back) / w), 0.0);
		float spike = smoothstep(0.0, 1.0, abs(fract(x / 3.5) - 0.5) * 2.0 - 0.72 + 0.10 * (q.y - back - w)) ;
		put(s, (1.0 - smoothstep(0.0, 0.3, abs(fract(x / 3.5 + 0.12 * (q.y - back)) - 0.5) * 3.5 - 0.42 + 0.14 * (q.y - back))) * step(back, q.y) * smoothstep(3.0, 2.2, q.y - back) * smoothstep(0.8, 0.5, far), 0.5, 0.0);
	}
	return s;
}

vec3 row_of(vec2 q, float e, float row) {
	vec3 s = vec3(0.0);
	if (biomes.x > 0.01) { s += trunks(q, e, row) * biomes.x; }
	if (biomes.y > 0.01) { s += columns(q, e, row, 1.0) * biomes.y; }
	if (biomes.z > 0.01) { s += mushrooms(q, e, row) * biomes.z; }
	if (biomes.w > 0.01) { s += spires(q, e, row) * biomes.w; }
	if (moods.x > 0.01) { s += columns(q, e, row + 40.0, 0.0) * moods.x; }
	if (moods.y > 0.01) { s += bones(q, e, row) * moods.y; }
	return s;
}

void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD;
	vec2 slope = (v_wp.xy - eye.xy) / (eye.z - v_wp.z);
	vec2 a = eye.xy + slope * (eye.z - depth.x);
	vec2 b = eye.xy + slope * (eye.z - depth.y);
	vec3 near = row_of(a, 0.16, 1.0);
	vec3 far = row_of(b + vec2(13.0, 7.0), 0.42, 2.0);

	vec3 air = cave_air();
	vec3 dusk = cave_dusk();
	vec3 light = mix(air, vec3(dot(air, vec3(0.3, 0.6, 0.1))), 0.25);
	vec3 deep = mix(dusk, vec3(0.020, 0.062, 0.105), 0.5);
	// Old wood is no brighter green than the shade it stands in.
	vec3 wood = mix(dusk, vec3(0.026, 0.100, 0.115), 0.72 * biomes.x);
	deep = mix(deep, vec3(0.012, 0.055, 0.068), 0.7 * biomes.x);
	light = mix(light, vec3(0.085, 0.250, 0.235), 0.6 * biomes.x);
	float mist_a = vista_noise(a * 0.05 + vec2(TIME * 0.02, 0.0));
	float mist_b = vista_noise(b * 0.04 + vec2(-TIME * 0.015, 9.0));
	float wave = max(cave_light(a), 0.0);

	vec3 col = (mix(wood, deep, 0.4) * (0.23 + 0.12 * mist_b) + light * (0.22 * far.y + 0.40 * far.z));
	float cover = far.x * 0.80;
	col *= cover;
	vec3 fore = (deep * (0.10 + 0.09 * mist_a) + light * (0.30 + 0.5 * wave) * near.y + light * (0.62 + 0.8 * wave) * near.z);
	float top = near.x * 0.92;
	col = mix(col, fore, top);
	cover = mix(cover, 1.0, top);
	ALBEDO = max(col, vec3(0.0)) * energy * strength;
	ALPHA = clamp(cover, 0.0, 1.0) * strength;
}

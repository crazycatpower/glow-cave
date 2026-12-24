shader_type spatial;
render_mode cull_back, unshaded;

// The breakable crystal gate: every flat face takes its own shade, dark at the root and
// lit toward the tip, with a pale edge of light. Reads apart from the smooth slick walls.

#include "res://shaders/air.gdshaderinc"
#include "res://shaders/vista.gdshaderinc"
#include "res://shaders/outlook.gdshaderinc"
uniform float clear = 0.0;  // how much of the painted distance shows through, bent by each face
uniform vec3 tint = vec3(0.35, 1.0, 1.15);
uniform float pulse = 0.0;
uniform float charge = 0.0;  // light it has taken in
uniform float lean = 0.38;   // how far the zone's air takes it over
uniform float root = 0.4;   // height where it starts to light up
uniform float top = 5.5;    // height of its tips
uniform float inner = 0.0;  // a light living inside it
uniform vec2 weak = vec2(0.0, 0.0);  // world height where it is cracked through; y > 0 turns it on
uniform float flush = 0.0;  // 1 = keeps its outline on the plane of play
varying vec3 v_wp;
varying vec3 v_n;
varying float v_up;
varying float v_lit;

void vertex() {
	v_n = unit(MODEL_NORMAL_MATRIX * NORMAL);
	v_up = VERTEX.y;
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// The rock keeps its outline on the plane of play (see rock_3d); what stands wedged
	// between floor and roof has to do the same or its ends stick out beside them.
	vec3 eye = MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
	if (flush > 0.5 && eye.z > 12.0) {
		vec2 shift = (eye.xy - v_wp.xy) * (0.82 * v_wp.z / eye.z);
		VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(shift, 0.0);
	}
	v_lit = cave_light((MODEL_MATRIX * vec4(VERTEX, 1.0)).xy);
}

float spot(vec2 c) { return fract(sin(dot(mod(c, 97.0), vec2(12.9898, 78.233))) * 43758.5453); }

// What the resin closed over long ago, seen a little way in: bubbles (x) and a small frond (y).
vec2 kept(vec2 p, float piece) {
	// Every face looks into another part of it, or the bubbles would line up in rows.
	vec2 at = p * 2.1 + piece * vec2(17.0, 29.0);
	vec2 c = floor(at);
	vec2 f = fract(at) - 0.5;
	float r = 0.05 + 0.13 * spot(c + 3.0) * spot(c + 3.0);
	float d = length(f - (vec2(spot(c), spot(c + 7.0)) - 0.5) * 0.6);
	float bubble = step(0.62, spot(c + 11.0)) * (smoothstep(r, r * 0.4, d) * 0.45 + smoothstep(0.05, 0.0, abs(d - r * 0.85)) * (0.35 + 0.65 * smoothstep(-r, r, f.y - f.x)));
	vec2 g = vec2(p.x * 0.8, p.y * 0.46);
	vec2 h = floor(g);
	vec2 k = (fract(g) - 0.5) / vec2(0.8, 0.46);
	float turn = (spot(h + 5.0) - 0.5) * 1.4;
	k = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * k;
	k.x += 0.25 * k.y * k.y;
	float along = clamp((k.y + 0.62) / 1.24, 0.0, 1.0);
	float wide = 0.26 * sin(along * 3.0) * (1.0 - 0.5 * along);
	float leaf = smoothstep(0.62, 0.18, abs(fract((k.y - abs(k.x) * 0.9) * 9.0) - 0.5) + 0.25 * abs(k.x) / max(wide, 0.01))
		* smoothstep(wide, wide * 0.55, abs(k.x));
	leaf = max(leaf, smoothstep(0.022, 0.010, abs(k.x))) * step(0.02, along) * step(along, 0.98);
	return vec2(bubble, leaf * step(0.4, spot(h + 2.0)));
}

void fragment() {
	vec3 n = unit(v_n);
	float face = clamp(dot(n, normalize(vec3(-0.55, 0.35, 0.76))), 0.0, 1.0);
	float side = clamp(dot(n, normalize(vec3(0.85, 0.1, 0.5))), 0.0, 1.0);
	float tip = smoothstep(root, top, v_up);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	// Light is painted on: the bright caves would wash a glossy surface out to grey.
	vec3 hue = tint * tint / max(max(tint.r, tint.g), max(tint.b, 0.001));
	hue = in_air(hue, lean) * 0.80;
	hue = mix(hue, vec3(0.90, 0.43, 0.08), 0.85 * stage_biome.x);  // honey, in the amber halls
	vec3 pale = mix(vec3(0.8, 0.95, 1.0), vec3(1.0, 0.74, 0.40), stage_biome.x);
	vec3 shade = mix(vec3(0.35, 0.25, 0.9), vec3(0.62, 0.17, 0.03), stage_biome.x);
	vec3 deep = hue * vec3(0.05, 0.05, 0.075);
	// Every facet has its own shade, so neighbours always part along a clean edge.
	float cut = fract(sin(dot(floor(n * 24.0 + 0.5), vec3(12.9, 78.2, 37.7))) * 43758.5);
	ALBEDO = deep + hue * (0.02 + 0.16 * cut * cut) * (0.35 + 0.65 * tip)
		+ hue * (0.05 + 0.40 * tip) * pow(face, 5.0)
		+ mix(hue, shade, 0.6) * (0.03 + 0.12 * tip) * pow(side, 4.0)
		+ mix(hue, pale, 0.35) * rim * (0.08 + 0.42 * tip) * (0.85 + 0.15 * sin(pulse))
		+ hue * (0.05 + 0.40 * cut * cut + 0.5 * rim) * v_lit;
	ALBEDO += mix(hue, pale, 0.25 * tip) * charge * (0.12 + 0.55 * tip + 0.5 * rim + 0.4 * cut * face);
	// Amber is never quite dark: light soaks through every piece of it.
	ALBEDO += hue * vec3(1.0, 0.85, 0.7) * stage_biome.x * (0.035 + 0.13 * cut * cut + 0.10 * rim);
	if (inner > 0.0) {
		// The middle of every piece glows, veiled by drifting clouds in the stone.
		float through = pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
		float h = clamp(v_up / max(top, 0.1), 0.0, 1.0);
		float veil = 0.72 + 0.28 * sin(v_up * 9.0 + v_wp.x * 5.0 + 2.0 * sin(v_up * 4.0 - TIME * 0.7));
		ALBEDO += mix(hue * 1.1, pale, 0.22 + 0.35 * through) * inner * through * veil * (0.16 + 0.46 * smoothstep(0.0, 0.35, h) * (1.0 - 0.55 * h));
	}
	if (weak.y > 0.0) {
		// Dark where the rock holds it; the light sits in the crack halfway up.
		float off = abs(v_wp.y - weak.x) / weak.y;
		float heart = exp(-off * off * 7.0);
		vec2 q = vec2(v_wp.x * 1.3 + v_wp.z * 0.7, v_wp.y) * 1.15;
		float bend = (abs(fract(q.x * 0.55 + 0.13 * q.y) - 0.5) - 0.25) * 1.5 + (abs(fract(q.x * 1.37 + 0.31 * q.y) - 0.5) - 0.25) * 0.5;
		float crack = abs(fract(q.y * 0.62 + bend * 0.62) - 0.5);
		float w = fwidth(q.y) * 0.62;
		float line = smoothstep(0.011 + w, w * 0.3, crack) * smoothstep(0.03, 0.35, heart) * smoothstep(0.25, 0.7, cut + heart * 0.5);
		ALBEDO *= 0.34 + 0.75 * heart;
		vec3 beyond = vec3(0.0);
		if (clear > 0.0) {
			float through = pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.4);
			vec2 bend = n.xy * vec2(-0.10, 0.06) + (cut - 0.5) * vec2(0.09, 0.05);
			vec3 behind = painting(clamp(outlook(SCREEN_UV + bend, CAMERA_POSITION_WORLD.xy), 0.02, 0.98), 1.0) * energy;
			beyond = behind;
			float veil = 0.75 + 0.25 * sin(v_wp.y * 5.0 + v_wp.x * 4.0 + 2.0 * sin(v_wp.y * 2.3 - TIME * 0.6));
			ALBEDO += clear * mix(behind, hue * dot(behind, vec3(0.5, 0.9, 0.3)), 0.45) * (0.30 + 0.42 * through) * veil * (1.0 - 0.45 * smoothstep(0.55, 1.0, off));
			ALBEDO += clear * mix(hue, pale, 0.4) * rim * 0.30;
		}
		// Look into it: light pools in the depth, dark near the skin, and it still holds what it closed over.
		vec3 look = -(INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
		vec2 within = v_wp.xy + look.xy / max(-look.z, 0.3) * 0.35 + n.xy * 0.22;
		vec2 held = kept(within, floor(cut * 40.0) / 40.0);
		float cloud = 0.5 + 0.5 * sin(within.x * 2.1 + 1.7 * sin(within.y * 0.9)) * sin(within.y * 1.3 + 1.1 * sin(within.x * 1.7));
		float pool = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		pool = pool * pool * (0.22 + 0.78 * cloud) * (0.45 + 0.55 * cut) * (0.60 + 0.40 * heart);
		vec3 ice = ALBEDO * (0.42 + 0.95 * pool) + mix(hue, pale, 0.35) * pow(pool, 3.0) * 0.30 + mix(hue, pale, 0.5) * rim * 0.22;
		ice = ice * (1.0 - 0.24 * held.y) + pale * held.x * 0.11;
		float gold = dot(beyond, vec3(0.5, 0.45, 0.05));
		vec3 amber = mix(vec3(0.085, 0.032, 0.018), vec3(0.74, 0.29, 0.045), pool) + vec3(1.0, 0.50, 0.12) * (gold * 0.55 + gold * gold * 1.1) * (0.35 + 0.65 * pool);
		amber += vec3(1.0, 0.66, 0.24) * pow(pool, 3.0) * 0.55 + (vec3(1.0, 0.72, 0.36) * 0.25 + cave_dusk() * 1.6) * rim;
		amber = mix(amber, vec3(0.09, 0.03, 0.01), held.y * 0.72) + vec3(1.0, 0.74, 0.38) * held.x * 0.28;
		amber += hue * v_lit * 0.35;
		ALBEDO = mix(ice, amber * 0.72, stage_biome.x);
		ALBEDO += mix(hue, pale, 0.45) * line * (1.0 - 0.45 * stage_biome.x) * (0.25 + 0.65 * heart) * (0.8 + 0.2 * sin(TIME * 1.7));
		ALBEDO += hue * heart * heart * 0.10;
	}
	// Never below black: the glow would make a flash of it.
	ALBEDO = max(ALBEDO, vec3(0.0));
}

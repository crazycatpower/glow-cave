shader_type spatial;
render_mode cull_disabled, unshaded;

// The bridge that will not hold: a thin crust of clear stone grown across the gap, like the
// first ice on a pond. It is split into plates by old cracks, and every plate bends the
// painted distance its own way. `stress` (0..1) lets light burst out of the cracks while it
// gives way; `grown` (0..1) lets it freeze over again from both banks.
#include "res://shaders/air.gdshaderinc"
#include "res://shaders/vista.gdshaderinc"
#include "res://shaders/outlook.gdshaderinc"
uniform vec3 tint = vec3(0.35, 0.9, 1.0);
uniform float stress = 0.0;
uniform float grown = 1.0;
uniform float height = 0.9;
uniform float half_width = 2.0;
varying vec3 v_local;
varying vec3 v_world;
varying vec3 v_n;

vec2 hash22(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash22(i).x, hash22(i + vec2(1.0, 0.0)).x, f.x), mix(hash22(i + vec2(0.0, 1.0)).x, hash22(i + vec2(1.0, 1.0)).x, f.x), f.y);
}

void vertex() {
	NORMAL = unit(NORMAL);
	v_local = VERTEX;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_n = unit(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = unit(v_n);
	float seedx = floor(MODEL_MATRIX[3].x) * 1.7;
	// Growing back: from the banks to the middle, with a ragged glowing edge.
	float from_bank = 1.0 - abs(v_local.x) / max(half_width, 0.1);
	float front = grown * 1.35 - (from_bank + 0.32 * (vnoise(v_local.xy * vec2(2.6, 5.0) + seedx) - 0.2));
	if (front < 0.0) {
		discard;
	}
	float fresh = (1.0 - smoothstep(0.0, 0.16, front)) * (1.0 - smoothstep(0.96, 1.0, grown));

	// Plates and the cracks between them: seen across the top and down the face as one sheet.
	vec2 p = vec2(v_local.x * 1.25 + seedx, v_local.y * 1.9 + v_local.z * 0.75);
	p += 0.16 * vec2(vnoise(p * 2.3), vnoise(p * 2.3 + 9.0));
	vec2 cell = floor(p);
	vec2 f = p - cell;
	float near = 9.0;
	float next = 9.0;
	vec2 id = vec2(0.0);
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			vec2 o = vec2(float(x), float(y));
			vec2 r = hash22(cell + o + 40.0);
			vec2 d = o + r - f;
			float l = dot(d, d);
			if (l < near) { next = near; near = l; id = r; } else if (l < next) { next = l; }
		}
	}
	float gap = sqrt(next) - sqrt(near);
	float px = max(fwidth(gap), 0.001);
	float crack = 1.0 - smoothstep(0.0, 0.020 + px + 0.07 * stress, gap);
	float haze = 1.0 - smoothstep(0.0, 0.22 + 0.25 * stress, gap);  // light seeping in beside it

	float up = smoothstep(0.45, 0.92, n.y);
	float face = clamp(dot(n, normalize(vec3(-0.55, 0.40, 0.73))), 0.0, 1.0);
	float rim = pow(1.0 - clamp(abs(dot(unit(NORMAL), VIEW)), 0.0, 1.0), 2.2);
	float low = smoothstep(height * 0.35, -height * 0.75, v_local.y);  // thin, hanging, lit through

	vec3 air = cave_air();
	vec3 hue = mix(in_air(tint * tint, 0.45), air, 0.25);
	vec3 frost = in_air(mix(vec3(0.78, 0.93, 1.0), tint, 0.35), 0.40);
	hue = mix(hue, vec3(0.80, 0.34, 0.06), 0.85 * stage_biome.x);  // a skin of resin, in the amber halls
	frost = mix(frost, vec3(1.0, 0.60, 0.22), 0.80 * stage_biome.x);

	vec2 bend = (id - 0.5) * vec2(0.085, 0.060) + n.xy * vec2(-0.05, 0.03);
	vec3 behind = painting(clamp(outlook(SCREEN_UV + bend, CAMERA_POSITION_WORLD.xy), 0.02, 0.98), 1.0) * energy;
	float bright = dot(behind, vec3(0.3, 0.6, 0.1));
	behind = mix(behind, hue / max(dot(hue, vec3(0.3, 0.6, 0.1)), 0.05) * bright, 0.45 + 0.35 * stage_biome.x);

	vec3 col = behind * (0.50 + 0.30 * id.x) * (1.0 - 0.55 * up);
	col += hue * (0.030 + 0.16 * face * face * (0.4 + 0.6 * id.y));
	col += frost * (rim * 0.12 + low * 0.10);
	// Frost lies on top and bites a little way down the edge.
	float bite = smoothstep(height * 0.36, height * 0.5, v_local.y + 0.10 * (vnoise(v_local.xz * 6.0 + seedx) - 0.5));
	float grain = 0.75 + 0.5 * vnoise(v_local.xz * vec2(7.0, 9.0) + seedx);
	col += frost * grain * (0.16 * up + 0.13 * bite * (1.0 - up));
	col += frost * (crack * 0.17 + haze * 0.035);
	// Giving way: the light stored in it breaks out.
	col += mix(hue, frost, 0.5) * stress * (crack * 2.2 * stress + haze * 0.55 * stress + 0.10);
	col += frost * fresh * 1.3;
	float lit = cave_light(v_world.xy);
	col += (hue * 0.20 + cave_spark() * (crack * 0.45 + rim * 0.15)) * lit;
	ALBEDO = max(col, vec3(0.0));
}

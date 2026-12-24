shader_type spatial;
render_mode cull_back, unshaded;

// The ferry: a great seed pod that hangs from the vines, flat and mossy on top. Light lives
// between its ribs; it breathes, and glows up while the slime is aboard (`aboard`, 0..1).
// Vertex colour: r along the pod, g down its side (0 rim, 1 keel), b deck.
#include "res://shaders/air.gdshaderinc"
uniform float aboard = 0.0;
uniform float ribs = 2.3;
varying vec3 v_local;
varying vec3 v_world;
varying vec3 v_n;

float h21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0)), f.x), f.y);
}

void vertex() {
	v_local = VERTEX;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_n = unit(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = unit(v_n);
	vec3 air = cave_air();
	vec3 spark = cave_spark();
	float side = COLOR.g;
	float deck = smoothstep(0.35, 0.65, COLOR.b);
	float lamp = clamp(dot(n, normalize(vec3(-0.45, 0.62, 0.64))), 0.0, 1.0);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
	float l = cave_light(v_world.xy);

	// Ribs fan out from the middle of the keel, like those of a shell.
	float q = v_local.x * ribs * (0.72 + 1.35 * side * side) + 0.5;
	float f = abs(fract(q) - 0.5) * 2.0;         // 1 on a rib, 0 between two
	float rib = smoothstep(0.80, 0.97, f);
	float fibre = vn(vec2(v_local.x * 4.0, side * 2.0 + v_local.x)) * 0.55 + vn(vec2(q * 9.0, side * 3.0 + 7.0)) * 0.45;
	vec3 husk = in_air(vec3(0.016, 0.028, 0.025), 0.45) * (0.55 + 0.9 * fibre);
	husk *= 0.45 + 1.3 * lamp * lamp;
	husk = mix(husk, husk * 1.9 + air * 0.022, rib);
	// The skin between the ribs is thin.
	float thin = (1.0 - smoothstep(0.55, 0.95, f)) * smoothstep(0.08, 0.55, side) * exp(-v_local.x * v_local.x * 0.42);
	thin *= 0.65 + 0.7 * vn(vec2(q * 3.0, side * 5.0 - TIME * 0.12));
	float breath = 0.80 + 0.20 * sin(TIME * 1.3 + v_local.x * 0.9);
	float awake = 0.34 * breath + 0.75 * aboard + 0.35 * clamp(l, 0.0, 1.2);
	vec3 col = husk + mix(air * 1.8, spark, 0.12) * thin * awake * 0.62;
	col += air * rim * 0.16 + husk * l * 0.7;

	// Moss on the deck, running over the rim in uneven tongues.
	float ragged = 0.05 + 0.22 * vn(vec2(v_local.x * 2.3, 3.0)) + 0.10 * vn(vec2(v_local.x * 9.0, 8.0));
	float moss = max(deck, smoothstep(ragged + 0.03, ragged - 0.03, side));
	float tuft = vn(vec2(v_world.x * 5.0 - v_local.z, v_local.z * 6.0 + side * 9.0)) * 0.6 + vn(vec2(v_local.x * 17.0, side * 30.0 + v_local.z * 14.0)) * 0.4;
	vec3 green = in_air(vec3(0.020, 0.100, 0.060), 0.38);
	vec3 turf = green * (0.35 + 1.15 * tuft) * (0.55 + 0.9 * lamp) + air * 0.10 * smoothstep(0.55, 0.9, tuft) * deck;
	turf += (green + air * 0.12) * (l * 0.8 + 0.25 * aboard);
	turf *= 1.0 - 0.75 * smoothstep(0.0, 0.30, side) * (1.0 - deck);  // darker as it hangs down
	col = mix(col, turf, moss);
	ALBEDO = max(col, vec3(0.0));
}

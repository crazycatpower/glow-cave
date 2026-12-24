shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// The same silk the shadow mother wears, hung across a passage: gathered folds that
// breathe, the lights it has swallowed adrift inside. COLOR.r runs across, COLOR.g down.
#include "res://shaders/air.gdshaderinc"
uniform float tall = 8.0;
uniform float layer = 0.0;
uniform float near = 0.0;    // the slime is close: it stirs, and light gathers in the folds
uniform float gone = 0.0;    // 0..1 burns away from where it was touched
uniform vec2 touched = vec2(0.0);
uniform vec3 violet = vec3(0.33, 0.17, 0.90);
varying vec3 v_wp;
varying vec3 v_n;

float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = p - i; f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	NORMAL = unit(NORMAL);
	float free = sin(COLOR.g * PI);
	float down = COLOR.g * tall;
	VERTEX.x += free * ((0.10 + 0.10 * near) * sin(TIME * 0.9 - down * 0.55 + layer * 2.0) + 0.05 * sin(TIME * 1.7 - down * 1.4 + COLOR.r * 3.0));
	VERTEX.z += free * 0.10 * sin(TIME * 1.1 - down * 0.8 + COLOR.r * 5.0 + layer);
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_n = unit(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	float t = TIME;
	float u = COLOR.r;
	float down = COLOR.g * tall;
	vec3 n = unit(v_n);
	n *= dot(unit(NORMAL), VIEW) < 0.0 ? -1.0 : 1.0;
	float facing = abs(dot(unit(NORMAL), VIEW));
	// Seen edge-on the silk lies double and catches the light: that draws the folds.
	float edge = pow(1.0 - facing, 2.5);
	float key = clamp(dot(n, normalize(vec3(-0.6, 0.35, 0.72))), 0.0, 1.0);
	float sheen = pow(key, 4.0) * (0.55 + 0.45 * noise(vec2(u * 9.0 + layer * 5.0, down * 0.5 - t * 0.12)));
	float held = min(COLOR.g, 1.0 - COLOR.g) * tall;   // distance from where the rock grips it
	vec3 hue = mix(in_air(violet, 0.35), violet, 0.35);
	vec3 col = hue * (0.022 + 0.10 * sheen + 0.17 * edge) + vec3(0.75, 0.10, 0.28) * edge * 0.10;
	// Light it has drunk runs down inside the folds.
	float run = noise(vec2(u * 7.0 + layer * 3.0, down * 0.35 - t * 0.5));
	col += hue * smoothstep(0.55, 0.95, run) * (0.06 + 0.22 * near) * (0.4 + 0.6 * key);

	vec2 g = vec2(v_wp.x + 0.12 * sin(t * 0.3 + v_wp.y), v_wp.y - t * 0.05 + layer * 0.7) * 3.1;
	vec2 id = floor(g);
	float r = length(g - id - vec2(hash(id + 1.0), hash(id + 8.0)) * 0.7 - 0.15);
	float on = step(0.62, hash(id + 15.0)) * (0.5 + 0.5 * sin(t * (0.7 + hash(id + 3.0)) + hash(id + 5.0) * 6.3));
	float star = (exp(-r * r * 170.0) + 0.16 * exp(-r * r * 15.0)) * on;
	col += mix(cave_spark(), vec3(0.85, 0.75, 1.0), 0.5) * star * (0.95 + 0.6 * near);
	col += hue * cave_light(v_wp.xy) * (0.10 + 0.4 * edge);

	// Frayed down both sides, torn into tongues where it nears the floor.
	float side = min(u, 1.0 - u);
	float frayed = smoothstep(0.0, 0.05, side - 0.05 * noise(vec2(down * 1.7 + layer * 9.0, 2.0)));
	float hole = smoothstep(0.80, 0.86, noise(vec2(u * 5.0 + layer * 7.0, down * 0.45)) + 0.10 * noise(vec2(u * 17.0, down * 2.0))) * smoothstep(0.6, 1.6, held);
	float alpha = frayed * (1.0 - hole) * clamp(0.58 + 0.34 * edge + 0.14 * sheen, 0.0, 0.92);

	if (gone > 0.0) {
		float ash = noise(vec2(u * 15.0 + layer, down * 1.6)) * 0.9 + noise(vec2(u * 41.0, down * 5.0 + layer)) * 0.5;
		float left = distance(v_wp.xy, touched) / max(tall, 1.0) * 2.6 + ash * 0.55 - gone * 3.4;
		alpha *= smoothstep(0.0, 0.03, left);
		col += mix(cave_spark(), vec3(1.0, 0.66, 0.34), 0.6) * smoothstep(0.12, 0.0, left) * 2.0;
	}
	ALBEDO = max(col, vec3(0.0));
	ALPHA = clamp(alpha, 0.0, 1.0);
}

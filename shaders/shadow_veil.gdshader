shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// The veil the shadow mother wears: two great torn sheets that open from her shoulders. The
// cave shows dimly through them, and the lights she has swallowed drift about inside.
#include "res://shaders/air.gdshaderinc"
uniform float aspect = 1.55;
uniform float spread = 0.0;   // 0 folded behind her, 1 wide open
uniform float lift = 0.0;     // tips thrown up before she falls
uniform float show = 1.0;
uniform float hurt = 0.0;     // struck: light breaks out along the folds
uniform vec3 violet = vec3(0.42, 0.16, 0.85);

float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = p - i; f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(2.0 * aspect, -2.0);
	float side = p.x < 0.0 ? 0.0 : 7.0;
	float s = max(spread, 0.02);
	float x = abs(p.x) / (0.30 + 0.70 * s);
	float t = TIME;
	float y = p.y;
	y -= (0.06 + 0.05 * s) * sin(x * 3.6 - t * 1.6 + side * 0.3) * x;
	y -= lift * 0.34 * pow(x, 1.5);
	y += (1.0 - s) * 0.42 * x;  // folded, the shoulders sink
	float reach = clamp(x / 1.42, 0.0, 1.0);
	float top = 0.14 + 0.60 * sin(reach * PI * 0.60) + 0.02 * sin(x * 17.0 + side);
	float rag = noise(vec2(x * 7.0 + side, 1.0 + t * 0.08)) * 0.34 + noise(vec2(x * 23.0 + side, 4.0)) * 0.10;
	float bottom = mix(-0.55, 0.70, pow(reach, 1.9)) - rag * (1.0 - 0.75 * reach);
	float inside = smoothstep(0.0, 0.045, top - y) * smoothstep(0.0, 0.26, y - bottom) * smoothstep(1.0, 0.93, reach);

	// Folds run from the shoulder out to the hem.
	vec2 from = vec2(x + 0.10, y - 0.42);
	float a = atan(from.y, from.x);
	float far = length(from);
	float wave = a * 13.0 + 1.6 * noise(vec2(far * 2.0 + side, a * 2.0 - t * 0.15)) + 0.35 * sin(t * 1.1 + far * 4.0);
	float fold = 0.5 + 0.5 * sin(wave);
	float crest = pow(fold, 5.0);
	float arm = exp(-abs(top - y) * 26.0);
	float glow = smoothstep(0.1, 1.0, far) * 0.6 + 0.4;

	vec3 hue = mix(in_air(violet, 0.30), violet, 0.5);
	vec3 col = hue * (0.030 + 0.075 * fold * glow + 0.16 * crest * glow) + hue * arm * 0.42;
	col += vec3(0.75, 0.10, 0.28) * arm * 0.10;
	// Struck, the silk tears: hair-thin rents along the folds with the swallowed light behind.
	float rent_at = wave * 1.5 + 2.2 * noise(vec2(far * 5.0 + side, a * 3.0));
	float rent = pow(0.5 + 0.5 * sin(rent_at), 90.0) * smoothstep(0.35, 0.65, noise(vec2(far * 3.0 - t * 0.6, a * 4.0 + side)));
	float seen = pow(0.5 + 0.5 * sin(rent_at), 9.0);
	col += (mix(cave_spark(), vec3(1.0, 0.80, 0.55), 0.6) * rent * (2.6 + 6.0 * max(hurt - 0.9, 0.0)) + hue * seen * 0.35) * min(hurt, 1.2);
	// Beaten, it burns away from the hem inward.
	float ash = noise(vec2(a * 17.0 + side, far * 7.0 - t * 0.5)) * 0.42 + noise(vec2(a * 43.0 + side, far * 19.0)) * 0.30;
	float gone = ash + 0.62 * (1.0 - smoothstep(0.1, 1.5, far)) - max(hurt - 0.95, 0.0) * 3.0;
	float burnt = smoothstep(0.0, 0.035, gone);
	inside *= burnt;
	col += vec3(1.0, 0.60, 0.28) * smoothstep(0.075, 0.0, gone) * 2.2;

	// Stars: what she took from the cave, still alight.
	vec2 g = vec2(p.x, p.y) * 9.0 + vec2(sin(t * 0.21 + p.y * 2.0), t * 0.10) * 0.6;
	vec2 id = floor(g);
	vec2 off = vec2(hash(id + 1.0), hash(id + 8.0)) * 0.7 + 0.15;
	float r = length(g - id - off);
	float on = step(0.60, hash(id + 15.0)) * (0.45 + 0.55 * sin(t * (0.7 + hash(id + 3.0)) + hash(id + 5.0) * 6.3));
	float star = (exp(-r * r * 160.0) + 0.16 * exp(-r * r * 16.0)) * on;
	col += mix(cave_spark(), vec3(0.85, 0.75, 1.0), 0.5) * max(star, 0.0) * 0.95;

	ALBEDO = max(col, vec3(0.0));
	ALPHA = clamp(inside * (0.62 + 0.20 * arm + 0.10 * (1.0 - fold)) * show, 0.0, 1.0);
}

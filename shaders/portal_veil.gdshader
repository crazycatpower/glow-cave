shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

// The light standing in the gate: spiral arms falling into a bright eye.
uniform vec3 deep : source_color = vec3(0.05, 0.34, 0.55);
uniform vec3 bright : source_color = vec3(0.55, 1.0, 0.95);
uniform float open : hint_range(0.0, 1.0) = 0.0;
uniform float flare = 0.0;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r = length(uv);
	float edge = open * 1.02;
	float inside = 1.0 - smoothstep(edge - 0.16, edge, r);
	float a = atan(uv.y, uv.x);
	float twist = a + 3.4 * (1.0 - r) + TIME * (0.7 + flare * 3.0);
	float arms = 0.5 + 0.5 * sin(twist * 3.0);
	vec2 q = vec2(cos(twist), sin(twist)) * r * 3.2;
	float mist = noise(q + TIME * 0.25) * 0.65 + noise(q * 2.3 - TIME * 0.3) * 0.35;
	float eye = exp(-r * r * mix(9.0, 3.4, clamp(flare, 0.0, 1.0)));
	float ring = exp(-pow((r - edge * 0.93) * 13.0, 2.0));
	vec3 c = deep * (0.35 + mist * 0.9);
	c += bright * pow(arms, 3.0) * mist * (0.55 + 0.35 * flare) * (1.0 - r * 0.6);
	c += bright * (eye * (0.45 + flare * 0.65) + ring * 0.75);
	ALBEDO = c * inside * smoothstep(0.0, 0.15, open);
	// Never below black: the glow would make a flash of it.
	ALBEDO = max(ALBEDO, vec3(0.0));
}

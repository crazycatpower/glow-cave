shader_type spatial;
render_mode cull_back;

// The soft core inside a boss: cooled crust with light boiling through the cracks.
uniform vec3 tint = vec3(1.5, 0.95, 0.4);
uniform float heat = 0.4;     // 0.4 covered, 2+ laid bare
varying vec3 v_obj;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x),
			mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x),
			mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	v_obj = VERTEX + vec3(20.0);
	VERTEX *= 1.0 + 0.035 * min(heat, 2.0) * sin(TIME * 7.0 + VERTEX.y * 5.0);
}

void fragment() {
	vec3 p = v_obj * 5.5;
	float swirl = noise3(p * 0.7 + vec3(0.0, -TIME * 0.6, 0.0));
	float line = abs(noise3(p + swirl * 1.8) - 0.5);
	float crack = 1.0 - smoothstep(0.0, 0.09 + 0.05 * min(heat, 2.5), line);
	float face = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 crust = tint * vec3(0.10, 0.07, 0.09);
	ALBEDO = crust;
	ROUGHNESS = 0.4;
	EMISSION = tint * (crack * 0.55 + swirl * swirl * 0.35 * face + pow(1.0 - face, 3.0) * 0.25) * heat
		+ vec3(1.0, 0.9, 0.75) * crack * crack * 0.12 * heat;
	// Never below black: the glow would make a flash of it.
	ALBEDO = max(ALBEDO, vec3(0.0));
	EMISSION = max(EMISSION, vec3(0.0));
}

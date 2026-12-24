shader_type canvas_item;

// The form signs of the HUD: the slime's own jelly cube three ways. 0 clings and sags,
// 1 is round and springy, 2 has set hard with cut faces.
uniform int kind = 0;
uniform vec3 tint = vec3(0.35, 1.0, 0.55);
uniform float strength = 1.0;  // alpha
uniform float active = 0.0;

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * 1.9;      // the cube fills about half of the quad, its glow the rest
	vec2 q = p;
	float n = 4.4;
	if (kind == 0) {
		q /= vec2(1.06, 0.94);
		q.y -= smoothstep(0.3, 1.0, q.y) * 0.10 * sin(q.x * 6.0 + TIME * 1.6);
	} else if (kind == 1) {
		float spring = sin(TIME * 7.0) * 0.07 * active;
		q /= vec2(0.95 - spring, 1.05 + spring);
		n = 2.8;
	}
	float v = pow(pow(abs(q.x), n) + pow(abs(q.y), n), 1.0 / n);
	if (kind == 2) {
		vec2 b = abs(q);
		v = max(max(b.x, b.y), (b.x + b.y) * 0.70);
	}
	float px = fwidth(v) + 0.001;
	float body = smoothstep(1.0 + px, 1.0 - px, v);
	float heart = 1.0 - smoothstep(0.0, 0.95, length(q - vec2(0.0, 0.14)));
	vec3 dark = tint * vec3(0.24, 0.40, 0.38);
	vec3 c = mix(dark, tint, heart * 0.92);
	c *= 1.0 - 0.22 * q.y;
	if (kind == 2) {  // broken faces
		float side = step(0.0, dot(q - vec2(-0.1, -0.35), vec2(0.93, -0.26)));
		float low = step(0.0, dot(q - vec2(-0.1, -0.35), vec2(-0.16, 0.95)));
		c *= 0.80 + 0.34 * side * (1.0 - low * 0.5) + 0.12 * low;
	}
	float edge = smoothstep(0.14 + px, 0.0, abs(v - 0.93)) * body;
	c = mix(c, mix(tint, vec3(1.0), 0.35), edge * 0.55);
	float shine = smoothstep(0.16, 0.02, length((q - vec2(-0.32, -0.62)) * vec2(0.32, 1.0)));
	c += vec3(0.45) * shine * body * (kind == 2 ? 0.3 : 1.0);
	float halo = pow(max(0.0, 1.0 - length(p) / 1.9), 2.0) * active * (0.55 + 0.12 * sin(TIME * 3.0));
	COLOR = vec4(mix(tint, c, body), max(body * strength * 0.95, halo * 0.8));
}

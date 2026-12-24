shader_type canvas_item;

// One heart of the slime: a glass drop with a little of its light in it. Losing it lets
// the light run out, healing pours it back in.
uniform float fill = 1.0;    // 0 empty .. 1 full
uniform float flash = 0.0;   // white, right after a blow
uniform float beat = 0.0;    // the last heart throbs
uniform float phase = 0.0;
uniform vec3 tint = vec3(0.34, 1.0, 0.74);

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * vec2(1.75, 1.95);
	p /= 1.0 + 0.09 * beat + 0.12 * flash;
	// Round below, drawn out to a point above.
	float narrow = mix(1.0, 0.20, pow(clamp((-p.y - 0.05) / 1.25, 0.0, 1.0), 1.15));
	vec2 q = vec2(p.x / narrow, p.y < 0.0 ? p.y / 1.28 : p.y);
	float v = length(q);
	float px = fwidth(v) + 0.001;
	float body = smoothstep(1.0 + px, 1.0 - px, v);
	float sway = sin(TIME * 2.3 + phase + p.x * 2.4) * 0.07 * smoothstep(0.0, 0.1, fill) * smoothstep(1.0, 0.9, fill);
	float level = mix(1.05, -1.35, fill) + sway;
	float wet = smoothstep(level - 0.05, level + 0.05, p.y) * step(0.001, fill);
	float heart = 1.0 - smoothstep(0.0, 1.0, length((p - vec2(0.05, 0.28)) * vec2(1.0, 0.9)));
	vec3 jelly = mix(tint * vec3(0.14, 0.42, 0.50), tint, heart * 0.85) * (1.0 + 0.10 * sin(TIME * 1.7 + phase));
	vec3 glass = vec3(0.05, 0.12, 0.17);
	vec3 c = mix(glass, jelly, wet);
	c += tint * 0.5 * wet * smoothstep(0.10, 0.0, abs(p.y - level)) * step(fill, 0.98);
	float edge = smoothstep(0.17 + px, 0.0, abs(v - 0.92)) * body;
	c = mix(c, mix(tint, vec3(1.0), 0.35), edge * mix(0.22, 0.60, wet));
	float shine = smoothstep(0.20, 0.03, length((p - vec2(-0.38, 0.05)) * vec2(1.0, 0.55)));
	c += vec3(0.65) * shine * mix(0.15, 1.0, wet);
	c = mix(c, vec3(1.0), flash * 0.75);
	float halo = pow(max(0.0, 1.0 - length(p * vec2(1.0, 0.85)) / 1.75), 2.0) * (0.28 * fill + 0.5 * beat + 0.8 * flash);
	COLOR = vec4(mix(tint, c, body), max(body * mix(0.62, 0.96, wet), halo));
}

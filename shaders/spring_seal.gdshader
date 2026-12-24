shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled;

uniform vec3 tint : source_color;
uniform float petals = 8.0;

float stroke(float distance_to_line, float width) {
	return 1.0 - smoothstep(width, width + max(fwidth(distance_to_line), 0.003), abs(distance_to_line));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float wave = 0.5 + 0.5 * cos(petals * (a + 0.055 * TIME));
	float ring = stroke(r - 0.68, 0.003) + stroke(r - 0.715, 0.002);
	float marks = stroke(r - 0.695, 0.019) * smoothstep(0.89, 0.98, cos(72.0 * a + TIME));
	float lace = stroke(r - 0.55 - 0.105 * cos(petals * a + 0.28 * TIME), 0.0025);
	float leaf = stroke(r - 0.72 - 0.16 * pow(wave, 5.0), 0.003);
	float stars = stroke(abs(r - 0.816) + 0.29 * sqrt(max(0.0,1.0-wave)), 0.048);
	vec3 ink = mix(tint, vec3(1.0,0.66,0.22), 0.68);
	ALBEDO = ink * (ring * 0.58 + marks + stars) + tint * (lace * 0.38 + leaf * 0.43 + 0.11 * exp(-9.0*abs(r-0.66)));
	ALPHA = smoothstep(0.0, 0.34, 0.8 - p.y) * (0.68 + 0.16 * sin(1.4 * TIME));
	// Never below black: the glow would make a flash of it.
	ALBEDO = max(ALBEDO, vec3(0.0));
}

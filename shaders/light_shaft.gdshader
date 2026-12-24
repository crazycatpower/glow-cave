shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

// Volumetric cave ceiling light shaft with subtle animated caustic ray bands & soft edges.
uniform vec4 shaft_color : source_color = vec4(0.48, 0.86, 1.0, 0.16);
uniform float shimmer : hint_range(0.0, 1.0) = 0.28;
uniform float seed_offset = 0.0;

void fragment() {
	// UV.x = 0..1 across beam width, UV.y = 0 at ceiling source .. 1 at floor fadeout.
	float x_centered = abs(UV.x * 2.0 - 1.0);
	float edge_x = pow(clamp(1.0 - x_centered, 0.0, 1.0), 1.85);
	float fade_top = smoothstep(0.0, 0.08, UV.y);
	float fade_bot = pow(clamp(1.0 - UV.y, 0.0, 1.0), 1.45);

	// Delicate internal god-ray streaks drifting slowly in cave air.
	float ray_coord = UV.x * 9.0 - UV.y * 1.2 + seed_offset;
	float rays = 0.72
		+ 0.18 * sin(ray_coord * 2.4 + TIME * 0.42)
		+ 0.10 * sin(ray_coord * 5.3 - TIME * 0.68);
	float breathe = 1.0 - shimmer * 0.35 + shimmer * 0.35 * sin(TIME * 0.55 + seed_offset) * cos(TIME * 0.23 + seed_offset * 1.7);

	// Softly fade when camera looks nearly edge-on.
	float ndotv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float view_fade = smoothstep(0.08, 0.45, ndotv);

	float a = edge_x * fade_top * fade_bot * rays * breathe * view_fade * shaft_color.a;
	ALBEDO = shaft_color.rgb * a;
	// Never below black: the glow would make a flash of it.
	ALBEDO = max(ALBEDO, vec3(0.0));
}

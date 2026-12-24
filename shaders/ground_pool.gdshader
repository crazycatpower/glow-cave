shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

// Soft glowing ground contact pool under the slime (no hard disc edge).
uniform vec4 pool_color : source_color = vec4(0.28, 0.95, 0.48, 0.34);
uniform float intensity = 1.0;

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float falloff = exp(-r * r * 3.8) * smoothstep(1.0, 0.2, r);
	float ring = smoothstep(0.08, 0.0, abs(r - (0.62 + 0.05 * sin(TIME * 2.4)))) * 0.22 * smoothstep(1.0, 0.5, r);
	float a = (falloff + ring) * pool_color.a * intensity;
	ALBEDO = pool_color.rgb * a * 2.4;
	// Never below black: the glow would make a flash of it.
	ALBEDO = max(ALBEDO, vec3(0.0));
}

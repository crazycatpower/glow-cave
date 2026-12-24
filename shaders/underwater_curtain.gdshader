shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

// Animated underwater depth volume with vertical light-ray curtains & smooth depth falloff.
uniform vec3 top_color : source_color = vec3(0.09, 0.48, 0.58);
uniform vec3 mid_color : source_color = vec3(0.03, 0.18, 0.28);
uniform vec3 ray_color : source_color = vec3(0.32, 0.95, 1.05);

uniform sampler2D swell : hint_default_black, filter_linear, repeat_disable;  // height along x
uniform vec2 span = vec2(0.0, 1.0);

varying vec3 v_world_pos;
varying float v_swell;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_swell = textureLod(swell, vec2((v_world_pos.x - span.x) / span.y, 0.5), 0.0).r;
	VERTEX.y += v_swell * pow(1.0 - UV.y, 3.0);
}

void fragment() {
	// UV.y = 0 at water surface, 1 at lake bed.
	float depth_u = clamp(UV.y, 0.0, 1.0);
	float edge_x = smoothstep(0.0, 0.05, UV.x) * smoothstep(1.0, 0.95, UV.x);
	float fade_y = pow(1.0 - depth_u, 1.35);

	// Shimmering underwater sunbeams refracted below the ripples.
	float x = v_world_pos.x;
	float rays = 0.5 + 0.30 * sin(x * 1.9 + TIME * 1.4 - depth_u * 2.2)
		+ 0.20 * sin(x * 3.7 - TIME * 1.9 + depth_u * 1.5);
	rays += v_swell * 1.4;  // a crest gathers the light under it, a trough scatters it
	float caustic_band = smoothstep(0.55, 0.96, rays) * pow(1.0 - depth_u, 1.8);
	float surface_rim = exp(-depth_u * 9.0);

	vec3 col = mix(top_color, mid_color, smoothstep(0.0, 0.72, depth_u));
	col += ray_color * (caustic_band * 0.28 + surface_rim * 0.34);
	float alpha = (0.56 * fade_y + surface_rim * 0.20) * edge_x;
	ALBEDO = col;
	ALPHA = clamp(alpha, 0.0, 0.82);
	// Never below black: the glow would make a flash of it.
	ALBEDO = max(ALBEDO, vec3(0.0));
}

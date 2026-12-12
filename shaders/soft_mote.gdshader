shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

// Soft radial bioluminescent spore / firefly mote shader (eliminates square quad edges).
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float core_sharpness : hint_range(1.0, 12.0) = 5.5;
uniform float halo_strength : hint_range(0.0, 2.0) = 0.65;
uniform bool flowing = false;

void vertex() {
	if (flowing) {
		float wave = 0.5 + 0.5 * cos(6.283185 * (INSTANCE_CUSTOM.x - TIME * 0.54));
		COLOR.a *= 0.12 + 0.88 * pow(wave, 3.0);
	}
	// Spherical billboard preserving particle scale & vertex color.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(normalize(INV_VIEW_MATRIX[0].xyz) * length(MODEL_MATRIX[0].xyz), 0.0),
		vec4(normalize(INV_VIEW_MATRIX[1].xyz) * length(MODEL_MATRIX[1].xyz), 0.0),
		vec4(normalize(INV_VIEW_MATRIX[2].xyz) * length(MODEL_MATRIX[2].xyz), 0.0),
		MODEL_MATRIX[3]
	);
}

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r = length(uv);
	if (r > 1.0) {
		discard;
	}
	float falloff = max(1.0 - r, 0.0);
	float core = exp(-r * r * core_sharpness);
	float halo = falloff * falloff * halo_strength;
	float intensity = (core + halo) * falloff;
	vec3 col = COLOR.rgb * tint.rgb;
	// Brighter warm-white center inside each glowing mote.
	col = mix(col, col * 1.45 + vec3(0.22), core * 0.55);
	ALBEDO = col * intensity * COLOR.a * tint.a;
}

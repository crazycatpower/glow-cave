shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

// Soft radial bioluminescent spore / firefly mote shader (eliminates square quad edges).
#include "res://shaders/air.gdshaderinc"
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float core_sharpness : hint_range(1.0, 12.0) = 5.5;
uniform float halo_strength : hint_range(0.0, 2.0) = 0.65;
uniform float lean = 0.35;  // how much of its hue it takes from the air around it
uniform bool flowing = false;
uniform float drift = 0.0;  // how far it wanders round its place
uniform bool steady = false;  // burns on through the held breath, whatever the cave does

void vertex() {
	if (flowing) {
		float wave = 0.5 + 0.5 * cos(6.283185 * (INSTANCE_CUSTOM.x - TIME * 0.54));
		COLOR.a *= 0.12 + 0.88 * pow(wave, 3.0);
	}
	COLOR.a *= steady ? 1.0 / (1.0 + 0.24 * min(cave_awake, 0.0)) : max(0.2, 1.0 + 1.3 * min(cave_light(MODEL_MATRIX[3].xy), 1.5));
	// Spherical billboard preserving particle scale & vertex color.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(normalize(INV_VIEW_MATRIX[0].xyz) * length(MODEL_MATRIX[0].xyz), 0.0),
		vec4(normalize(INV_VIEW_MATRIX[1].xyz) * length(MODEL_MATRIX[1].xyz), 0.0),
		vec4(normalize(INV_VIEW_MATRIX[2].xyz) * length(MODEL_MATRIX[2].xyz), 0.0),
		MODEL_MATRIX[3]
	);
	if (drift > 0.0) {
		vec3 at = MODEL_MATRIX[3].xyz;
		MODELVIEW_MATRIX[3].xy += drift * vec2(sin(TIME * 0.7 + at.y * 1.9 + at.z * 9.0), sin(TIME * 0.9 + at.x * 0.55) + 0.5 * sin(TIME * 1.6 + at.z * 17.0));
	}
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
	vec3 col = in_air(COLOR.rgb * tint.rgb, lean);
	// Brighter warm-white center inside each glowing mote.
	col = mix(col, col * 1.45 + cave_air() * 0.5, core * 0.55);
	ALBEDO = col * intensity * COLOR.a * tint.a;
	// Never below black: the glow would make a flash of it.
	ALBEDO = max(ALBEDO, vec3(0.0));
}

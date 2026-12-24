shader_type spatial;
render_mode cull_disabled;

// Abyss lotus: dusky petals, veined, that only light up along their tips.
#include "res://shaders/air.gdshaderinc"
uniform vec3 tint = vec3(0.95, 0.45, 1.35);
varying vec3 v_obj;
varying vec3 v_n;
varying float v_lit;

void vertex() {
	NORMAL = unit(NORMAL);
	v_obj = VERTEX;
	v_n = unit(MODEL_NORMAL_MATRIX * NORMAL);
	v_lit = cave_light(MODEL_MATRIX[3].xy);
	VERTEX += inverse(mat3(MODEL_MATRIX)) * cave_shift(MODEL_MATRIX[3].xyz, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
}

void fragment() {
	float r = length(v_obj.xz) / 0.42;
	float u = clamp(v_obj.y / 0.34, 0.0, 1.0);
	float a = atan(v_obj.z, v_obj.x);
	float vein = pow(abs(cos(a * 16.0)), 10.0) * (1.0 - u * 0.6);
	float key = abs(dot(unit(v_n), normalize(vec3(-0.5, 0.5, 0.7))));
	vec3 petal = mix(tint * vec3(0.05, 0.05, 0.10), tint * vec3(0.24, 0.20, 0.26), u);
	petal = in_air(petal, 0.3) * 0.85;
	ALBEDO = petal;
	ROUGHNESS = 0.6;
	EMISSION = petal * (0.15 + 0.7 * key) + in_air(tint, 0.25) * 0.75 * (vein * 0.10 + smoothstep(0.80, 1.0, u) * 0.30 + smoothstep(0.25, 0.0, r) * 0.35) * (1.0 + 1.6 * v_lit);
	// Never below black: the glow would make a flash of it.
	ALBEDO = max(ALBEDO, vec3(0.0));
	EMISSION = max(EMISSION, vec3(0.0));
}

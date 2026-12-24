shader_type spatial;
render_mode cull_back;

// Briar: black bark whose thorns redden and burn only toward the point (COLOR.r = 0..1).
#include "res://shaders/air.gdshaderinc"
uniform vec3 tint = vec3(0.92, 0.14, 0.34);
uniform float pulse = 1.0;
varying vec3 v_obj;
varying vec3 v_n;

void vertex() {
	NORMAL = unit(NORMAL);
	v_obj = VERTEX;
	v_n = unit(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = unit(v_n);
	float t = clamp(COLOR.r, 0.0, 1.0);  // edges can overshoot, and pow() of a negative is no colour
	float grain = 0.5 + 0.5 * sin(v_obj.y * 34.0 + v_obj.x * 21.0 + sin(v_obj.x * 9.0) * 3.0);
	float key = clamp(dot(n, normalize(vec3(-0.45, 0.6, 0.66))), 0.0, 1.0);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	vec3 tint2 = in_air(tint, 0.16) * 0.86;
	vec3 bark = mix(vec3(0.020, 0.008, 0.018), vec3(0.085, 0.030, 0.060), grain * 0.7);
	vec3 thorn = mix(bark, tint2 * vec3(0.30, 0.18, 0.28), smoothstep(0.05, 0.6, t));
	ALBEDO = thorn;
	ROUGHNESS = mix(0.8, 0.3, t);
	EMISSION = thorn * (0.12 + 0.7 * key)
		+ tint2 * (0.10 * rim + (0.10 + 0.55 * key) * t * t * pulse)
		+ mix(tint2, vec3(1.0, 0.75, 0.85), 0.35) * pow(t, 7.0) * 0.8 * pulse;
	// Never below black: the glow would make a flash of it.
	ALBEDO = max(ALBEDO, vec3(0.0));
	EMISSION = max(EMISSION, vec3(0.0));
}

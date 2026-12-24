shader_type spatial;
render_mode cull_back;

// Stalk of a giant mushroom: fibrous, dark in the ground, lit from above by its cap.
#include "res://shaders/air.gdshaderinc"
uniform vec3 tint = vec3(0.45, 0.42, 0.85);
uniform float height = 0.6;  // of the mesh, in its own units
uniform bool own_cap = false;  // its cap is a separate instance: follow point by point, so they meet
uniform float grand = 0.0;  // 1 = the wall of a house
varying vec3 v_obj;
varying vec3 v_n;
varying float v_lit;

void vertex() {
	NORMAL = unit(NORMAL);
	v_obj = VERTEX;
	v_n = unit(MODEL_NORMAL_MATRIX * NORMAL);
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_lit = cave_light(at.xy);
	VERTEX += inverse(mat3(MODEL_MATRIX)) * cave_shift(own_cap ? vec3(at.xy, MODEL_MATRIX[3].z) : MODEL_MATRIX[3].xyz, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
}

void fragment() {
	vec3 n = unit(v_n);
	float u = clamp(v_obj.y / height, 0.0, 1.0);
	float a = atan(v_obj.z, v_obj.x);
	float fibre = 0.5 + 0.5 * sin(a * 16.0 + sin(u * 11.0 + a * 2.0) * 1.3);
	float mottle = 0.5 + 0.5 * sin(u * 26.0 + sin(a * 3.0) * 2.0);
	float key = clamp(dot(n, normalize(vec3(-0.5, 0.35, 0.78))), 0.0, 1.0);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
	vec3 flesh = mix(vec3(0.030, 0.034, 0.070), vec3(0.20, 0.20, 0.34), 0.25 + 0.45 * fibre + 0.15 * mottle);
	flesh *= 0.40 + 0.60 * smoothstep(0.0, 0.5, u);
	flesh = in_air(flesh, 0.5) * 0.8;
	ALBEDO = flesh;
	ROUGHNESS = 0.78;
	EMISSION = flesh * (0.08 + 0.45 * key)
		+ in_air(tint, 0.4) * (rim * 0.10 + smoothstep(0.62, 1.0, u) * 0.16 * (0.5 + 0.5 * fibre))
		+ (flesh * 0.7 + cave_spark() * fibre * 0.05) * v_lit;
	if (grand > 0.5) {
		// Old bark-like flesh: strands that cross and part, dark between them, moss climbing up.
		float net = abs(sin(a * 9.0 + 0.9 * sin(v_obj.y * 1.3) + 0.4 * sin(v_obj.y * 3.7 + a * 2.0)));
		float net2 = abs(sin(a * 13.0 - 0.8 * sin(v_obj.y * 1.0 + 2.0) + 0.3 * sin(v_obj.y * 4.3)));
		float groove = smoothstep(0.0, 0.34, net) * (0.55 + 0.45 * smoothstep(0.0, 0.28, net2));
		float moss = smoothstep(0.42, 0.05, u + 0.10 * sin(a * 5.0) + 0.06 * sin(a * 11.0 + 1.0));
		vec3 green = in_air(vec3(0.05, 0.20, 0.12), 0.45);
		ALBEDO = mix(ALBEDO, green, 0.7 * moss) * (0.30 + 0.80 * groove);
		EMISSION = mix(EMISSION, green * (0.10 + 0.5 * key), 0.7 * moss) * (0.18 + 0.85 * groove);
		// The roof keeps the light off the upper wall.
		float shade = smoothstep(1.02, 0.70, u);
		ALBEDO *= 0.35 + 0.65 * shade;
		EMISSION *= 0.45 + 0.55 * shade;
	}
	// Never below black: the glow would make a flash of it.
	ALBEDO = max(ALBEDO, vec3(0.0));
	EMISSION = max(EMISSION, vec3(0.0));
}

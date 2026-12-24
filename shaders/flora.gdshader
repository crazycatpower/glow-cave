shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;

// Every small plant of the cave (moss, roots, stems, bells, little caps): painted like the
// ferns around it, dark underneath and lit from the upper left, in the zone's own air.
#include "res://shaders/air.gdshaderinc"
uniform vec3 tint = vec3(0.20, 0.50, 0.45);
uniform float glow = 0.0;                       // light of its own
uniform float lean : hint_range(0.0, 1.0) = 0.45;  // how far the zone's air takes it over
uniform float dark : hint_range(0.0, 1.0) = 0.35;  // brightness of the shaded side
uniform float follow = 1.0;                     // 1: grows on the rock and moves with its outline; 0: part of a prop
varying vec3 v_n;
varying vec3 v_wp;
varying float v_lit;

void vertex() {
	NORMAL = unit(NORMAL);
	v_n = unit(MODEL_NORMAL_MATRIX * NORMAL);
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_lit = cave_light(v_wp.xy);
	VERTEX += inverse(mat3(MODEL_MATRIX)) * follow * cave_shift(MODEL_MATRIX[3].xyz, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
}

void fragment() {
	// Which side faces the camera, asked of the surface itself: a creature that turns
	// round by mirroring itself would get FRONT_FACING the wrong way.
	vec3 geo = cross(dFdx(v_wp), dFdy(v_wp));
	vec3 to_eye = CAMERA_POSITION_WORLD - v_wp;
	bool outside = dot(geo, v_n) * dot(geo, to_eye) >= 0.0;
	vec3 n = unit(outside ? v_n : -v_n);
	float key = clamp(dot(n, normalize(vec3(-0.45, 0.70, 0.55))) * 0.6 + 0.4, 0.0, 1.0);
	float mottle = 0.5 + 0.5 * sin(v_wp.x * 5.1 + sin(v_wp.y * 7.3 + v_wp.z * 3.0) * 1.7);
	float rim = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.5);
	vec3 col = in_air(tint, lean);
	col *= mix(dark, 1.0, key * key) * (0.86 + 0.22 * mottle);
	ALBEDO = col;
	ROUGHNESS = 0.85;
	EMISSION = col * (0.10 + glow * (0.35 + 0.65 * key)) + cave_air() * rim * 0.07
		+ (col * 1.1 + cave_spark() * (0.030 + 0.10 * rim)) * v_lit;
	// Never below black: the glow would make a flash of it.
	ALBEDO = max(ALBEDO, vec3(0.0));
	EMISSION = max(EMISSION, vec3(0.0));
}

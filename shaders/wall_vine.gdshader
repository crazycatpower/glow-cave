shader_type spatial;
render_mode cull_disabled, unshaded;

// The climber that grows wherever the slime can climb. Its leaves lift and its small flowers
// open when the slime comes by, or when a wave of light goes through the cave.
// COLOR: r base..tip of a leaf or petal, g 0 stem / 0.5 leaf / 1 flower, b its own number.
// UV, UV2.x: the point it is fixed at.
#include "res://shaders/air.gdshaderinc"
uniform vec3 leaf_tint = vec3(0.10, 0.42, 0.34);
uniform vec3 bloom_tint = vec3(0.55, 1.0, 0.95);
varying vec3 v_n;
varying vec3 v_wp;
varying float v_open;
varying float v_lit;

void vertex() {
	NORMAL = unit(NORMAL);
	vec3 pin = vec3(UV, UV2.x);
	vec3 at = (MODEL_MATRIX * vec4(pin, 1.0)).xyz;
	vec2 off = at.xy - slime_light.zw;
	v_lit = cave_light(at.xy);
	float open = clamp(exp(-dot(off, off) * 0.11) * 1.35 + v_lit * 1.2, 0.0, 1.0);
	// Neighbours follow one after another.
	open = smoothstep(COLOR.b * 0.45, 0.55 + COLOR.b * 0.45, open);
	v_open = open;
	vec3 arm = VERTEX - pin;
	if (COLOR.g > 0.75) {
		arm *= mix(0.42, 1.0, open);
		arm.z += COLOR.r * COLOR.r * mix(0.10, 0.02, open);  // folded forward while it sleeps
	} else if (COLOR.g > 0.25) {
		float breath = sin(TIME * (0.9 + COLOR.b * 0.6) + at.x * 1.3 + at.y * 0.9 + COLOR.b * 6.0);
		float a = 0.07 * breath + 0.38 * open * (arm.x < 0.0 ? -1.0 : 1.0);
		arm.xy = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * arm.xy;
	}
	VERTEX = pin + arm;
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_n = unit(MODEL_NORMAL_MATRIX * NORMAL);
	VERTEX += inverse(mat3(MODEL_MATRIX)) * cave_shift(MODEL_MATRIX[3].xyz, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
}

void fragment() {
	vec3 n = unit(v_n);
	n *= n.z < 0.0 ? -1.0 : 1.0;
	float t = clamp(COLOR.r, 0.0, 1.0);
	float rnd = clamp(COLOR.b, 0.0, 1.0);
	float key = clamp(dot(n, normalize(vec3(-0.50, 0.66, 0.56))) * 0.65 + 0.35, 0.0, 1.0);
	vec3 air = cave_air();
	vec3 leaf = in_air(leaf_tint, 0.5) * mix(0.55, 1.0, rnd);
	vec3 c;
	if (COLOR.g > 0.75) {
		vec3 bloom = mix(in_air(bloom_tint, 0.35), cave_spark(), 0.45);
		c = bloom * mix(0.10, 0.62, v_open) * mix(1.25, 0.55, t) + vec3(0.9, 1.0, 0.95) * pow(1.0 - t, 3.0) * 0.55 * v_open;
	} else if (COLOR.g > 0.25) {
		c = leaf * (0.10 + 0.62 * key * key) * mix(0.45, 1.15, t) + air * 0.10 * pow(t, 3.0) * key;
		c += leaf * (0.18 + 0.42 * t) * v_open * (0.35 + 0.65 * key);
	} else {
		c = mix(vec3(0.010, 0.016, 0.018), air, 0.10) * (0.35 + 1.1 * key) + leaf * 0.10 * v_open;
	}
	ALBEDO = max(c, vec3(0.0));
}

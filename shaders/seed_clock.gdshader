shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, skip_vertex_transform, fog_disabled, shadows_disabled;

// A floating seed head: hundreds of hairs of light round a seed, each with a star of down at
// its end. NORMAL = where the hair points, UV = (along it, side -1..1), COLOR = (chance, tip?).
#include "res://shaders/air.gdshaderinc"
uniform vec3 tint = vec3(0.45, 1.20, 1.10);
uniform float radius = 0.66;
uniform float open = 1.0;     // 0 = drawn in, 1 = full
uniform float held = 0.0;     // the slime has it in its arms
varying float v_along;
varying float v_side;
varying float v_tip;
varying float v_luck;
varying float v_lit;
varying float v_out;
varying vec2 v_star;

void vertex() {
	v_luck = COLOR.r;
	v_tip = COLOR.g;
	v_along = UV.x;
	v_side = UV.y;
	v_star = UV2;
	float grown = clamp(open * 1.35 - v_luck * 0.35, 0.0, 1.0);
	vec3 dir = unit(NORMAL);
	float sway = sin(TIME * 1.3 + v_luck * 40.0) * 0.05 + 0.04 * sin(TIME * 0.7 + dir.y * 3.0);
	vec3 to = unit(dir + vec3(sway, 0.05 * cos(TIME * 0.9 + v_luck * 25.0), 0.0) * UV.x);
	float far = mix(0.09, radius * (0.86 + 0.20 * v_luck) * (0.97 + 0.03 * sin(TIME * 1.1)), UV.x) * grown * (1.0 + 0.95 * held);
	vec3 root = (MODELVIEW_MATRIX * vec4(to * far, 1.0)).xyz;
	vec3 along = mat3(MODELVIEW_MATRIX) * to;
	if (v_tip > 0.5) {
		float size = (0.050 + 0.035 * fract(v_luck * 7.0)) * grown;
		root.xy += UV2 * size;
	} else {
		vec2 side = vec2(-along.y, along.x);
		side = length(side) > 0.001 ? normalize(side) : vec2(1.0, 0.0);
		// Never thinner than a pixel or so, or it would flicker.
		float w = max(0.0065, 0.75 * -root.z * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y));
		root.xy += side * UV.y * w;
	}
	v_out = length((mat3(MODELVIEW_MATRIX) * to * far).xy);
	v_lit = cave_light(MODEL_MATRIX[3].xy);
	VERTEX = root;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec3 hue = mix(in_air(tint, 0.35), cave_spark(), 0.35);
	float breath = 0.82 + 0.18 * sin(TIME * 1.6 + v_luck * 6.0);
	float power = (0.9 + 0.7 * max(v_lit, 0.0) + 0.8 * held) * breath;
	power *= mix(1.0, smoothstep(0.42, 0.80, v_out), held);  // never across its face
	if (v_tip > 0.5) {
		// A star of six fine hairs with a bright middle.
		float r = length(v_star);
		float a = atan(v_star.y, v_star.x) + v_luck * 6.0;
		float ray = pow(abs(cos(a * 3.0)), 10.0) * smoothstep(1.0, 0.1, r);
		float mid = exp(-r * r * 16.0);
		ALBEDO = max(hue * (ray * 0.42 + mid * 0.95) * power, vec3(0.0));
	} else {
		float edge = 1.0 - v_side * v_side;
		ALBEDO = max(hue * edge * mix(0.05, 0.16, smoothstep(0.0, 0.45, v_along)) * mix(1.0, 0.7, v_along) * power, vec3(0.0));
	}
	ALPHA = 1.0;
}

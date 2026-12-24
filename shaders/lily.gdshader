shader_type spatial;
render_mode cull_disabled, unshaded;

// Water lilies: they ride on the pool's own waves, their long stems hang down to the bed.
// COLOR: r base..tip (centre..rim), g 0 stem / 0.5 leaf / 1 petal, b own number.
// UV.y: how much of the surface's movement reaches it, UV.x: height above the water of a petal's foot.
#include "res://shaders/air.gdshaderinc"
uniform sampler2D swell : hint_default_black, filter_linear, repeat_disable;
uniform vec2 span = vec2(0.0, 1.0);
varying vec3 v_n;
varying vec3 v_wp;
varying float v_lit;

void vertex() {
	NORMAL = unit(NORMAL);
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float wave = sin(wp.x * 2.0 + TIME * 2.1) * 0.036 + cos(wp.z * 2.7 - TIME * 1.7) * 0.022;
	wave += textureLod(swell, vec2((wp.x - span.x) / span.y, 0.5), 0.0).r * (1.0 - 0.09 * abs(wp.z));
	VERTEX.y += wave * UV.y;
	float hang = UV.y * (1.0 - UV.y) * 4.0 * (1.0 - step(0.25, COLOR.g));
	VERTEX.x += hang * 0.10 * sin(TIME * 0.7 + COLOR.b * 6.3 + UV.y * 3.0);
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_n = unit(MODEL_NORMAL_MATRIX * NORMAL);
	v_lit = cave_light(wp.xy);
}

void fragment() {
	vec3 n = unit(v_n);
	n *= dot(n, CAMERA_POSITION_WORLD - v_wp) < 0.0 ? -1.0 : 1.0;
	float t = clamp(COLOR.r, 0.0, 1.0);
	float key = clamp(dot(n, normalize(vec3(-0.40, 0.75, 0.52))) * 0.6 + 0.4, 0.0, 1.0);
	vec3 air = cave_air();
	vec3 c;
	if (COLOR.g > 0.75) {
		// Ivory petals with a warm heart, like the great ones far off in the painting.
		c = mix(vec3(0.95, 0.72, 0.38), vec3(0.62, 0.80, 0.78), smoothstep(0.05, 0.55, t)) * (0.16 + 0.62 * key * key);
		c += vec3(1.0, 0.75, 0.35) * pow(1.0 - t, 4.0) * 0.35;
		c = in_air(c, 0.22) + vec3(0.75, 0.95, 0.95) * v_lit * 0.30 * (0.4 + 0.6 * t);
	} else if (COLOR.g > 0.25) {
		// Smooth, not cut from facets: a soft hollow with veins running out to the rim.
		vec3 leaf = in_air(vec3(0.07, 0.36, 0.20), 0.30) * mix(0.60, 0.95, COLOR.b);
		c = leaf * (0.14 + 0.85 * key * key) * mix(0.65, 1.0, t);
		c += mix(air, vec3(0.45, 0.9, 0.75), 0.4) * smoothstep(0.93, 1.0, t) * 0.16;  // the wet rim
		float vein = pow(0.5 + 0.5 * cos(UV.x * 44.0), 10.0) * smoothstep(0.05, 0.3, t);
		c *= 1.0 + 0.45 * vein;
		c += leaf * v_lit * 0.8;
	} else {
		c = mix(vec3(0.012, 0.030, 0.026), air, 0.16) * (0.4 + 0.9 * key) * mix(0.55, 1.2, UV.y) + air * v_lit * 0.10;
	}
	ALBEDO = max(c, vec3(0.0));
}

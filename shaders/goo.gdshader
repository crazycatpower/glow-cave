shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

#include "air.gdshaderinc"

// A drop of the slime on its own: clear jelly like the body, with a little of its light
// left inside, a dark skin and a wet edge. `pool` = lying flat, its light going out.
uniform float pool : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_n;

void vertex() {
	v_n = unit(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = unit(NORMAL);
	float face = clamp(dot(n, normalize(VIEW)), 0.0, 1.0);
	float edge = pow(1.0 - face, 2.4);
	float shine = pow(max(dot(n, vec3(-0.45, 0.62, 0.64)), 0.0), 40.0);
	float up = smoothstep(-0.4, 0.9, v_n.y);
	vec3 c = mix(vec3(0.010, 0.105, 0.050), vec3(0.075, 0.52, 0.21), face * face);
	c = in_air(c, 0.12);
	c += mix(vec3(0.16, 0.62, 0.28), cave_air(), 0.35) * edge * (0.25 + 0.75 * up);
	c += vec3(0.75, 0.95, 0.85) * shine * mix(0.55, 0.25, pool);
	c *= mix(1.0, 0.62, pool);
	ALBEDO = max(c, vec3(0.0));
	ALPHA = mix(mix(0.70, 0.96, edge), 0.72, pool);
}

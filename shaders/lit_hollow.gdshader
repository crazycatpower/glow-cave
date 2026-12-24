shader_type spatial;
render_mode unshaded, cull_disabled;

// A hollow somebody left a light in: warm at the bottom where the light stands, running
// out into brown dark toward the lip, breathing a little.
#include "res://shaders/air.gdshaderinc"
uniform vec3 centre = vec3(0.0);  // of the hollow, in the mesh's own units
uniform vec2 size = vec2(0.46, 0.66);
varying vec3 v_p;

void vertex() {
	v_p = VERTEX;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * cave_shift(MODEL_MATRIX[3].xyz, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
}

void fragment() {
	vec2 p = (v_p.xy - centre.xy) / size;
	float lamp = exp(-dot(p - vec2(0.05, -0.38), p - vec2(0.05, -0.38)) * 2.6);
	float lip = smoothstep(1.0, 0.45, length(p));
	float breath = 0.92 + 0.08 * sin(TIME * 1.3 + centre.y * 9.0) * sin(TIME * 2.1);
	vec3 col = mix(vec3(0.050, 0.022, 0.016), vec3(0.46, 0.17, 0.04), lip * (0.30 + 0.70 * lamp));
	col += vec3(0.85, 0.50, 0.17) * lamp * lamp * lip * 0.75;
	ALBEDO = in_air(col, 0.12) * breath;
	// Never below black: the glow would make a flash of it.
	ALBEDO = max(ALBEDO, vec3(0.0));
}

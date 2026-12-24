shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// Dust knocked loose: a soft torn cloud in the zone's own air.
#include "res://shaders/air.gdshaderinc"

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(normalize(INV_VIEW_MATRIX[0].xyz) * length(MODEL_MATRIX[0].xyz), 0.0),
		vec4(normalize(INV_VIEW_MATRIX[1].xyz) * length(MODEL_MATRIX[1].xyz), 0.0),
		vec4(normalize(INV_VIEW_MATRIX[2].xyz) * length(MODEL_MATRIX[2].xyz), 0.0),
		MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float a = atan(p.y, p.x);
	float r = length(p) * (1.0 + 0.14 * sin(a * 3.0 + NODE_POSITION_WORLD.x) + 0.08 * sin(a * 7.0));
	ALBEDO = in_air(COLOR.rgb, 0.5) * (0.75 - 0.35 * p.y);
	ALPHA = COLOR.a * 0.55 * pow(max(0.0, 1.0 - r), 1.4);
	// Never below black: the glow would make a flash of it.
	ALBEDO = max(ALBEDO, vec3(0.0));
}

shader_type spatial;
render_mode unshaded, cull_disabled;

// Petal or fruit skin with a light inside it: warm and thin near the light, cool and dusky
// away from it. Ribs run up the skin; they stand dark against the light and carry a thread
// of it up into the dusk.
#include "res://shaders/air.gdshaderinc"
uniform vec3 dusk = vec3(0.075, 0.080, 0.230);
uniform vec3 ember = vec3(1.0, 0.60, 0.24);
uniform float light_y = -0.8;   // where the light sits, in the mesh's own height
uniform float reach = 1.2;      // how far up the skin it carries
uniform float ribs = 5.0;
uniform float glow = 1.0;
uniform float follow = 0.0;     // 1: stands off the play line, moves with the rock around it
varying vec3 v_obj;
varying vec3 v_n;

void vertex() {
	v_obj = VERTEX;
	v_n = unit(MODEL_NORMAL_MATRIX * NORMAL);
	if (follow > 0.0) {
		VERTEX += inverse(mat3(MODEL_MATRIX)) * cave_shift(MODEL_MATRIX[3].xyz, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	}
}

void fragment() {
	float h = max(v_obj.y - light_y, 0.0) / reach;
	float a = atan(v_obj.z, v_obj.x);
	float lamp = exp(-h * h * 2.4) * (0.90 + 0.10 * sin(TIME * 1.4 + v_obj.x));
	vec3 n = unit(v_n) * (FRONT_FACING ? 1.0 : -1.0);
	float key = clamp(dot(n, normalize(vec3(-0.45, 0.62, 0.64))), 0.0, 1.0);
	float edge = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	float rib = pow(abs(cos(a * ribs * 0.5)), 40.0);
	float fine = pow(abs(cos(a * ribs * 2.5 + 0.5 * sin(v_obj.y * 5.0))), 14.0);
	vec3 skin = in_air(dusk, 0.30) * (0.45 + 1.1 * key + 0.5 * edge * edge);
	// Light through the skin: strongest where we look straight through it.
	float through = lamp * (0.40 + 0.60 * (1.0 - edge));
	vec3 col = mix(skin, ember * (0.42 + 0.75 * through), clamp(through * 1.15, 0.0, 1.0));
	col *= 1.0 - lamp * (0.38 * rib + 0.16 * fine);
	col += ember * (rib * 0.50 + fine * 0.10) * (1.0 - lamp) * exp(-h * 1.1);
	if (!FRONT_FACING) {
		col = ember * (0.50 + 0.85 * lamp) * (1.0 - 0.25 * fine);
	}
	ALBEDO = max(col, vec3(0.0)) * glow;
	// Never below black: the glow would make a flash of it.
	ALBEDO = max(ALBEDO, vec3(0.0));
}

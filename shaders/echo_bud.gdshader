shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

// A flower of light that keeps an echo: petals clear as glass with bright veins and rims, and
// inside them a drop where the light goes round and round.
#include "res://shaders/air.gdshaderinc"
uniform vec3 tint = vec3(0.45, 1.35, 1.45);
uniform float core = 0.0;  // 1 = the drop in the middle
uniform float open = 0.0;
uniform float boost = 1.0;  // shines through a cave that holds its breath
varying vec3 v_o;

void vertex() {
	NORMAL = unit(NORMAL);
	v_o = VERTEX;
}

void fragment() {
	vec3 hue = tint / max(max(tint.r, tint.g), max(tint.b, 0.01));
	vec3 pale = mix(hue, vec3(1.0), 0.55);
	float skin = pow(1.0 - clamp(abs(dot(unit(NORMAL), VIEW)), 0.0, 1.0), 1.6);
	if (core > 0.5) {
		float a = atan(v_o.z, v_o.x);
		float r = length(v_o.xy) / 0.15;
		float swirl = 0.5 + 0.5 * sin(a * 2.0 + v_o.y * 26.0 - TIME * 3.0);
		float mid = exp(-r * r * 2.6);
		ALBEDO = max(hue * (0.22 + 0.42 * swirl * swirl) + pale * (mid * 0.45 + 0.4 * open * mid) + hue * skin * 0.5, vec3(0.0));
		ALPHA = clamp(0.72 + 0.28 * mid + 0.2 * skin, 0.0, 1.0);
	} else {
		float u = clamp(COLOR.r, 0.0, 1.0);
		float side = clamp(COLOR.g, 0.0, 1.0);
		float rim = smoothstep(0.70, 1.0, max(side, smoothstep(0.80, 1.0, u)));
		float vein = pow(0.5 + 0.5 * cos((side * 2.4 - u * 0.9) * 9.0), 10.0) * smoothstep(1.0, 0.5, u);
		float mid = smoothstep(0.10, 0.0, side) * (1.0 - u);
		float shimmer = 0.75 + 0.25 * sin(TIME * 1.7 + u * 5.0);
		ALBEDO = max(hue * (0.20 + 0.30 * (1.0 - u)) + pale * (rim * 0.50 + vein * 0.16 + mid * 0.30) * shimmer, vec3(0.0));
		ALPHA = clamp(0.52 + 0.45 * rim + 0.22 * vein + 0.30 * mid + 0.22 * skin, 0.0, 0.95);
	}
	ALBEDO *= boost;
}

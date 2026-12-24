shader_type spatial;
render_mode unshaded, cull_disabled;

// The living gate of a boss's lair: black roots that shoot out of floor and ceiling and
// knot in the middle. `grow` 0..1 is how far they have come; their growing ends burn.
#include "res://shaders/air.gdshaderinc"
uniform vec3 tint = vec3(0.45, 0.35, 1.0);
uniform float grow = 1.0;
uniform float mid = 0.0;     // height where the two halves meet (own units)
uniform float half_way = 2.0;  // from there to floor and ceiling
varying vec3 v_obj;
varying vec3 v_n;
varying float v_lit;
varying float v_into;  // how far behind its root's growing end

void vertex() {
	NORMAL = unit(NORMAL);
	// Each root grows at its own pace, out to a point.
	vec3 c = vec3(UV, UV2.x);
	float come = clamp(grow * (1.0 + 0.55 * UV2.y), 0.0, 1.0);
	v_into = abs(c.y - mid) - (1.0 - come) * (half_way + 0.7) + come * come * come * 1.6;
	VERTEX = mix(c, VERTEX, smoothstep(0.0, 1.5, v_into));
	v_obj = VERTEX;
	v_n = unit(MODEL_NORMAL_MATRIX * NORMAL);
	v_lit = cave_light((MODEL_MATRIX * vec4(VERTEX, 1.0)).xy);
}

void fragment() {
	if (v_into < 0.0) { discard; }
	float fresh = exp(-max(v_into, 0.0) * 2.6) * smoothstep(1.0, 0.85, grow);

	vec3 n = unit(v_n);
	float t = clamp(COLOR.r, 0.0, 1.0);
	float groove = clamp(COLOR.g / 0.35, 0.0, 1.0);
	float grain = 0.5 + 0.5 * sin(v_obj.y * 5.0 + v_obj.x * 31.0 + sin(v_obj.y * 2.3 + v_obj.z * 6.0) * 2.6);
	float key = clamp(dot(n, normalize(vec3(-0.45, 0.6, 0.66))), 0.0, 1.0);
	float rim = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.6);
	float deep = smoothstep(0.5, -1.3, v_obj.z);  // the light stands behind the tangle
	vec3 hue = in_air(tint, 0.45) * 0.85;
	vec3 bark = mix(vec3(0.007, 0.009, 0.016), vec3(0.030, 0.036, 0.052), grain * 0.55 + groove * 0.45);
	vec3 c = bark * (0.35 + 1.3 * key) + cave_air() * (0.018 + 0.085 * key * key);
	c += mix(hue, cave_air(), 0.4) * rim * (0.16 + 0.30 * deep);
	c += hue * deep * 0.05;
	float beat = 0.86 + 0.14 * sin(TIME * 1.9 + v_obj.y * 1.3);
	c = mix(c, hue * (0.14 + 0.45 * key), smoothstep(0.08, 0.8, t));
	c += mix(hue, vec3(0.85, 0.92, 1.0), 0.35) * pow(t, 5.0) * 0.75 * beat;
	c += hue * v_lit * (0.12 + 0.5 * rim + 0.5 * t);
	c += mix(hue, vec3(0.9, 0.95, 1.0), 0.4 * fresh) * fresh * 0.95;
	ALBEDO = max(c, vec3(0.0));
}

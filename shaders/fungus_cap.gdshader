shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;

// Giant mushroom cap: velvet dome with pale spots, a lit brim and glowing gills below.

#include "res://shaders/air.gdshaderinc"
uniform vec3 tint = vec3(0.75, 0.35, 1.05);
uniform float radius = 0.22;  // of the mesh, in its own units
uniform float spots = 1.0;
uniform float grand = 0.0;  // 1 = the roof of a house: pleated velvet, freckles of light, a lit hem
varying vec3 v_p;
varying vec3 v_n;
varying float v_lit;

float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }

void vertex() {
	NORMAL = unit(NORMAL);
	v_p = VERTEX;
	v_n = unit(MODEL_NORMAL_MATRIX * NORMAL);
	v_lit = cave_light((MODEL_MATRIX * vec4(VERTEX, 1.0)).xy);
	VERTEX += inverse(mat3(MODEL_MATRIX)) * cave_shift(MODEL_MATRIX[3].xyz, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
}

void fragment() {
	vec3 n = unit(v_n);
	float r = length(v_p.xz) / radius;
	float dome = smoothstep(-0.05, 0.9, n.y);
	vec2 q = v_p.xz * 21.0;
	vec2 cell = floor(q);
	vec2 off = vec2(hash(cell), hash(cell + 7.3)) * 0.5 + 0.25;
	float size = 0.10 + 0.20 * hash(cell + 3.1);
	float spot = smoothstep(size, size * 0.6, length(fract(q) - off)) * step(0.35, hash(cell + 1.7)) * dome * spots;
	float gill = 0.5 + 0.5 * sin(atan(v_p.z, v_p.x) * 44.0);
	float below = smoothstep(0.05, -0.35, n.y);
	float rim = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
	vec3 t = in_air(tint, 0.50);
	vec3 skin = mix(t * 0.07, t * 0.27, dome * (1.0 - 0.45 * r));
	ALBEDO = mix(skin, t * 0.45, spot * 0.6);
	EMISSION = skin * 0.35 + t * (spot * 0.16 + rim * 0.14 + smoothstep(0.80, 1.0, r) * 0.12 * (1.0 - below))
		+ t * below * (0.09 + 0.055 * gill * smoothstep(0.1, 0.5, r) + 0.05 * (1.0 - r))
		+ (t * (0.10 * dome + 0.30 * below + 0.35 * spot) + cave_spark() * (0.10 * rim + 0.10 * below * gill)) * v_lit;
	if (grand > 0.5) {
		float a = atan(v_p.z, v_p.x);
		float along = clamp(r, 0.0, 1.0);
		// Pleats run from the crown to the hem and part on their way down.
		float wob = 0.35 * sin(along * 5.0 + a * 3.0);
		float pleat = 0.5 + 0.5 * sin(a * 22.0 + wob * 2.0);
		float fine = 0.5 + 0.5 * sin(a * 61.0 + wob * 5.0 + along * 3.0);
		float ridge = pow(pleat, 3.0) * smoothstep(0.12, 0.6, along);
		float up = 1.0 - below;
		ALBEDO *= mix(1.0, (0.30 + 0.80 * pleat * (0.6 + 0.4 * fine)) * (1.0 - 0.35 * smoothstep(0.5, 0.95, along)), up);
		EMISSION *= mix(1.0, (0.22 + 0.78 * pleat) * (1.0 - 0.60 * smoothstep(0.45, 0.85, along)), up);
		EMISSION += t * ridge * 0.10 * up * (0.4 + 0.6 * along);
		vec2 cell2 = vec2(a * 9.0, along * 11.0);
		vec2 id = floor(cell2);
		vec2 to = fract(cell2) - (vec2(hash(id + 2.0), hash(id + 9.0)) * 0.5 + 0.25);
		to.x *= max(along, 0.15) * 1.2;
		float dot_ = smoothstep(0.17, 0.05, length(to)) * step(0.58, hash(id + 21.0)) * smoothstep(0.15, 0.35, along) * up;
		float blink = 0.55 + 0.45 * sin(TIME * (0.6 + hash(id)) + hash(id + 4.0) * 6.3);
		EMISSION += mix(t, cave_spark(), 0.55) * dot_ * blink * (0.55 + 0.8 * v_lit);
		float hem = smoothstep(0.90, 1.0, along);
		EMISSION += mix(t, cave_spark(), 0.45) * hem * 0.30;
		// Under the roof the gills are lit by whoever still lives here.
		float leaf = pow(0.5 + 0.5 * sin(a * 58.0), 2.0);
		EMISSION += (t * 0.22 + vec3(0.50, 0.24, 0.07) * (1.0 - along)) * below * leaf * (0.45 + 0.55 * along);
		EMISSION *= 1.0 - 0.45 * below * (1.0 - leaf);
	}
	ROUGHNESS = 0.62;
	// Never below black: the glow would make a flash of it.
	ALBEDO = max(ALBEDO, vec3(0.0));
	EMISSION = max(EMISSION, vec3(0.0));
}

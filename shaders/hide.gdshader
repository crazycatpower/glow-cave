shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Living skin for the shadow creatures and the bosses: chitin, horn or a torn veil.
// The pattern lives in object space, so it stays put on parts that move.
// COLOR.r = glowing seam, COLOR.g = worn edge, COLOR.b = loose hem (sways, frays away).
#include "res://shaders/air.gdshaderinc"
uniform vec3 dark : source_color = vec3(0.05, 0.05, 0.12);
uniform vec3 light : source_color = vec3(0.24, 0.28, 0.46);
uniform vec3 sheen : source_color = vec3(0.45, 0.62, 0.95);
uniform vec3 glow_color = vec3(0.35, 0.9, 1.2);
uniform float glow = 0.6;
uniform float veins = 0.0;
uniform float detail = 1.0;
uniform float gloss = 0.5;
uniform float sway = 0.0;     // whips the far end of a tube that hangs from its origin
uniform float hem = 0.0;      // how far loose hems wave
uniform float phase = 0.0;
uniform float inside = 0.4;   // brightness of the side that faces in
uniform float moss = 0.0;     // grows over whatever faces up
uniform float threat = 0.0;   // an edge of thorn red: what hurts looks like what hurts
uniform vec2 turned = vec2(0.0);  // x: world x the change has reached, y: which way it runs (0 = not at all)
uniform vec3 moss_color : source_color = vec3(0.14, 0.42, 0.33);

varying vec3 v_obj;
varying vec3 v_wn;
varying vec3 v_wp;
varying float v_far;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x),
			mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x),
			mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	NORMAL = unit(NORMAL);
	v_obj = VERTEX + vec3(20.0);
	float l = length(VERTEX);
	v_far = l;
	float t = TIME * 2.1 + phase;
	VERTEX.x += sway * l * l * 0.11 * sin(t - l * 2.3);
	VERTEX.z += sway * l * l * 0.06 * cos(t * 0.8 - l * 2.0);
	float w = COLOR.b * COLOR.b * hem;
	float a = atan(VERTEX.z, VERTEX.x);
	VERTEX.y += w * 0.16 * sin(a * 3.0 + t);
	VERTEX.xz *= 1.0 + w * 0.11 * sin(a * 5.0 - t * 1.3);
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wn = unit(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 mark = clamp(COLOR.rgb, 0.0, 1.0);
	vec3 p = v_obj * detail;
	float n = noise3(p * 2.4) * 0.62 + noise3(p * 5.3 + 7.3) * 0.38;
	float fine = noise3(p * vec3(13.0, 6.0, 13.0));
	if (mark.b > 0.02 && noise3(v_obj * vec3(5.0, 1.7, 5.0) + vec3(0.0, TIME * 0.45, 0.0)) < mark.b * mark.b * 1.05 - 0.12) {
		discard;
	}
	// Relief finer than a few pixels only breaks into blocks: let it go with distance.
	float px = length(fwidth(v_obj)) * detail;
	float h = (n * 0.7 * (1.0 - smoothstep(0.05, 0.16, px)) + fine * 0.3 * (1.0 - smoothstep(0.012, 0.045, px))) * 0.11 / max(detail, 1.0);
	// Which side faces the camera, asked of the surface itself: a creature that turns
	// round by mirroring itself would get FRONT_FACING the wrong way.
	vec3 geo = cross(dFdx(v_wp), dFdy(v_wp));
	vec3 to_eye = CAMERA_POSITION_WORLD - v_wp;
	bool outside = dot(geo, v_wn) * dot(geo, to_eye) >= 0.0;
	vec3 wn = unit(v_wn) * (outside ? 1.0 : -1.0);
	vec3 dx = dFdx(v_wp);
	vec3 dy = dFdy(v_wp);
	vec3 r1 = cross(dy, wn);
	vec3 r2 = cross(wn, dx);
	float det = dot(dx, r1);
	if (abs(det) > 0.0000001) {
		vec3 g = (dFdx(h) * r1 + dFdy(h) * r2) / det;
		wn = unit(wn - g / max(1.0, length(g) * 0.7));
	}
	NORMAL = unit((VIEW_MATRIX * vec4(wn, 0.0)).xyz);

	// The caves are dim: a painted key light from the upper left keeps the form readable.
	float key = clamp(dot(wn, normalize(vec3(-0.45, 0.70, 0.55))), 0.0, 1.0);
	float low = clamp(-wn.y * 0.5 + 0.5, 0.0, 1.0);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.6);
	vec3 skin = mix(dark, light, clamp(n * 0.75 + fine * 0.3 - 0.18, 0.0, 1.0));
	skin = mix(skin, sheen * 0.75, mark.g * (0.30 + 0.6 * fine));
	float turf = smoothstep(0.30, 0.75, wn.y + (n - 0.5) * 0.9) * moss;
	skin = mix(skin, in_air(moss_color, 0.78) * (0.35 + 0.95 * fine), turf);
	float vein = (1.0 - smoothstep(0.0, 0.014, abs(noise3(p * 1.9 + 11.0 + (n - 0.5) * 0.7) - 0.5))) * veins;
	float seam = clamp(mark.r + vein, 0.0, 1.0);
	if (!outside) {
		skin *= inside;
	}
	// Creatures of the dark, but of this cave: the air dulls their colours too.
	skin = in_air(skin, 0.30) * 0.82;
	vec3 shine = in_air(sheen, 0.40) * 0.8;
	vec3 lit = in_air(glow_color, 0.18) * 0.72;
	ALBEDO = skin * (1.0 - seam * 0.6);
	ROUGHNESS = mix(0.85, 0.28, gloss * (0.55 + 0.45 * n));
	SPECULAR = 0.3 + gloss * 0.3;
	EMISSION = skin * (0.05 + 0.55 * key) * (1.0 - 0.5 * low)
		+ shine * (rim * 0.30 + gloss * 0.42 * pow(key, 9.0))
		+ vec3(1.0, 0.13, 0.30) * threat * (rim * 0.52 + 0.14 * mark.g) * (0.85 + 0.15 * sin(TIME * 1.6 + v_far))
		+ lit * seam * glow * (0.8 + 0.2 * sin(TIME * 2.0 + v_far * 3.0));
	if (turned.y != 0.0) {
		// Beaten, it turns to crystal: a bright front runs through it and leaves cut stone.
		float past = (turned.x - v_wp.x) * turned.y + (n - 0.5) * 0.5;
		float stone = smoothstep(0.0, 0.12, past);
		vec3 cell = floor(v_obj * 5.0 + vec3(noise3(v_obj * 3.0), noise3(v_obj * 3.0 + 9.0), 0.0) * 1.6);
		vec3 cut = unit(wn + (vec3(hash3(cell), hash3(cell + 3.7), hash3(cell + 8.1)) - 0.5) * 1.5);
		float facet = pow(clamp(dot(cut, normalize(vec3(-0.45, 0.70, 0.55))), 0.0, 1.0), 2.5);
		vec3 ice = mix(cave_air(), vec3(0.16, 0.62, 0.95), 0.6);
		vec3 heart = vec3(0.5, 0.9, 1.1);
		ALBEDO = mix(ALBEDO, ice * 0.12, stone);
		EMISSION = mix(EMISSION, ice * (0.10 + 0.75 * facet * facet + 0.35 * hash3(cell + 2.0) * hash3(cell + 2.0)) + heart * (pow(facet, 7.0) * 0.55 + rim * 0.30), stone);
		EMISSION += mix(ice, vec3(1.0), 0.4) * exp(-past * past * 140.0) * 2.0;
	}
	// Never below black: the glow would make a flash of it.
	ALBEDO = max(ALBEDO, vec3(0.0));
	EMISSION = max(EMISSION, vec3(0.0));
}

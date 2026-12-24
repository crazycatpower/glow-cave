shader_type canvas_item;
// Behind the title and the story pages: the cave's own painting in the dusk, a still
// pool that mirrors it, light falling into the middle, dark rock closing in around it.
#include "res://shaders/vista.gdshaderinc"
#include "res://shaders/colossus_shape.gdshaderinc"
uniform float pool = 2.0;     // height of the water line (0 top, 1 bottom); over 1 = none
uniform float water = 1.0;    // how much light is left in the pool
uniform float warm = 0.0;     // the cave after the end: a gold dawn
uniform float light = 0.62;
uniform vec2 pan = vec2(0.0);
uniform vec4 giant_at = vec4(0.5, 0.36, 1.0, 0.0);  // where the giant is on the page, which way it swims, 0..1 there
uniform float giant_lid = 0.0;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

vec3 scene(vec2 uv, float soft) {
	vec2 at = alive_at((uv - 0.5) * vec2(0.90, 0.90) + 0.5 + pan, TIME);
	vec3 c = alive(painting(at, soft), at, TIME, 0.16);
	float l = dot(c, vec3(0.3, 0.6, 0.1));
	c = mix(c, vec3(l), 0.18);
	c = c * c * (1.0 + 0.5 * l);  // dusk: only the lit parts stay
	// Dawn: the shadows keep their green, gold comes in with the light.
	c = mix(c, c * vec3(1.45, 1.14, 0.78) + vec3(0.85, 0.50, 0.12) * l * l * 1.1, warm);
	float shaft = pow(0.5 + 0.5 * sin((uv.x + uv.y * 0.22) * 31.0 + TIME * 0.21), 5.0) * 0.6
		+ pow(0.5 + 0.5 * sin((uv.x + uv.y * 0.22) * 17.0 - TIME * 0.13), 4.0) * 0.4;
	float middle = exp(-pow((uv.x - 0.5 + uv.y * 0.05) * 3.4, 2.0));
	c += mix(vec3(0.10, 0.26, 0.27), vec3(0.30, 0.20, 0.07), warm) * middle * (0.25 + 0.55 * shaft) * (1.0 - 0.7 * uv.y) * (1.0 + warm);
	if (giant_at.w > 0.001) {
		vec2 p = (uv - giant_at.xy) * vec2(58.8 * giant_at.z, -33.0);
		vec4 it = giant(p, TIME, mix(vec3(0.10, 0.26, 0.28), vec3(0.13, 0.27, 0.25), warm), 1.0, giant_lid);
		c = mix(c, pow(it.rgb, vec3(0.4545)) * 1.45, it.a * giant_at.w);
	}
	return c;
}

void fragment() {
	float there = COLOR.a;  // pages fade as a whole
	vec2 uv = UV;
	vec3 c;
	float below = uv.y - pool;
	if (below > 0.0) {
		float near = below / max(1.0 - pool, 0.01);
		vec2 sway = vec2(noise(vec2(uv.x * 26.0, below * 160.0 / (0.25 + near) - TIME * 0.9)) - 0.5,
			noise(vec2(uv.x * 15.0 + 7.0, below * 90.0 / (0.25 + near) + TIME * 0.6)) - 0.5);
		vec2 up = vec2(uv.x + sway.x * (0.006 + 0.03 * near), pool - below * 1.25 + sway.y * 0.05 * near);
		c = scene(up, 4.0) * mix(1.05, 0.55, near) * mix(0.35, 1.0, water);
		float glint = smoothstep(0.80, 0.98, noise(vec2(uv.x * 34.0, below * 330.0 / (0.3 + near) + TIME * 0.7)));
		c += mix(vec3(0.30, 0.72, 0.72), vec3(0.85, 0.62, 0.32), warm) * glint * 0.30 * water * exp(-pow((uv.x - 0.5) * 2.6, 2.0));
		c += vec3(0.20, 0.46, 0.48) * exp(-below * 200.0) * 0.55 * water;
	} else {
		c = scene(uv, 1.6);
		c = mix(c, vec3(0.10, 0.22, 0.26), smoothstep(0.16, 0.0, -below) * 0.35 * step(pool, 1.0));  // mist on the water
	}
	c *= light;
	// The rock around: rough, soft-edged, much closer than the painting.
	vec2 q = uv * vec2(1.7778, 1.0);
	float rough = noise(q * 5.0) * 0.55 + noise(q * 13.0) * 0.28 + noise(q * 31.0) * 0.12;
	float side = abs(uv.x - 0.5) * 2.0;
	float roof = 0.035 + 0.16 * pow(side, 2.2) + (rough - 0.45) * 0.15 + 0.05 * pow(noise(vec2(uv.x * 23.0, 3.0)), 3.0);
	float wall = 0.985 + (noise(vec2(uv.y * 6.0, side * 2.0 + step(0.5, uv.x) * 9.0)) - 0.5) * 0.12 + (rough - 0.45) * 0.05;
	float floor_line = 1.06 - 0.30 * pow(side, 3.2) - (rough - 0.45) * 0.14;
	float rock = max(max(smoothstep(0.012, -0.012, uv.y - roof), smoothstep(-0.012, 0.012, side - wall)), smoothstep(-0.010, 0.010, uv.y - floor_line));
	vec3 stone = mix(vec3(0.012, 0.030, 0.045), vec3(0.035, 0.030, 0.026), warm) * (0.7 + 0.8 * rough);
	c = mix(c, stone, rock);
	float round_dark = smoothstep(0.35, 1.05, length((uv - vec2(0.5, 0.48)) * vec2(1.05, 1.15)) * 1.5);
	c *= 1.0 - 0.72 * round_dark;
	c += (hash(FRAGCOORD.xy) - 0.5) / 255.0;
	COLOR = vec4(max(c, vec3(0.008, 0.018, 0.028)), there);
}

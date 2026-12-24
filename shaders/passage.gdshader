shader_type canvas_item;

#include "vista.gdshaderinc"

// The way between two places: the painting of the zone itself, stirred into a whirl of
// glowing water. It wells out of the gate, turns ever slower, and lies still as the next page.
uniform vec2 mouth = vec2(0.5);   // where on the screen it opens
uniform float enter : hint_range(0.0, 1.0) = 0.0;
uniform float far : hint_range(0.0, 1.0) = 0.0;  // how much of the way lies behind
uniform float dusk : hint_range(0.0, 1.0) = 0.0;  // the light goes out again
uniform vec4 warm : source_color = vec4(1.0, 0.85, 0.55, 0.0);  // a = how much of it
uniform float aspect = 1.7778;
uniform float now = 0.0;

float dot3(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float mist(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(dot3(i), dot3(i + vec3(1, 0, 0)), f.x), mix(dot3(i + vec3(0, 1, 0)), dot3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(dot3(i + vec3(0, 0, 1)), dot3(i + vec3(1, 0, 1)), f.x), mix(dot3(i + vec3(0, 1, 1)), dot3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// The air of the zone (as in air.gdshaderinc), told from its painting: pages have no cave.
vec3 zone_air() {
	return vec3(0.30, 0.62, 0.54) * biomes.x + vec3(0.20, 0.58, 0.72) * biomes.y + vec3(0.58, 0.38, 0.76) * biomes.z
		+ vec3(0.32, 0.58, 0.76) * biomes.w + vec3(0.70, 0.56, 0.34) * moods.x + vec3(0.34, 0.33, 0.72) * moods.y;
}

void fragment() {
	vec2 p = (UV - mouth) * vec2(aspect, 1.0);
	float r = length(p) + 0.0001;
	float calm = far * far * (3.0 - 2.0 * far);
	float wild = 1.0 - calm;
	// Wound up tight in the middle, looser outward; the whole of it still turning.
	float wind = wild * (1.5 / (r + 0.16) + now * 0.9);
	float draw = mix(0.55, 1.0, calm) - 0.10 * wild * sin(now * 1.3);
	vec3 paint = vec3(0.0);
	float grain = dot3(vec3(FRAGCOORD.xy, 1.0));
	for (int i = 0; i < 7; i++) {  // drawn out along the turn, like wet colour
		float a = wind + (float(i) - 3.5 + grain) * 0.042 * wild;
		vec2 q = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * p * draw;
		vec2 at = (mouth + q / vec2(aspect, 1.0) - 0.5) * 0.90 + 0.5;
		at = 1.0 - abs(1.0 - abs(at));  // past its edge the picture folds back
		paint += painting(at, 0.8);
	}
	paint /= 7.0;
	float l = dot(paint, vec3(0.3, 0.6, 0.1));
	paint = mix(paint, vec3(l), 0.10);
	paint *= paint * (1.0 + 0.5 * l) * mix(1.15, 0.80, calm);

	vec3 hue = mix(zone_air(), warm.rgb * 0.8, warm.a);
	vec3 pale = mix(hue / max(hue.r, max(hue.g, hue.b)), vec3(1.0), 0.30);
	// A golden one keeps the blue of the cave in its folds: gold only where the light falls.
	float fold = 0.5 + 0.5 * sin(atan(p.y, p.x) * 2.0 + 2.0 * wind + 2.2 * mist(vec3(p * 2.2, now * 0.3)));
	float sunlit = smoothstep(0.30, 0.95, l * 0.75 + 0.55 * fold * exp(-r * 0.8) + 0.10 / (r + 0.30) - 0.10);
	vec3 gilt = mix(vec3(0.040, 0.190, 0.300) * (0.35 + 1.6 * l), warm.rgb * warm.rgb * (l * 1.3 + l * l * 1.2 + 0.10), sunlit);
	paint = mix(paint, gilt, warm.a * smoothstep(0.35, 0.95, wild));

	// Threads of light lying in the current, and grains carried along in it.
	float arm = atan(p.y, p.x) + wind;
	vec2 dir = vec2(cos(arm), sin(arm));
	float flow = log(r + 0.02);
	float thread = mist(vec3(dir * 5.0, flow * 3.0 - now * 1.1)) * mist(vec3(dir * 9.0 + 5.0, flow * 2.0 - now * 0.7));
	thread = smoothstep(0.30, 0.62, thread) * wild;
	float wave = pow(0.5 + 0.5 * sin(flow * 9.0 - now * 5.0 + 2.0 * mist(vec3(dir * 2.0, now * 0.4))), 8.0) * wild;
	float body = mist(vec3(dir * 3.0, flow * 2.0 - now));
	vec3 c = paint + pale * (thread * 0.42 + wave * 0.10) * smoothstep(0.03, 0.30, r);
	c *= 1.0 - 0.60 * smoothstep(0.35, 1.05, r);
	float end = 0.15 + 0.10 * far;
	c += pale * wild * (0.55 * exp(-r * r / (end * end)) + 0.12 * exp(-r / (end * 2.0)));
	c = mix(c, 1.0 - exp(-c * 1.25), wild);  // bright, never burnt out
	c = mix(c, vec3(0.012, 0.055, 0.082), dusk);

	// It opens like water spilling outward, brightest at its lip.
	float reach = enter * enter * 1.55;
	float lip = reach + 0.16 * (body - 0.5) * smoothstep(0.0, 0.3, reach);
	float cover = 1.0 - smoothstep(lip - 0.10 - 0.10 * enter, lip, r);
	c += pale * 0.55 * smoothstep(lip - 0.24, lip - 0.03, r) * (1.0 - enter) * (1.0 - dusk);
	COLOR = vec4(c, cover * step(0.001, enter));
}

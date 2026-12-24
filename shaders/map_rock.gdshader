shader_type canvas_item;

// The map: a slab of dark rock, and every hall that has been walked is a window cut into it
// through which the painting of that part of the cave shines. What has not been seen stays
// under the mist. The page is one with the others (see page_vista).
#include "res://shaders/vista.gdshaderinc"
uniform vec2 page = vec2(1280.0, 720.0);
uniform vec4 box = vec4(0.0, 0.0, 1280.0, 720.0);   // where the map lies on the page
uniform vec4 cells = vec4(0.0, 0.0, 100.0, 60.0);   // cell at its corner, cells across it
uniform vec2 grid = vec2(100.0, 60.0);
uniform vec4 seen_at = vec4(0.0);                    // corner of the fog sheet in cells, its size
uniform sampler2D shape : filter_linear, repeat_disable;  // r open, g water, b slides
uniform sampler2D view : filter_linear, repeat_disable;   // which painting (see biomes)
uniform sampler2D mood : filter_linear, repeat_disable;   // r amber wells, g abyss
uniform sampler2D seen : filter_linear, repeat_disable;
uniform vec2 slime = vec2(-1000.0);
uniform float fade = 1.0;

vec3 window(vec2 cell, vec4 w, vec2 m) {
	vec2 at = cell / vec2(54.0, 30.0) + vec2(0.1, 0.35);
	at = abs(fract(at * 0.5) * 2.0 - 1.0);  // side by side, every second one mirrored
	at = at * 0.90 + 0.05;
	vec3 c = vec3(0.0);
	if (w.x > 0.01) { c += texture(vistas, at * 0.5).rgb * w.x; }
	if (w.y > 0.01) { c += texture(vistas, vec2(0.5, 0.0) + at * 0.5).rgb * w.y; }
	if (w.z > 0.01) { c += texture(vistas, vec2(0.0, 0.5) + at * 0.5).rgb * w.z; }
	if (w.w > 0.01) { c += texture(vistas, vec2(0.5) + at * 0.5).rgb * w.w; }
	if (m.x > 0.01) {
		vec3 k = texture(vistas, vec2(0.5) + vec2(0.62 - at.x * 0.62, 0.02 + at.y * 0.66) * 0.5).rgb;
		float l = dot(k, vec3(0.3, 0.6, 0.1));
		float sunlit = smoothstep(0.05, 0.34, l + 0.35 * (k.r - k.b));  // as in vista.gdshaderinc
		c += mix(k, l * mix(vec3(0.50, 0.92, 1.42), vec3(1.55, 1.03, 0.46), sunlit), 0.72) * m.x;
	}
	if (m.y > 0.01) {
		vec3 k = texture(vistas, vec2(0.5) + vec2(1.0 - at.x * 0.72, 0.30 + at.y * 0.70) * 0.5).rgb;
		c += mix(k, dot(k, vec3(0.3, 0.6, 0.1)) * vec3(0.72, 0.80, 1.75), 0.72) * m.y * 0.85;
	}
	return c;
}

float open_at(vec2 cell) {
	return texture(shape, cell / grid).r;
}

void fragment() {
	vec2 px = UV * page;
	vec2 q = (px - box.xy) / box.zw;
	vec2 cell = cells.xy + q * cells.zw;
	float t = TIME;

	// The slab: old strata, folded a little.
	float fold = vista_noise(cell * 0.055 + 3.0) * 5.0 + vista_noise(cell * 0.17) * 1.4;
	float strata = vista_noise(vec2(cell.x * 0.045, (cell.y + fold) * 0.75));
	float grain = vista_noise(cell * 1.9) * 0.6 + vista_noise(cell * 4.7) * 0.4;
	vec3 rock = mix(vec3(0.010, 0.026, 0.040), vec3(0.026, 0.058, 0.082), strata * 0.75 + grain * 0.25);
	rock *= 0.80 + 0.35 * smoothstep(0.62, 0.70, strata);

	vec2 warp = vec2(vista_noise(cell * 0.85), vista_noise(cell * 0.85 + 31.0)) - 0.5;
	vec2 c = cell + warp * 0.55;
	vec4 here = texture(shape, c / grid);
	float seen_raw = texture(seen, (cell - seen_at.xy) / seen_at.zw).r;
	vec2 drift = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80)) * cell;
	vec2 curl = vec2(vista_noise(drift * 0.07 + t * 0.03), vista_noise(drift * 0.07 + 17.0)) * 5.0;
	float mist = vista_noise(drift * 0.10 + curl * 0.6 + vec2(t * 0.05, 0.0)) * 0.5 + vista_noise(cell.yx * 0.21 + curl.yx - vec2(t * 0.06, 0.0)) * 0.3
		+ vista_noise(drift * 0.52 + curl) * 0.2;
	float known = smoothstep(0.22, 0.72, seen_raw + (mist - 0.5) * 0.35);

	vec4 w = vec4(0.0);  // one painting runs over into the next
	vec2 m = vec2(0.0);
	for (int i = 0; i < 6; i++) {
		float a = float(i) * 2.39996 + 0.5;
		vec2 to = (c + warp * 3.0 + vec2(cos(a), sin(a)) * 1.5 * sqrt(float(i) + 0.5)) / grid;
		w += texture(view, to) / 6.0;
		m += texture(mood, to).rg / 6.0;
	}
	vec3 pic = window(cell, w, m);
	vec3 far = window(cell * 0.35 + 9.0, w, m);  // its mean colour, more or less
	vec3 hue = (far + 0.10) / max(max(far.r, max(far.g, far.b)) + 0.10, 0.2);

	float cell_px = box.z / cells.z;
	float soft = clamp(0.75 / cell_px, 0.04, 0.4);
	float open = smoothstep(0.5 - soft, 0.5 + soft, here.r);
	// Light spills out of the halls onto the stone round them.
	float spill = 0.0;
	for (int i = 0; i < 10; i++) {
		float a = float(i) * 2.39996;
		spill += open_at(cell + vec2(cos(a), sin(a)) * 0.9 * sqrt(float(i) + 0.6));
	}
	spill *= 0.1;
	rock += hue * vec3(0.10, 0.13, 0.15) * spill * known;

	// Inside: deep under the upper edge, bright toward the floor.
	float roof = open_at(c + vec2(-0.30, -0.85));
	float deep = open_at(c + vec2(-0.5, -1.9));
	pic = pic * (0.62 + 0.55 * roof + 0.25 * deep) + hue * 0.055;
	pic = pow(max(pic * 0.86, vec3(0.0)), vec3(1.45)) * 0.70;
	// Still water.
	float wet = smoothstep(0.45, 0.55, here.g);
	float over = texture(shape, (c - vec2(0.0, 0.75)) / grid).g;
	float top = wet * (1.0 - smoothstep(0.35, 0.60, over));
	pic = mix(pic, vec3(0.10, 0.48, 0.60) * (0.75 + 0.35 * vista_noise(vec2(cell.x * 1.4 + t * 0.5, cell.y * 5.0))), 0.62 * wet);
	pic += vec3(0.45, 0.95, 1.0) * top * 0.55;

	vec3 col = mix(rock, pic, open * known);
	// A thin line of light along the cut; where walls slide it runs with water.
	float edge = exp(-pow((here.r - 0.5) / max(0.17, soft * 0.8), 2.0));
	float slide = smoothstep(0.15, 0.5, here.b);
	float run = 0.55 + 0.45 * sin(cell.y * 3.0 - t * 4.0 + cell.x);
	vec3 rim = mix(hue, vec3(0.80, 0.97, 1.0), 0.55);
	col += rim * edge * known * (0.42 + 0.50 * slide * run);

	// Mist over what is still unknown.
	col += vec3(0.030, 0.070, 0.090) * (1.0 - known) * smoothstep(0.35, 0.85, mist);

	// The slime's own light in the stone.
	float near = length(px - slime) / 60.0;
	col += vec3(0.10, 0.42, 0.26) * exp(-near * near * 2.0) * (0.55 + 0.12 * sin(t * 2.4));

	// The slab sinks into the dark round the edges, in a torn outline.
	vec2 out_ = max(abs(q - 0.5) - 0.5, 0.0) * box.zw;
	float away = length(out_) + 26.0 * (vista_noise(px * 0.012) - 0.5) + 9.0 * (vista_noise(px * 0.05) - 0.5);
	float slab = 1.0 - smoothstep(6.0, 74.0, away);
	vec3 night = vec3(0.004, 0.010, 0.018);
	col = mix(night, col, slab);
	col *= 1.0 - 0.30 * smoothstep(0.35, 0.75, length(q - 0.5));
	COLOR = vec4(max(col, vec3(0.0)), mix(0.93, 1.0, slab) * fade);
}

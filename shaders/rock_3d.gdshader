shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/air.gdshaderinc"

uniform vec3 rock_dark : source_color = vec3(0.062, 0.095, 0.145);
uniform vec3 rock_mid : source_color = vec3(0.165, 0.232, 0.315);
uniform vec3 rock_warm : source_color = vec3(0.165, 0.188, 0.245);
uniform vec3 moss_deep : source_color = vec3(0.085, 0.27, 0.26);
uniform vec3 moss_tint : source_color = vec3(0.125, 0.42, 0.38);
uniform vec3 moss_tip : source_color = vec3(0.21, 0.56, 0.48);
uniform vec3 rim_tint : source_color = vec3(0.28, 0.52, 0.70);
// Metres from every spot of rock to open cave (see CaveLevel._map_mass).
uniform float recede : hint_range(0.0, 1.0) = 0.0;  // 1 = stands back in the haze
uniform sampler2D mass_map : hint_default_black, filter_linear, repeat_disable;
uniform vec4 mass_rect = vec4(0.0, 0.0, 1.0, 1.0);  // left, top, width, height

varying vec3 v_world_pos;
varying vec3 v_world_normal;

// Palette literals are authored in sRGB like the source_color uniforms.
vec3 srgb(vec3 c) {
	return pow(c, vec3(2.2));
}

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
		mix(mix(hash3(i + vec3(0, 0, 0)), hash3(i + vec3(1, 0, 0)), f.x),
			mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x),
			mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y),
		f.z
	);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise3(p);
		p = p * 2.03 + vec3(13.1, 7.7, 5.3);
		a *= 0.5;
	}
	return v;
}

// Ridged multifractal rock fracture pattern for chiseled cave facets.
float ridged(vec3 p) {
	float n1 = 1.0 - abs(noise3(p) * 2.0 - 1.0);
	float n2 = 1.0 - abs(noise3(p * 2.15 + vec3(7.3, 3.1, 11.7)) * 2.0 - 1.0);
	return n1 * n1 * 0.68 + n2 * n2 * 0.32;
}

vec2 hash2(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}

// The rock face split into blocks: x = height of a tilted block, y = 1 on the block and
// the way to the crack round it, z = a random value per block.
vec3 blocks(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = p - cell;
	float near = 9.0;
	float next = 9.0;
	vec2 own = vec2(0.0);
	vec2 to = vec2(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			vec2 d = o + 0.12 + 0.76 * hash2(cell + o) - f;
			float l = dot(d, d);
			if (l < near) {
				next = near;
				near = l;
				own = cell + o;
				to = d;
			} else if (l < next) {
				next = l;
			}
		}
	}
	vec2 rnd = hash2(own + 7.7);
	float gap = sqrt(next) - sqrt(near);
	return vec3(rnd.x * 0.5 + dot(to, rnd - vec2(0.5, 0.85)) * 0.9, gap, rnd.y);
}

// Where the front has cleaved: slanting planes of every size that take the light each at its
// own angle, sharp along one lip, melting into smooth stone in between.
float cleaved(vec2 p, float macro, float n1, float grain) {
	float dense = smoothstep(0.28, 0.56, noise3(vec3(p * vec2(0.17, 0.27), 47.0)));
	vec2 q = vec2(p.x * 0.93 + p.y * 0.37, p.y * 0.93 - p.x * 0.37);
	q += vec2(1.3 * n1, 1.5 * macro) + (vec2(grain, noise3(vec3(p * 2.7, 9.0))) - 0.5) * 0.16;
	vec3 big = blocks(q * vec2(0.30, 1.05));
	vec3 small = blocks(q * vec2(0.80, 2.9) + 40.0);
	float planes = clamp((big.x - 0.22) * 1.7, -0.55, 0.95) + (small.x - 0.25) * 0.75 * (0.3 + 0.7 * big.z);
	float lip = smoothstep(0.075, 0.0, big.y) * smoothstep(0.42, 0.66, n1) + smoothstep(0.06, 0.0, small.y) * 0.30 * step(0.70, small.z);
	float hair = noise3(vec3(q.x * 2.6, q.y * 11.0, 6.0)) - 0.5;
	return (planes - lip * 0.50) * dense + hair * 0.30;
}

// A bone seen from the front: 1 on its middle, falling round to 0 at `w` beside it.
float bone(float d, float w) {
	float k = clamp(d / w, 0.0, 1.0);
	return sqrt(1.0 - k * k);
}

// Things that lived here before the mountain closed over them: coiled shells and long
// swimming skeletons, one to a stretch of rock. Returns how far they stand out of it.
float buried(vec2 p, float rough) {
	const vec2 ROOM = vec2(17.0, 11.0);
	vec2 cell = floor(p / ROOM + 0.37);
	vec2 rnd = hash2(cell + 3.1);
	vec2 more = hash2(cell + 17.9);
	if (rnd.x < 0.40) {  // some of these hold a geode instead
		return 0.0;
	}
	vec2 q = p - (cell - 0.37 + 0.5) * ROOM - (more - 0.5) * vec2(6.0, 1.6);
	float turn = (rnd.y - 0.5) * 1.1;
	q = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * q;
	q.x *= more.x > 0.5 ? 1.0 : -1.0;
	q += (rough - 0.5) * 0.5;
	float up = 0.0;
	if (more.y < 0.5) {
		// A coiled shell: whorls that swell between their seams, ribbed across.
		const float GROW = 0.52;
		float size = mix(1.7, 2.6, rnd.y);
		float len = max(length(q), 0.02);
		float a = fract(atan(q.y, q.x) / TAU);
		float u = log(len / size) / GROW - a;
		float f = fract(u);
		float whorl = pow(max(sin(f * PI), 0.0), 0.55);
		float rib = 0.5 + 0.5 * cos((a * TAU + 0.45 * f) * 26.0);
		float mouth = smoothstep(0.985, 0.95, a + 0.05 * (1.0 - whorl)) + step(u, -1.0);
		up = whorl * (0.62 + 0.38 * rib * smoothstep(0.35, 0.9, len)) * step(u, 0.0) * clamp(mouth, 0.0, 1.0);
	} else {
		// Skull, a long bending spine, ribs swept back and shrinking toward the tail.
		float x = q.x + 4.8;                       // 0 at the skull, about 10 at the tail
		float y = q.y - 0.55 * sin(q.x * 0.55 + rnd.x * 5.0) - 0.2;
		float along = clamp(x / 10.0, 0.0, 1.0);
		float body = step(0.95, x) * smoothstep(10.2, 8.6, x);
		float joint = abs(fract(x * 2.1) - 0.5);
		up = bone(abs(y) + 0.10 * joint, 0.19 - 0.12 * along) * smoothstep(0.5, 0.40, joint) * body;
		float reach = (y < 0.0 ? 1.65 : 0.55) * sin(pow(along, 0.62) * 3.0);
		float back = x - 0.65 * pow(abs(y), 1.4);
		float rib = abs(fract(back * 2.1) - 0.5) / 2.1;
		float thin = smoothstep(reach, reach * 0.35, abs(y));
		up = max(up, bone(rib, 0.03 + 0.055 * thin) * step(abs(y), reach) * step(0.10, abs(y)) * (0.35 + 0.5 * thin) * body);
		vec2 s = vec2(x - 0.15, y);
		float brow = length(vec2(s.x * (s.x < 0.0 ? 0.62 : 1.25), (s.y - 0.10) * 1.9 - 0.12 * s.x));
		float head = bone(brow, 0.92) * smoothstep(0.17, 0.24, length(s - vec2(0.12, 0.16)));
		vec2 j = vec2(s.x + 0.25, s.y + 0.50 + 0.16 * s.x);
		up = max(up, max(head, bone(length(vec2(j.x * 0.16, j.y)), 0.13) * 0.8));
	}
	return up;
}

// A spray of crystals the mountain has grown inside itself. Returns the light on their
// faces, the glow round their root and how much of the rock they cover.
vec3 geode(vec2 p, float rough) {
	const vec2 ROOM = vec2(17.0, 11.0);
	vec2 cell = floor(p / ROOM + 0.37);
	vec2 rnd = hash2(cell + 3.1);
	vec2 more = hash2(cell + 17.9);
	if (rnd.x >= 0.32) {
		return vec3(0.0);
	}
	vec2 q = p - (cell - 0.37 + 0.5) * ROOM - (more - 0.5) * vec2(6.0, 3.0);
	float far = dot(q, q);
	if (far > 16.0) {
		return vec3(0.0);
	}
	float lean = (rnd.y - 0.5) * 1.5;
	float shine = 0.0;
	float cover = 0.0;
	for (int i = 0; i < 9; i++) {
		float k = float(i);
		vec2 is = hash2(vec2(k * 3.7 + rnd.x * 57.0, more.x * 23.0));
		vec2 its = hash2(vec2(more.y * 41.0, k * 5.3 + rnd.y * 13.0));
		float a = lean + (fract(k * 0.618) - 0.5) * 2.5 + (is.x - 0.5) * 0.3;
		vec2 up = vec2(sin(a), cos(a));
		vec2 r = vec2(dot(q, vec2(up.y, -up.x)), dot(q, up));
		float len = mix(0.8, 2.6, is.y * is.y) * (1.0 - 0.28 * abs(a - lean));
		float wide = mix(0.10, 0.23, its.x) * (0.55 + 0.45 * smoothstep(0.0, 0.7, r.y));
		float tip = len - r.y;
		float half_ = min(wide, tip * 0.55);
		float aa = 0.012;
		float on = smoothstep(-aa, aa, half_ - abs(r.x)) * step(0.0, r.y);
		// Two long faces that take the light differently, and a cut one at the point.
		float ridge = (its.y - 0.5) * 0.9 * wide;
		float face = r.x < ridge ? 0.85 : 0.34;
		face = tip * 0.55 < wide + 0.25 * (r.x - ridge) ? 1.15 - 0.5 * face : face;
		face += 0.6 * smoothstep(0.022, 0.0, abs(r.x - ridge)) + 0.5 * smoothstep(0.03, 0.0, half_ - abs(r.x));
		face *= smoothstep(0.05, 0.9, r.y) * 0.75 + 0.25 * smoothstep(0.0, 0.3, r.y);
		shine = mix(shine, face, on);
		cover = max(cover, on * smoothstep(0.0, 0.35, r.y));
	}
	return vec3(shine, exp(-far * 0.55) * (0.6 + 0.8 * rough), cover);
}

// Where light seeps through the mountain: long bends without corners.
float light_way(vec2 p) {
	p = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p;
	return sin(p.x * 0.19 + 1.6 * sin(p.y * 0.12 + 0.7) + 0.35 * sin(p.y * 0.41))
		+ sin(p.y * 0.22 + 1.4 * sin(p.x * 0.10 + 2.1) + 0.30 * sin(p.x * 0.47 + 1.0))
		+ 0.35 * sin(p.x * 0.33 - p.y * 0.27);
}

void vertex() {
	NORMAL = unit(NORMAL);
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Keep the apparent outline close to the z=0 collision plane. Without
	// this correction the thick foreground face can hide a narrow opening.
	// The shadow pass must use the same camera, or the rock casts patches on itself.
	vec3 eye = MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
	if (eye.z > 12.0) {
		vec2 shift = (eye.xy - v_world_pos.xy) * (0.82 * v_world_pos.z / eye.z);
		VERTEX += (inverse(MODEL_MATRIX) * vec4(shift, 0.0, 0.0)).xyz;
	}
	v_world_normal = unit((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// Macro geological forms + diagonal sedimentary strata + chiseled fracture ridges.
	float macro = fbm(v_world_pos * 0.19);
	float n1 = fbm(v_world_pos * 0.55);
	float chip = ridged(v_world_pos * 0.62 + macro * 1.4);
	float strata_wave = sin(v_world_pos.y * 1.85 + v_world_pos.x * 0.30 + macro * 4.8 + n1 * 1.7) * 0.5 + 0.5;
	float strata = smoothstep(0.16, 0.86, strata_wave);
	float grain = fbm(v_world_pos * 2.1);
	// Crevice lines where strata folds & rock fractures meet.
	float crevice = max(
		smoothstep(0.24, 0.06, abs(strata_wave - 0.5)) * (0.45 + 0.55 * grain),
		smoothstep(0.84, 0.97, chip) * 0.65
	);
	// Deep inside the mountain the front falls away into the dark; the light and the
	// detail live along its edges, where the stone breaks into blocks.
	vec2 mass_uv = vec2(v_world_pos.x - mass_rect.x, mass_rect.y - v_world_pos.y) / mass_rect.zw;
	float inside = texture(mass_map, mass_uv).r + (n1 - 0.5) * 1.6;
	float front = smoothstep(1.6, 2.5, v_world_pos.z);
	float deep = smoothstep(0.9, 5.0, inside) * front;
	float broken = front * (1.0 - smoothstep(1.2, 3.4, inside));
	// Joints between slabs inside the mass are no real ledges: nothing grows there.
	float skin = (1.0 - front * smoothstep(0.7, 1.5, inside)) * (1.0 - recede * 0.85);
	vec2 warp = vec2(macro, n1) * 1.1;
	// The stone has split along its bed, which lies aslant, with ragged edges: wide open in some
	// places, a hairline further on, whole again after that. Never a wall of equal blocks.
	vec2 bed = vec2(v_world_pos.x * 0.36 + v_world_pos.y * 0.21, v_world_pos.y * 0.52 - v_world_pos.x * 0.15);
	vec3 big = vec3(0.25, 1.0, 0.55);
	vec3 small = vec3(0.0, 1.0, 0.0);
	if (broken > 0.0) {  // nothing of it shows further in
		float split = smoothstep(0.40, 0.66, fbm(v_world_pos * 0.27 + 31.0));
		float splinter = smoothstep(0.46, 0.64, fbm(v_world_pos * 0.50 + 71.0));
		vec2 ragged = (vec2(grain, noise3(v_world_pos * 3.1 + 9.0)) - 0.5) * 0.34;
		big = blocks(bed + warp + ragged);
		small = blocks(bed.yx * vec2(1.9, 2.5) + warp * 1.7 + ragged * 1.6 + 40.0);
		big.y = mix(1.0, smoothstep(0.0, 0.03 + 0.17 * split, big.y), smoothstep(0.0, 0.45, split));
		small.y = mix(1.0, smoothstep(0.0, 0.02 + 0.12 * splinter, small.y), splinter);
		big.xz = mix(vec2(0.25, 0.55), big.xz, 0.25 + 0.75 * split);
		small.x *= splinter;
	}
	float seam = min(big.y, mix(1.0, small.y, 0.55));
	// Broad worn shelves along the same bed, each catching the light on its upper lip.
	vec2 shelf_at = bed * vec2(0.55, 1.5) + warp * 0.8;
	float shelf = fbm(vec3(shelf_at, 3.0)) - fbm(vec3(shelf_at + vec2(0.10, 0.42), 3.0));
	shelf = clamp(shelf * 3.4, -0.5, 0.75) * front;
	float h = macro * 0.30 + n1 * 0.28 + chip * 0.20 + strata * 0.16 + grain * 0.08 - crevice * 0.16
		+ broken * (big.x * 0.50 + small.x * 0.15 + seam * 0.20);

	// Screen-space procedural rock bump so lights carve authentic chiseled stone facets.
	vec3 dpdx = dFdx(v_world_pos);
	vec3 dpdy = dFdy(v_world_pos);
	float dhdx = dFdx(h);
	float dhdy = dFdy(h);
	vec3 r1 = cross(dpdy, v_world_normal);
	vec3 r2 = cross(v_world_normal, dpdx);
	float det = dot(dpdx, r1);
	vec3 world_n = v_world_normal;
	if (abs(det) > 0.00001) {
		vec3 surf_grad = sign(det) * (dhdx * r1 + dhdy * r2);
		world_n = unit(v_world_normal - surf_grad * 0.68);
	}
	NORMAL = unit((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	// Painterly stone tone: dark crevices, rich twilight slate midtones, subtle warm mineral bands.
	float tone = clamp(macro * 0.42 + strata * 0.32 + chip * 0.18 + n1 * 0.22, 0.0, 1.0);

	// Smooth world-space biome masks (match expanded WorldZone bounds).
	vec2 bp = v_world_pos.xy;
	float m_amber = smoothstep(-122.0, -112.0, bp.x) * smoothstep(-66.0, -76.0, bp.x) * smoothstep(22.0, 30.0, bp.y) * smoothstep(92.0, 82.0, bp.y);
	float m_spire = smoothstep(30.0, 40.0, bp.y) * (1.0 - m_amber);
	float m_abyss = smoothstep(16.0, 24.0, bp.x) * smoothstep(144.0, 136.0, bp.x) * smoothstep(-4.0, -12.0, bp.y);
	float m_rail = smoothstep(138.0, 146.0, bp.x) * smoothstep(208.0, 200.0, bp.x) * smoothstep(-8.0, -16.0, bp.y);
	float m_fungal = smoothstep(56.0, 68.0, bp.x) * smoothstep(38.0, 30.0, bp.y) * (1.0 - m_abyss) * (1.0 - m_rail);
	float m_grotto = clamp(smoothstep(22.0, 12.0, bp.x) * smoothstep(24.0, -2.0, bp.y) + m_rail, 0.0, 1.0) * (1.0 - m_abyss);

	// A stage map uses its own zone's colours instead of the big cave's layout.
	m_amber = mix(m_amber, stage_biome.x, stage_ground.y);
	m_spire = mix(m_spire, stage_biome.y, stage_ground.y);
	m_abyss = mix(m_abyss, stage_biome.z, stage_ground.y);
	m_fungal = mix(m_fungal, stage_biome.w, stage_ground.y);
	m_grotto = mix(m_grotto, stage_ground.x, stage_ground.y);

	vec3 s_dark = rock_dark;
	vec3 s_mid = rock_mid;
	s_dark = mix(s_dark, srgb(vec3(0.040, 0.075, 0.115)), m_grotto * 0.75);
	s_mid = mix(s_mid, srgb(vec3(0.115, 0.185, 0.255)), m_grotto * 0.75);
	s_dark = mix(s_dark, srgb(vec3(0.075, 0.12, 0.185)), m_spire);
	s_mid = mix(s_mid, srgb(vec3(0.20, 0.30, 0.40)), m_spire);
	s_dark = mix(s_dark, srgb(vec3(0.125, 0.095, 0.205)), m_fungal);
	s_mid = mix(s_mid, srgb(vec3(0.285, 0.215, 0.415)), m_fungal);
	s_dark = mix(s_dark, srgb(vec3(0.060, 0.092, 0.135)), m_amber);
	s_mid = mix(s_mid, srgb(vec3(0.225, 0.235, 0.255)), m_amber);
	s_dark = mix(s_dark, srgb(vec3(0.032, 0.036, 0.068)), m_abyss);
	s_mid = mix(s_mid, srgb(vec3(0.095, 0.105, 0.175)), m_abyss);

	vec3 base = mix(s_dark, s_mid, tone);
	base = mix(base, rock_warm, smoothstep(0.55, 0.88, macro) * 0.38 * (1.0 - m_fungal - m_abyss));
	// Faint eerie indigo mineral seams in the abyss.
	base += vec3(0.05, 0.04, 0.16) * crevice * m_abyss * 0.6;
	base *= mix(1.0, 0.56, crevice * 0.78);
	base *= mix(1.0, (0.72 + 0.5 * big.z) * mix(0.34, 1.0, seam), broken);
	base *= 1.0 + shelf * (0.75 + 0.35 * grain);
	float carved = 0.0;
	if (front > 0.01 && recede < 0.3) {
		carved = cleaved(v_world_pos.xy, macro, n1, grain) * front;
		base *= max(1.0 + 0.95 * carved, 0.25);
	}

	// Subtle damp mineral seepage streaks on steep cave walls.
	float wallness = clamp(1.0 - abs(v_world_normal.y), 0.0, 1.0);
	float seep_noise = noise3(vec3(v_world_pos.x * 1.4, v_world_pos.y * 0.22, v_world_pos.z * 1.4) + n1 * 0.8);
	float seep = smoothstep(0.60, 0.86, seep_noise) * wallness * (1.0 - deep);
	base *= mix(1.0, 0.82, seep * 0.55);

	// Damp mineral vein glint.
	float sheen = smoothstep(0.62, 0.88, n1 * 0.55 + grain * 0.45) * (1.0 - deep);
	base += cave_air() * 0.075 * sheen * (1.0 - 0.6 * stage_biome.x);

	// Lush multi-toned moss & lichen carpet on upward-facing surfaces (with rich velvety shadows
	// so swaying grass blades blend seamlessly into the mossy turf instead of floating over bright cyan).
	float up = smoothstep(0.34, 0.82, world_n.y);
	float moss_patch = smoothstep(0.24, 0.78, n1 * 0.62 + grain * 0.38);
	float moss_tuft = smoothstep(0.35, 0.80, noise3(v_world_pos * 3.4));
	float moss_mask = up * mix(0.42, 0.94, moss_patch) * skin;
	vec3 m_deep = moss_deep;
	vec3 m_tint = moss_tint;
	vec3 m_tip = moss_tip;
	m_deep = mix(m_deep, srgb(vec3(0.04, 0.22, 0.20)), m_grotto * 0.7);
	m_tint = mix(m_tint, srgb(vec3(0.06, 0.36, 0.30)), m_grotto * 0.7);
	m_tip = mix(m_tip, srgb(vec3(0.12, 0.50, 0.40)), m_grotto * 0.7);
	m_deep = mix(m_deep, srgb(vec3(0.10, 0.26, 0.28)), m_spire);
	m_tint = mix(m_tint, srgb(vec3(0.15, 0.36, 0.42)), m_spire);
	m_tip = mix(m_tip, srgb(vec3(0.30, 0.58, 0.62)), m_spire);
	m_deep = mix(m_deep, srgb(vec3(0.10, 0.12, 0.30)), m_fungal);
	m_tint = mix(m_tint, srgb(vec3(0.18, 0.24, 0.44)), m_fungal);
	m_tip = mix(m_tip, srgb(vec3(0.46, 0.26, 0.68)), m_fungal);
	m_deep = mix(m_deep, srgb(vec3(0.07, 0.19, 0.18)), m_amber);
	m_tint = mix(m_tint, srgb(vec3(0.24, 0.35, 0.20)), m_amber);
	m_tip = mix(m_tip, srgb(vec3(0.74, 0.60, 0.26)), m_amber);
	m_deep = mix(m_deep, srgb(vec3(0.04, 0.08, 0.16)), m_abyss);
	m_tint = mix(m_tint, srgb(vec3(0.07, 0.14, 0.26)), m_abyss);
	m_tip = mix(m_tip, srgb(vec3(0.12, 0.22, 0.38)), m_abyss);
	vec3 moss_col = mix(m_deep, m_tint, moss_patch);
	moss_col = mix(moss_col, m_tip, moss_tuft * smoothstep(0.58, 0.96, world_n.y));
	// Tiny warm golden-olive lichen flecks for organic color richness.
	float lichen = smoothstep(0.76, 0.93, grain) * up;
	moss_col = mix(moss_col, vec3(0.24, 0.52, 0.36), lichen * 0.45);
	base = mix(base, moss_col, moss_mask);

	// Soft atmospheric rim light on silhouettes + gentle front-face sculptural lift.
	float ndotv = clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - ndotv, 2.3) * smoothstep(-0.2, 0.85, world_n.y);
	float rim_side = pow(1.0 - ndotv, 2.8) * (1.0 - smoothstep(-0.2, 0.85, world_n.y));
	float lip = smoothstep(0.50, 0.90, v_world_normal.y) * (1.0 - smoothstep(0.92, 0.995, v_world_normal.y) * 0.45);
	float front_lift = smoothstep(0.25, 0.92, abs(v_world_normal.z)) * (0.042 + 0.052 * tone) * (1.0 - crevice * 0.55);

	// Fungal mycelium veins on top ledges.
	float myc = smoothstep(0.62, 0.9, noise3(v_world_pos * 1.7 + 3.0)) * up * m_fungal;
	vec3 extra_emit = vec3(0.35, 0.22, 0.6) * myc * (0.10 + 0.08 * sin(TIME * 1.4 + v_world_pos.x));
	// Illuminated patches of lichen spill over the edge toward the camera.
	float turf = smoothstep(0.03, 0.52, v_world_normal.y + 0.48 * (grain - 0.5));
	vec3 tip = mix(vec3(0.12, 0.56, 0.31), vec3(0.08, 0.49, 0.58), m_grotto);
	tip = mix(tip, vec3(0.59, 0.25, 0.69), m_fungal);
	tip = mix(tip, vec3(0.80, 0.53, 0.20), m_spire);
	tip = mix(tip, vec3(0.24, 0.20, 0.61), m_abyss);
	extra_emit += tip * turf * skin * (0.025 + 0.22 * moss_tuft * moss_patch);
	// Branching seams run across connected rock faces, broken by inclusions.
	float fault = abs(noise3(v_world_pos * vec3(0.42, 0.52, 0.34) + 0.42 * n1) - 0.5);
	float vein = pow(1.0 - smoothstep(0.0, 0.022 + fwidth(fault), fault), 1.5);
	float fleck = smoothstep(0.42, 0.88, macro * 0.6 + n1 * 0.4) * 0.8;  // long and faint, never loose slivers
	extra_emit += tip * vein * fleck * (0.09 + 0.065 * sin(TIME * 0.87 + v_world_pos.x));

	// Spire quartz / mica micro-sparkles (view dependent).
	float spark_h = hash3(vec3(floor(v_world_pos.xy * 16.0), 1.0));
	vec2 sf = fract(v_world_pos.xy * 16.0) - 0.5 + 0.44 * (vec2(fract(spark_h * 913.0), fract(spark_h * 377.0)) - 0.5);
	float spark = step(0.986, spark_h) * smoothstep(0.38, 0.0, length(sf))
		* (0.5 + 0.5 * sin(TIME * 2.5 + spark_h * 40.0)) * m_spire;
	extra_emit += vec3(0.55, 0.9, 1.0) * spark * 0.45;

	// Grotto: faint animated water-caustic reflection on undersides / walls near the lake.
	float near_water = smoothstep(2.0, -6.0, v_world_pos.y) * m_grotto;
	float cw = sin(v_world_pos.x * 2.3 + TIME * 1.3) * sin(v_world_pos.y * 3.1 - TIME * 1.1);
	float caust = smoothstep(0.35, 0.95, cw * 0.5 + 0.5) * smoothstep(0.3, -0.8, world_n.y) * near_water;
	extra_emit += vec3(0.20, 0.75, 0.85) * caust * 0.06;

	base *= mix(1.0, 0.13, deep);
	extra_emit *= 1.0 - deep;
	rim *= 1.0 - deep * 0.85;
	rim_side *= 1.0 - deep * 0.85;
	lip *= skin;
	base *= 1.0 - recede * 0.65;
	extra_emit *= 1.0 - recede * 0.8;

	// The dark inside the mountain is filled with the same air as the distance.
	vec3 air = cave_dusk();
	base = mix(in_air(base, 0.22), base, 0.7 * stage_biome.x);
	// It is thickest just behind the face and runs out into black further in.
	float core = smoothstep(2.2, 8.5, inside) * front;
	float edge = exp(-max(inside, 0.0) * 0.85) * front * (1.0 - recede);
	extra_emit += air * deep * (0.024 + 0.016 * macro + 0.030 * shelf) * mix(1.12, 0.30, core) * max(1.0 + 0.95 * carved, 0.2);
	extra_emit += air * edge * (0.018 + 0.050 * tone * tone + 0.05 * max(shelf, 0.0)) * max(1.0 + 1.5 * carved, 0.1);
	extra_emit += air * max(shelf, 0.0) * 0.055 * (1.0 - deep) * (1.0 - recede);
	// Where light passes, moss and the fine cracks between the stones answer.
	float lit = cave_light(v_world_pos.xy) * (1.0 - recede);
	extra_emit += lit * (moss_col * moss_mask * 0.55 + base * 0.35 * (1.0 - deep)
		+ cave_spark() * (0.16 * crevice * (1.0 - deep) * (0.35 + 0.65 * n1) + 0.20 * vein * fleck * (1.0 - deep) + 0.006));
	ALBEDO = base;
	ROUGHNESS = mix(0.86, 0.26, seep * 0.65 + sheen * 0.45 + moss_mask * 0.15) - 0.15 * m_grotto;
	METALLIC = 0.05;
	EMISSION = base * front_lift
		+ mix(rim_tint, air * 1.5, 0.6) * (rim * 0.26 + rim_side * 0.15)
		+ moss_col * lip * (0.07 + 0.06 * moss_tuft)
		+ mix(vec3(0.014, 0.075, 0.125), tip * 0.16, 0.35) * recede * mix(1.0, 0.22, m_abyss) * (1.0 - 0.5 * m_fungal) * (0.55 + 0.75 * tone + 0.45 * n1) * (1.0 - 0.4 * crevice) * (0.55 + 0.6 * clamp(dot(world_n, vec3(-0.5, 0.35, 0.79)), 0.0, 1.0))
		+ extra_emit;
	if (deep > 0.25 && recede < 0.5) {
		// Asleep in the dark until the slime comes near or a wave of light goes through.
		float worn = smoothstep(0.35, 0.95, deep) * smoothstep(0.18, 0.52, grain);
		float up = buried(v_world_pos.xy, n1);
		float step_w = 0.035;
		vec2 slope = vec2(buried(v_world_pos.xy + vec2(step_w, 0.0), n1), buried(v_world_pos.xy + vec2(0.0, step_w), n1));
		slope = (slope - up) / step_w * 0.16;
		float face = clamp(dot(normalize(vec3(-slope, 1.0)), vec3(-0.52, 0.62, 0.59)), 0.0, 1.0);
		float lifted = smoothstep(0.02, 0.35, up);
		vec2 to_slime = v_world_pos.xy - slime_light.zw;
		float near = exp(-dot(to_slime, to_slime) * 0.013);
		float wake = 0.040 + 0.085 * near + 0.38 * clamp(cave_light(v_world_pos.xy), 0.0, 1.4);
		EMISSION += mix(air * 1.6, cave_spark() * 0.75, 0.30) * (lifted * (0.10 + 1.1 * pow(face, 2.2))) * worn * wake;
		EMISSION *= 1.0 - 0.55 * worn * lifted * (1.0 - face);
		vec3 stone = geode(v_world_pos.xy, n1);
		if (stone.y > 0.0) {
			float in_rock = smoothstep(0.30, 0.75, deep);
			float call = 0.16 + 0.46 * near + 0.55 * clamp(cave_light(v_world_pos.xy), 0.0, 1.4);
			float breath = 0.85 + 0.15 * sin(TIME * 0.9 + v_world_pos.x * 0.3);
			EMISSION *= 1.0 - 0.7 * in_rock * stone.z;
			EMISSION += in_rock * call * breath * (mix(cave_air(), cave_spark(), 0.60) * stone.x * stone.z * 0.62 + cave_air() * stone.y * 0.55);
		}
		// Threads of light seep through the mountain, and every so often something runs along them.
		vec2 flat_ = v_world_pos.xy;  // never the depth: slabs meet at different ones
		float way = light_way(flat_);
		float way_w = max(fwidth(way), 0.00001);
		float steep = way_w / max(fwidth(flat_.x) + fwidth(flat_.y), 0.0001);
		float thread = (smoothstep(1.6, 0.2, abs(way) / way_w) + 0.30 * exp(-abs(way) / max(steep, 0.01) * 5.0))
			* smoothstep(0.03, 0.10, steep);
		// Only a line that goes somewhere: a small ring closes on itself and looks like an eye.
		vec2 across = vec2(dFdx(way) / max(abs(dFdx(flat_.x)), 0.00001), dFdy(way) / (abs(dFdy(flat_.y)) > 0.00001 ? dFdy(flat_.y) : 0.00001));
		across = across / max(length(across), 0.0001) * 4.5;
		thread *= smoothstep(0.05, 0.40, light_way(flat_ + across)) * smoothstep(0.05, 0.40, -light_way(flat_ - across));
		float stretch = smoothstep(0.46, 0.62, noise3(vec3(v_world_pos.xy * 0.075, 21.0)));
		float run = pow(0.5 + 0.5 * sin(v_world_pos.x * 0.55 + v_world_pos.y * 0.38 - TIME * 0.9), 10.0);
		EMISSION += mix(cave_air() * 1.4, cave_spark(), 0.35) * thread * stretch * smoothstep(0.35, 0.9, deep) * (1.0 - lifted) * (1.0 - stone.z)
			* (0.040 + 0.10 * near + 0.22 * run + 0.35 * clamp(cave_light(v_world_pos.xy), 0.0, 1.4));
	}
	if (recede > 0.3 && recede < 0.9) {
		// Dripstones grew ring by ring: swollen tiers with dark necks, wet streaks down their
		// sides, light only on the side it comes from.
		float turn = clamp(dot(world_n, normalize(vec3(-0.75, 0.25, 0.55))), 0.0, 1.0);
		float ring = 0.5 + 0.5 * sin(v_world_pos.y * 13.0 + n1 * 6.0 + sin(v_world_pos.x * 3.0) * 1.2);
		float streak = noise3(vec3(v_world_pos.x * 8.0, v_world_pos.y * 0.8, v_world_pos.z * 8.0));
		float wet = smoothstep(0.58, 0.80, streak) * turn;
		ALBEDO = base * 0.5;
		EMISSION = air * (0.035 + 0.30 * turn * turn) * (0.45 + 0.55 * ring) * (0.45 + 0.90 * streak)
			+ mix(air, cave_spark(), 0.35) * wet * 0.16
			+ air * (rim_side * 0.10 + 0.5 * cave_light(v_world_pos.xy) * turn);
	}
	if (recede > 0.9) {
		// A pillar far behind the ledge it carries: only its shape in the dusk, a little
		// lighter on the side the light comes from.
		float lit = clamp(dot(world_n, vec3(-0.6, 0.30, 0.74)), 0.0, 1.0);
		vec3 haze = mix(air, vec3(dot(air, vec3(0.30, 0.50, 0.20))), 0.30 + 0.25 * m_abyss + 0.15 * m_fungal);
		ALBEDO = air * 0.012;
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
		// Drawn like the spires in the painting: long soft flutes, mist gathering at the foot.
		float x = v_world_pos.x + 0.35 * sin(v_world_pos.y * 0.31 + v_world_pos.x * 0.2);
		float flute = 0.5 + 0.28 * sin(x * 2.3) + 0.15 * sin(x * 5.1 + 1.0 + 0.4 * sin(v_world_pos.y * 0.5)) + 0.07 * sin(x * 11.7 + v_world_pos.y * 0.25);
		// Long fibres run up it, split by a few deep clefts; moss has crept up the lit side.
		float along = v_world_pos.y * 0.55 + n1 * 1.2;
		float fibre = noise3(vec3(x * 5.2 + world_n.x * 1.5, along, v_world_pos.z * 3.0));
		float fine = noise3(vec3(x * 13.0 + world_n.x * 3.0, along * 2.6, v_world_pos.z * 7.0));
		float cleft = smoothstep(0.42, 0.22, fibre);
		float grown = smoothstep(0.50, 0.72, n1 + 0.22 * lit) * lit;
		EMISSION = haze * (0.030 + 0.035 * flute * flute + 0.17 * lit * lit + 0.05 * rim_side) * mix(1.0, 0.85, m_abyss)
			* (0.62 + 0.42 * fibre + 0.34 * fine * fine) * (1.0 - 0.62 * cleft);
		EMISSION = mix(EMISSION, m_tint * (0.10 + 0.30 * lit) * (0.6 + 0.7 * fine), 0.45 * grown);
	}
	// Never below black: the glow would make a flash of it.
	ALBEDO = max(ALBEDO, vec3(0.0));
	EMISSION = max(EMISSION, vec3(0.0));
}


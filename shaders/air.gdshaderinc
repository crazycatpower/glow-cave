// The air of the zone the camera is in: one colour that everything standing in the
// cave leans toward, so painted plants, stone, crystals and creatures share a light.
// CaveBackdrop.blend_vista keeps both globals up to date in every scene.
global uniform vec4 stage_biome;   // amber, spire, abyss, fungal
global uniform vec2 stage_ground;  // grotto, 1 while the globals above are in use

// Light the slime brings back (see LightWave): rings running out over the cave, a glow that
// follows it, and the whole cave once a stage has been woken.
global uniform vec4 wave_a;   // centre x, y, radius, strength
global uniform vec4 wave_b;
global uniform vec4 wave_c;
global uniform vec4 slime_light;  // where the slime is, and where it was a moment ago
global uniform float cave_awake;

vec3 cave_air_srgb() {
	vec3 a = vec3(0.30, 0.62, 0.54);
	a = mix(a, vec3(0.20, 0.58, 0.72), stage_ground.x);
	a = mix(a, vec3(0.70, 0.56, 0.34), stage_biome.x);
	a = mix(a, vec3(0.32, 0.58, 0.76), stage_biome.y);
	a = mix(a, vec3(0.34, 0.33, 0.72), stage_biome.z);
	return mix(a, vec3(0.58, 0.38, 0.76), stage_biome.w);
}

vec3 cave_air() {
	return pow(cave_air_srgb(), vec3(2.2));
}

// What the shadows are filled with. Mostly the same air; in the amber halls only the light is
// gold, and the dark keeps the deep blue of the rest of the cave.
vec3 cave_dusk_srgb() {
	return mix(cave_air_srgb(), vec3(0.23, 0.42, 0.58), stage_biome.x);
}

vec3 cave_dusk() {
	return pow(cave_dusk_srgb(), vec3(2.2));
}

// A direction that is always one: some meshes come to a point where the normal has no length,
// and a single invalid pixel is enough for the glow to turn it into a flash.
vec3 unit(vec3 v) {
	float l = dot(v, v);
	return l > 1e-14 ? v * inversesqrt(l) : vec3(0.0, 1.0, 0.0);
}

// Keeps a colour's brightness but turns its hue toward the air by `k`.
vec3 in_air(vec3 c, float k) {
	vec3 a = cave_air();
	const vec3 W = vec3(0.2126, 0.7152, 0.0722);
	return mix(c, a * dot(c, W) / dot(a, W), k);
}

// The rock keeps its outline near the z = 0 play plane (see rock_3d). Whatever grows on it
// in front of or behind that plane has to follow, or it floats off its ledge. `root` is
// where the plant holds on, in world space; the result is a world space offset.
vec3 cave_shift(vec3 root, vec3 eye) {
	return eye.z > 12.0 ? vec3((eye.xy - root.xy) * (0.82 * root.z / eye.z), 0.0) : vec3(0.0);
}

float light_ring(vec4 w, vec2 p) {
	float d = distance(p, w.xy) - w.z;
	return 2.0 * w.w * (d > 0.0 ? exp(-d * d * 0.9) : 0.55 * exp(-d * d * 0.35) + 0.45 * exp(d * 0.22));
}

// How strongly something at `p` (world x, y) answers right now; about 1 in the front of a wave.
float cave_light(vec2 p) {
	float l = light_ring(wave_a, p) + light_ring(wave_b, p) + light_ring(wave_c, p);
	vec2 a = p - slime_light.xy;
	vec2 b = p - slime_light.zw;
	l += 0.26 * exp(-dot(a, a) * 0.22) + 0.16 * exp(-dot(b, b) * 0.13);
	return max(l + cave_awake * (0.27 + 0.08 * sin(TIME * 0.8 + p.x * 0.35 + p.y * 0.22)), -0.34);  // in the held breath things go dim, never below black
}

// The colour it answers in: the zone's own air, bright, with a breath of warmth.
vec3 cave_spark() {
	vec3 a = cave_air();
	return mix(a / max(a.r, max(a.g, a.b)), vec3(1.0, 0.86, 0.58), 0.22);
}

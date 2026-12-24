shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;

// The jelly's shape comes from SlimeVisual's soft-body ring (32 sim points upsampled
// to 64 in the XY plane, player-local metres). Each sphere vertex is mapped onto that ring by
// its angle around Z, so the 3D body is the simulated outline "inflated" toward
// the camera. No canned poses: whatever the ring does, the mesh does.
#include "res://shaders/air.gdshaderinc"
const int N = 64;
uniform vec2 ring[64];
uniform vec2 ring_c = vec2(0.0, 0.375);
uniform float radius = 0.5;
uniform float depth = 0.46;

uniform vec4 body_color : source_color = vec4(0.065, 0.42, 0.21, 0.88);
uniform vec4 deep_color : source_color = vec4(0.018, 0.16, 0.075, 1.0);
uniform vec4 rim_color : source_color = vec4(0.38, 1.15, 0.58, 1.0);
uniform vec4 core_color : source_color = vec4(0.22, 0.92, 0.46, 1.0);
uniform float glow = 1.0;
uniform float ghost_alpha = 1.0;
uniform float frail = 0.0;  // just hurt: a bright, clear bubble
// Forms: 0 = normal jelly. hard -> stone shell with glowing seams. bouncy -> clearer, springier rubber.
uniform float hard = 0.0;
uniform float bouncy = 0.0;
// Pseudopod (the tentacle): the stretched part of the ring is made round in Z instead of
// a body-thick fin. arm_hw0 = half width at the body, arm_hw1 = at the tip.
uniform sampler2D behind : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float arm_amt = 0.0;
uniform float arm_len = 1.0;
uniform float arm_hw0 = 0.25;
uniform float arm_hw1 = 0.08;

varying vec3 v_local_p;

float h1(float x) { return fract(sin(x * 91.7) * 4375.85); }

// Small bubbles that drift up through the jelly: x = bright rim, y = catchlight.
vec2 bubbles(vec2 p, vec2 tilt) {
	vec2 sum = vec2(0.0);
	for (int i = 0; i < 6; i++) {
		float k = float(i);
		float life = fract(TIME * (0.07 + 0.05 * h1(k)) + h1(k + 9.0));
		float size = 0.018 + 0.030 * h1(k + 4.0);
		vec2 at = vec2((h1(k + 2.0) - 0.5) * 0.56 + 0.025 * sin(TIME * 1.3 + k * 2.1), -0.30 + 0.62 * life);
		vec2 d = p - at - tilt * (0.02 + 0.05 * h1(k + 6.0));
		float r = length(d) / size;
		float on = smoothstep(0.0, 0.15, life) * smoothstep(1.0, 0.8, life);
		sum.x += on * smoothstep(1.0, 0.82, r) * smoothstep(0.35, 0.95, r);
		sum.y += on * smoothstep(0.42, 0.1, length(d / size - vec2(-0.35, 0.38)));
	}
	return sum;
}

vec2 ring_at(float t) {
	int i1 = int(floor(t));
	float f = t - float(i1);
	i1 = i1 % N;
	int i0 = (i1 + N - 1) % N;
	int i2 = (i1 + 1) % N;
	int i3 = (i1 + 2) % N;
	vec2 p0 = ring[i0];
	vec2 p1 = ring[i1];
	vec2 p2 = ring[i2];
	vec2 p3 = ring[i3];
	float f2 = f * f;
	float f3 = f2 * f;
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * f + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * f2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * f3);
}

vec3 deform(vec3 u) {
	// Ring point i rests at simulation angle 2*pi*i/N, measured y-down.
	float a = -atan(u.y, u.x);
	float t = fract(a / TAU) * float(N);
	vec2 rp = ring_at(t) - ring_c;
	float rho = length(u.xy);
	float lr = length(rp);
	// Thin where the jelly is squeezed, plump where it bulges; softly squared Z profile.
	float d = depth * (0.72 + 0.28 * clamp(lr / radius, 0.45, 1.5));
	float uz = sign(u.z) * pow(abs(u.z), 0.76);
	if (arm_amt > 0.0) {
		float s = rho * lr;
		float in_arm = smoothstep(radius * 1.15, radius * 1.7, lr) * smoothstep(radius * 0.75, radius * 1.45, s);
		float k = clamp((s - radius) / max(arm_len - radius, 0.05), 0.0, 1.0);
		float hw = mix(arm_hw0, arm_hw1, sqrt(k)) * 1.1;
		d = mix(d, min(d, hw), in_arm * arm_amt);
	}
	return vec3(ring_c + rp * rho, uz * d);
}

void vertex() {
	NORMAL = unit(NORMAL);
	vec3 u = normalize(VERTEX);
	vec3 ref = abs(u.z) < 0.95 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
	vec3 ta = normalize(cross(ref, u));
	vec3 bi = normalize(cross(u, ta));
	float eps = 0.03;
	vec3 p0 = deform(u);
	vec3 p1 = deform(normalize(u + ta * eps));
	vec3 p2 = deform(normalize(u + bi * eps));
	VERTEX = p0;
	v_local_p = p0 - vec3(ring_c, 0.0);
	vec3 n = cross(p1 - p0, p2 - p0);
	n = length(n) > 1e-8 ? normalize(n) : u;
	NORMAL = dot(n, u) < 0.0 ? -n : n;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float ndotv = clamp(dot(n, normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 2.25);
	// NORMAL is view space here; "up" is close enough for a side-on camera.
	float up_lit = smoothstep(-0.35, 0.92, n.y);
	float sss_belly = smoothstep(0.25, -0.78, n.y) * (0.35 + 0.65 * fresnel);

	// Living jelly: a lamp in the middle, a darker skin around it, a thin bright edge. The
	// foot sinks into shade and the crown takes a little of the cave's own hue.
	vec3 air = cave_air();
	float foot = smoothstep(-0.46, 0.34, v_local_p.y);
	// The light inside swims: it stays behind when the slime starts and runs ahead when it stops.
	vec2 slosh = clamp((slime_light.zw - slime_light.xy) * 0.22, vec2(-0.16), vec2(0.16));
	vec2 q = (v_local_p.xy - vec2(0.0, 0.05) - slosh) / max(radius, 0.01);
	float lamp = exp(-dot(q, q) * 1.9);
	vec3 col = mix(deep_color.rgb, body_color.rgb, 0.35 + 0.65 * foot);
	col = mix(col, vec3(0.02, 0.22, 0.20), sss_belly * 0.45);
	col = in_air(col, 0.12) * mix(0.42, 1.0, smoothstep(0.10, 0.75, ndotv)) * mix(0.55, 1.0, foot);

	ALBEDO = col;
	ROUGHNESS = 0.07;
	SPECULAR = 0.85;
	CLEARCOAT = 0.88;
	CLEARCOAT_ROUGHNESS = 0.06;

	// Subtle internal bioluminescent fluid shimmer inside the gelatinous body.
	float shimmer = sin(v_local_p.x * 7.5 + TIME * 2.2) * cos(v_local_p.y * 7.5 - TIME * 1.7) * 0.5 + 0.5;
	float inner_caustic = smoothstep(0.45, 0.95, shimmer) * pow(ndotv, 1.4);

	// Crisp wet-jelly key highlight (upper-left) + tiny secondary catchlight.
	float hl = pow(max(dot(n, normalize(vec3(-0.44, 0.66, 0.61))), 0.0), 48.0);
	float hl_soft = pow(max(dot(n, normalize(vec3(-0.44, 0.66, 0.61))), 0.0), 9.0);
	float hl2 = pow(max(dot(n, normalize(vec3(0.55, -0.35, 0.72))), 0.0), 22.0);

	vec3 rim = mix(rim_color.rgb, air * 2.6, 0.35) * pow(1.0 - ndotv, 3.2) * (0.40 + 0.75 * up_lit);
	vec3 inner = mix(core_color.rgb, vec3(0.75, 1.0, 0.45), 0.30 * lamp) * (0.40 * lamp * ndotv + 0.07 * foot + 0.10 * sss_belly + 0.07 * inner_caustic);
	EMISSION = (rim * 0.62 + inner + vec3(0.92, 1.0, 0.95) * (hl * 0.52 + hl_soft * 0.05 + hl2 * 0.06)) * glow * ghost_alpha;

	ALPHA = clamp(mix(body_color.a, 0.97, fresnel) * ghost_alpha, 0.0, 1.0);

	// Seen through: the cave behind, bent and upside down like in a drop of water.
	float clear = (1.0 - hard) * smoothstep(0.06, 0.55, ndotv) * (0.42 + 0.30 * bouncy);
	vec2 lens = v_local_p.xy / max(radius, 0.01);
	vec2 bend = lens * (0.35 + 0.65 * dot(lens, lens)) * vec2(0.030, 0.052);
	vec3 through = textureLod(behind, SCREEN_UV - vec2(bend.x, -bend.y), 2.0).rgb;
	through *= through * 0.6 + 0.42;
	through *= mix(vec3(0.22, 0.95, 0.42), vec3(0.26, 0.80, 0.62), bouncy);
	vec2 bub = bubbles(v_local_p.xy, n.xy) * (1.0 - hard) * smoothstep(0.3, 0.8, ndotv);
	ALBEDO *= 1.0 - 0.75 * clear;
	EMISSION += (through * clear + mix(core_color.rgb, vec3(0.8, 1.0, 0.8), 0.4) * (0.20 * bub.x + 0.55 * bub.y)) * ghost_alpha;
	ALPHA = mix(ALPHA, ghost_alpha, clear);

	// 彈性: lighter, clearer rubber with a bright wet rim.
	if (bouncy > 0.001) {
		ALBEDO = mix(ALBEDO, vec3(0.16, 0.62, 0.48), bouncy * 0.55);
		EMISSION += (rim_color.rgb * fresnel * 0.35 + vec3(1.0) * hl * 0.25) * bouncy * glow;
		ALPHA = mix(ALPHA, clamp(mix(0.62, 0.95, fresnel), 0.0, 1.0) * ghost_alpha, bouncy);
	}
	// 硬化: opaque, polished river-stone shell (slick, wet sheen); the light inside only shows through thin seams.
	if (hard > 0.001) {
		vec2 sp = v_local_p.xy * 9.0;
		float seam = abs(sin(sp.x + sin(sp.y * 0.8) * 1.6)) * abs(sin(sp.y * 1.1 + sin(sp.x * 0.7) * 1.3));
		float vein = 1.0 - smoothstep(0.0, 0.12, seam);
		vec3 stone = mix(vec3(0.10, 0.12, 0.13), vec3(0.20, 0.24, 0.25), up_lit);
		ALBEDO = mix(ALBEDO, stone, hard);
		ROUGHNESS = mix(ROUGHNESS, 0.16, hard);
		SPECULAR = mix(SPECULAR, 0.7, hard);
		CLEARCOAT = mix(CLEARCOAT, 1.0, hard);
		CLEARCOAT_ROUGHNESS = mix(CLEARCOAT_ROUGHNESS, 0.05, hard);
		EMISSION = mix(EMISSION, core_color.rgb * vein * 0.55 + rim_color.rgb * fresnel * 0.12
			+ vec3(0.85, 0.95, 1.0) * (hl * 0.7 + hl_soft * 0.05 + hl2 * 0.12), hard);  // wet polished sheen
		ALPHA = mix(ALPHA, ghost_alpha, hard);
	}
	if (frail > 0.001) {
		float skin = pow(1.0 - ndotv, 1.5);
		vec3 film = mix(core_color.rgb, vec3(0.70, 1.0, 0.85), 0.35 + 0.4 * skin);
		ALBEDO *= 1.0 - 0.8 * frail;
		EMISSION = mix(EMISSION, film * (0.34 + 0.75 * skin + 0.18 * up_lit) + vec3(0.9, 1.0, 0.95) * hl, frail);
		ALPHA = mix(ALPHA, clamp(0.34 + 0.70 * skin + hl, 0.0, 1.0), frail);
	}
	// Never below black: the glow would make a flash of it.
	ALBEDO = max(ALBEDO, vec3(0.0));
	EMISSION = max(EMISSION, vec3(0.0));
}

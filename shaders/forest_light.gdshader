shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, blend_add;

// Angled shafts and two scales of drifting pollen, sampled in the plane's
// own coordinates. Perspective gives each veil a different speed.
uniform vec3 glow : source_color = vec3(0.54,0.91,0.93);
uniform float strength = 1.0;
varying vec2 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xy;
}

float hash(vec2 p) {
	vec3 v = fract(vec3(p.xyx) * vec3(0.1031,0.1030,0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float mote(vec2 pos, float size) {
	vec2 cell = floor(pos);
	float seed = hash(cell);
	vec2 q = fract(pos)-0.5;
	q -= vec2(sin(TIME * 0.64 + seed * 53.),cos(TIME * 0.37 + seed * 80.)) * 0.31;
	float dist = length(q) / size;
	return (exp(-dist*dist*75.) + 0.12*exp(-dist*dist*4.))
		* smoothstep(0.48,0.96,seed) * (0.6 + 0.4*sin(TIME*1.3+seed*30.0));
}

void fragment() {
	float u = world.x - world.y * 0.34 + sin(TIME * 0.21 + world.y * 0.06) * 0.45;
	float cone = 0.5 + 0.5 * cos(u * 0.48 + sin(u*0.23));
	float filaments = sin(u * 3.1 + TIME * 0.16) * sin(1.7 * u + TIME * 0.09);
	float shaft = pow(cone, 6.) * (0.64 + 0.22*filaments + 0.14*sin(u*9.2));
	float falloff = 1.0 - smoothstep(0.03,0.93,SCREEN_UV.y);
	float dust = mote(world*0.56 - vec2(0.045,0.13)*TIME,0.16);
	dust += mote(world*0.32 + vec2(0.06,-0.057)*TIME,0.13) * 0.64;
	ALBEDO = glow * shaft * falloff * 0.19 + mix(glow,vec3(1.0,0.73,0.39),0.45) * dust * (0.36+shaft*2.0);
	ALPHA = strength;
	// Never below black: the glow would make a flash of it.
	ALBEDO = max(ALBEDO, vec3(0.0));
}

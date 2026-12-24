// The stage's view of its painting: which part of it stands behind a point of the screen.
// Needs vista.gdshaderinc. CaveBackdrop.frame() sets the uniforms (lend() for other rock).
uniform float energy = 1.0;
uniform vec4 travel = vec4(60.0, 22.0, 184.0, 78.0);  // where the camera can go: middle, half size
uniform float span = 0.832;   // how much of the painting one screen shows
uniform float flip = 0.0;     // 1: the painting seen mirrored

vec2 outlook(vec2 screen, vec2 eye) {
	vec2 pan = clamp((eye - travel.xy) / vec2(travel.z, -travel.w), vec2(-1.0), vec2(1.0));
	vec2 uv = (screen - 0.5) * span + 0.5 + pan * (1.0 - span) * 0.48;
	uv.x = mix(uv.x, 1.0 - uv.x, flip);
	return uv;
}

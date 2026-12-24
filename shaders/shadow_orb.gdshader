shader_type spatial;
render_mode cull_back, unshaded;

// A clot of shadow with a burning violet edge.
uniform vec3 tint = vec3(0.85, 0.28, 1.35);
varying vec3 v_obj;

void vertex() {
	v_obj = VERTEX;
	vec3 q = VERTEX * 11.0;
	float w = sin(q.x + TIME * 7.0) * sin(q.y - TIME * 6.0) * sin(q.z + TIME * 5.0);
	VERTEX += NORMAL * w * 0.055;
}

void fragment() {
	float face = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float swirl = sin(v_obj.y * 16.0 + v_obj.x * 9.0 + sin(v_obj.x * 14.0 - TIME * 5.0) * 1.4 + TIME * 4.0);
	float wisp = smoothstep(0.55, 1.0, swirl) * smoothstep(0.1, 0.7, 1.0 - face);
	float edge = pow(1.0 - face, 2.2);
	ALBEDO = vec3(0.012, 0.004, 0.03) + tint * (edge * 0.95 + wisp * 0.4) + vec3(0.5, 0.35, 0.6) * pow(1.0 - face, 6.0);
	// Never below black: the glow would make a flash of it.
	ALBEDO = max(ALBEDO, vec3(0.0));
}

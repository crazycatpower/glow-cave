shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never;

#include "res://shaders/air.gdshaderinc"
uniform sampler2D plants : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 focus = vec2(0.5,0.55);
uniform float plane = 0.;
uniform float sink = 0.0;
varying flat vec4 info;
varying float v_lit;

void vertex() {
	info = INSTANCE_CUSTOM;
	float weight = info.y < 0.5 ? smoothstep(0.46,1.0,UV.y) : smoothstep(0.24,0.92,1.0-UV.y);
	if (plane < 5.0 && CAMERA_POSITION_WORLD.z > 12.0) {
		vec3 world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
		vec2 shift = (CAMERA_POSITION_WORLD.xy-world.xy)*(0.82*world.z/CAMERA_POSITION_WORLD.z);
		VERTEX += (inverse(MODEL_MATRIX)*vec4(shift,0.0,0.0)).xyz;
	}
	if (plane > 5.0) { VERTEX.y -= info.y * sink * 0.34; }  // off the things the slime lands on
	v_lit = plane > 0.0 ? 0.0 : cave_light((MODEL_MATRIX * vec4(VERTEX,1.0)).xy);
	float wind = TIME * 0.89 + MODEL_MATRIX[3].x * 0.63;
	VERTEX.x += weight*weight*(sin(wind) + 0.45*sin(wind*1.64 + UV.x*3.0))*0.016;
}

void fragment() {
	vec2 p = UV;
	if (info.z > 0.5) { p.x = 1.0 - p.x; }
	vec4 tex = texture(plants, (p*0.986+0.007+info.xy)*0.5);
	float mask = smoothstep(0.024,0.33,tex.a);
	vec3 pigment = tex.rgb * vec3(0.72,0.94,1.0) * info.w;
	float exposed = info.y < 0.5 ? smoothstep(0.36,0.77,p.y) : smoothstep(0.19,0.57,1.0-p.y);
	pigment *= mix(0.14,0.91,exposed);
	if (plane > 0.0) {
		vec2 offset = (SCREEN_UV-focus)*vec2(1.65,1.0);
		mask *= smoothstep(0.10, 0.26, length(offset));
		if (plane > 5.0) {
			pigment = pigment * 0.035 + vec3(0.001,0.002,0.006);
			mask *= smoothstep(0.24, 0.46, length((SCREEN_UV-0.5)*vec2(1.05,1.0)));
		}
	} else {
		pigment = pigment*0.58 + vec3(0.003,0.012,0.021);
	}
	ALBEDO = in_air(pigment, plane > 5.0 ? 0.0 : 0.30);
	ALBEDO += (ALBEDO * 1.7 + cave_spark() * dot(tex.rgb, vec3(0.3)) * 0.28) * v_lit * (0.25 + 0.75 * exposed);
	ALPHA = tex.a * mask;
	// Never below black: the glow would make a flash of it.
	ALBEDO = max(ALBEDO, vec3(0.0));
}

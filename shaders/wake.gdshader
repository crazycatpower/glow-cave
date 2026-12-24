shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

// The light a flying slime leaves in the damp air: bright by the body, thinning into
// threads behind it. UV.x runs back along the path, UV.y across; COLOR.a = strength there.
#include "res://shaders/air.gdshaderinc"
uniform vec3 tint = vec3(0.35, 1.0, 0.72);

void fragment() {
	float across = abs(UV.y * 2.0 - 1.0);
	float back = UV.x;
	float body = pow(max(1.0 - across, 0.0), 1.6) * pow(1.0 - back, 2.2);
	float threads = 0.5 + 0.5 * sin(UV.y * 25.0 + sin(back * 7.0 - TIME * 2.0) * 1.6);
	float soft = body * mix(0.7, 0.25 + 1.1 * threads * threads, smoothstep(0.05, 0.5, back));
	vec3 hue = mix(tint, cave_air() / max(max(cave_air().r, cave_air().g), max(cave_air().b, 0.001)), 0.35 * back);
	ALBEDO = hue * soft * COLOR.a * 0.75;
	// Never below black: the glow would make a flash of it.
	ALBEDO = max(ALBEDO, vec3(0.0));
}

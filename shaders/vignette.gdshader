shader_type canvas_item;
render_mode unshaded;

// The last pass over the picture, under the interface. It settles every layer into one
// palette: shadows fill with the zone's air, all hues lean a little toward it, and neon
// is calmed. Then the corners fall into the dark.
#include "res://shaders/air.gdshaderinc"
uniform sampler2D scene : hint_screen_texture, filter_nearest, repeat_disable;
uniform vec4 vignette_color : source_color = vec4(0.008, 0.018, 0.036, 1.0);
uniform float inner = 0.66;
uniform float outer = 1.46;
uniform float strength : hint_range(0.0, 1.0) = 0.46;
uniform float grade : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec3 c = texture(scene, SCREEN_UV).rgb;
	const vec3 W = vec3(0.2126, 0.7152, 0.0722);
	vec3 air = cave_air_srgb();
	float light = dot(c, W);
	float top = max(max(c.r, c.g), c.b);
	float sat = (top - min(min(c.r, c.g), c.b)) / max(top, 0.001);
	vec3 g = mix(c, vec3(light), 0.30 * smoothstep(0.62, 1.0, sat) * smoothstep(0.12, 0.55, top));
	vec3 dusk = cave_dusk_srgb();
	vec3 lean = mix(dusk, air, smoothstep(0.10, 0.45, light));
	g = mix(g, lean * light / dot(lean, W), 0.13);
	g += dusk * 0.055 * (1.0 - smoothstep(0.0, 0.26, light));
	c = mix(c, g, grade);
	c *= 1.0 + 0.24 * min(cave_awake, 0.0) + 0.05 * max(cave_awake, 0.0);  // the cave holds its breath, or wakes

	vec2 uv = UV * 2.0 - 1.0;
	float d = length(uv * vec2(0.86, 1.04));
	float vig = smoothstep(inner, outer, d) * strength;
	// Subtle bottom-corner atmospheric grounding + interleaved gradient noise dither
	// so dark cavern twilight gradients never show 8-bit color banding.
	vig += smoothstep(0.35, 1.15, UV.y) * smoothstep(0.45, 1.25, abs(uv.x)) * 0.08;
	float ign = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	c = mix(c, vignette_color.rgb, clamp(vig, 0.0, 0.85)) + (ign - 0.5) * (1.8 / 255.0);
	COLOR = vec4(max(c, vec3(0.0)), 1.0);
}

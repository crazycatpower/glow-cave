shader_type canvas_item;
render_mode unshaded;

uniform vec4 vignette_color : source_color = vec4(0.008, 0.018, 0.036, 1.0);
uniform float inner = 0.66;
uniform float outer = 1.46;
uniform float strength : hint_range(0.0, 1.0) = 0.46;

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float d = length(uv * vec2(0.86, 1.04));
	float vig = smoothstep(inner, outer, d) * strength;
	// Subtle bottom-corner atmospheric grounding + interleaved gradient noise dither
	// so dark cavern twilight gradients never show 8-bit color banding.
	vig += smoothstep(0.35, 1.15, UV.y) * smoothstep(0.45, 1.25, abs(uv.x)) * 0.08;
	float ign = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	vec3 col = vignette_color.rgb + (ign - 0.5) * (1.8 / 255.0);
	COLOR = vec4(max(col, vec3(0.0)), clamp(vig, 0.0, 0.85));
}

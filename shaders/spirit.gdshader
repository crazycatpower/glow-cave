shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

// The old swimmers of the cave, come back as light: the very shapes that lie buried in the
// rock (see buried() in rock_3d), with their flesh of glow around the bones again.
// kind 0: the long fish with veils for fins. kind 1: the coiled shell trailing its arms.
#include "res://shaders/air.gdshaderinc"
uniform int kind = 0;
uniform float show = 1.0;    // 0 gone .. 1 there; it gathers from the head back
uniform float strength = 1.0;
uniform float pace = 1.0;
uniform vec2 sheet = vec2(20.0, 10.0);  // metres the quad covers

#include "res://shaders/spirit_shape.gdshaderinc"

void fragment() {
	vec2 p = (vec2(UV.x, 1.0 - UV.y) - 0.5) * sheet;
	float t = TIME * pace;
	vec2 light = kind == 0 ? fish(p, t) : coil(p, t);
	// It comes together from the head back, and leaves the same way.
	float order = 0.5 - p.x / sheet.x + 0.04 * sin(p.y * 5.0 + t);
	vec2 there = gathering(order, show);
	vec3 air = cave_air();
	vec3 hue = air / max(air.r, max(air.g, air.b));
	vec3 gold = vec3(1.0, 0.80, 0.46);
	vec3 col = mix(hue, gold, 0.30) * light.x + mix(vec3(1.0, 0.95, 0.86), hue, 0.25) * light.y;
	col *= there.x * (1.0 + 2.5 * there.y);
	ALBEDO = max(col, vec3(0.0)) * strength * 0.62;
	// Never below black: the glow would make a flash of it.
	ALBEDO = max(ALBEDO, vec3(0.0));
}

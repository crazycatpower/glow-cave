shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;

// The giant that swims behind everything: longer than the picture, no more than a darkness
// in the mist with the light of the cave along its back. A row of lamps runs down its
// flank; with every stage woken a further stretch of them burns.
#include "res://shaders/air.gdshaderinc"
uniform float show = 1.0;
uniform float lit = 1.0;                // how much of the row burns, from the head back
uniform float lid = 0.0;                // 1: the eye is closed
uniform vec2 sheet = vec2(92.0, 44.0);  // metres the quad covers
#include "res://shaders/colossus_shape.gdshaderinc"

void fragment() {
	vec4 it = giant((vec2(UV.x, 1.0 - UV.y) - 0.5) * sheet, TIME, cave_air(), lit, lid);
	ALBEDO = it.rgb;
	ALPHA = it.a * show;
	// Never below black: the glow would make a flash of it.
	ALBEDO = max(ALBEDO, vec3(0.0));
}

shader_type canvas_item;
render_mode blend_add;

// The old swimmers on the painted pages (title, ending). See spirit.gdshader.
#include "res://shaders/spirit_shape.gdshaderinc"
uniform int kind = 0;
uniform float show = 0.0;
uniform float strength = 1.0;
uniform vec3 hue = vec3(0.45, 0.95, 1.0);
uniform bool mirrored = false;  // its image in the still water
const vec2 SHEET = vec2(20.0, 10.0);

void fragment() {
	vec2 at = vec2(UV.x, 1.0 - UV.y);
	if (mirrored) {
		at.y = 1.0 - at.y;
		at.x += 0.006 * sin(UV.y * 60.0 + TIME * 1.7);
	}
	vec2 p = (at - 0.5) * SHEET;
	vec2 light = kind == 0 ? fish(p, TIME) : coil(p, TIME);
	vec2 there = gathering(0.5 - p.x / SHEET.x + 0.04 * sin(p.y * 5.0 + TIME), show);
	vec3 col = mix(hue, vec3(1.0, 0.80, 0.46), 0.30) * light.x + mix(vec3(1.0, 0.95, 0.86), hue, 0.25) * light.y;
	COLOR = vec4(max(col, vec3(0.0)) * there.x * (1.0 + 2.5 * there.y) * strength * 0.75, 1.0);
}

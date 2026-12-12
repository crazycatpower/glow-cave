extends Control
## The family portrait on the first and last pages reflects the actual journey.
const INK := Color("081723")
const MINT := Color("a8f5e5")
const GOLD := Color("ffdb91")
var heading: String
var lines: Array[String]
var prompt: String
var lights: Array[Color]
var elapsed := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	elapsed += delta
	queue_redraw()


func _line(y: float, content: String, px: int, tint: Color) -> void:
	draw_string(ThemeDB.fallback_font, Vector2(0, y), content,
		HORIZONTAL_ALIGNMENT_CENTER, size.x, px, tint)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(INK, 0.85))
	var center := size * 0.5
	var x := center.x
	var y := center.y
	for i in 48:
		var a := i * 2.4
		var p := center + Vector2(cos(a) * 1.9, sin(a)) * (185 + i * 4)
		draw_circle(p, 1.0 + i % 2, Color(MINT, 0.27 + sin(elapsed + i) * 0.18))
	# A drop looking up at the lights above the spring.
	var drop := Vector2(x, y - 136 + sin(elapsed * 2) * 3)
	for r in range(70, 20, -5):
		draw_circle(drop, r, Color(MINT, 0.026))
	draw_circle(drop, 22, MINT)
	for side in [-1, 1]:
		draw_circle(drop + Vector2(side * 8, -4), 3.5, INK)
		draw_line(Vector2(x + side * 36, y - 109), Vector2(x + side * 188, y - 109), Color(MINT, 0.5), 1.5)
	for i in lights.size():
		var p := Vector2(x + (i - 1) * 56, y - 200 + abs(i - 1) * 23 + sin(elapsed * 2 + i) * 5)
		for r in range(28, 5, -3):
			draw_circle(p, r, Color(lights[i], 0.06))
		draw_circle(p, 6, lights[i])
	_line(y - 49, heading, 34, GOLD)
	for i in lines.size():
		_line(y + 7 + i * 36, lines[i], 21, Color("e3f5fa"))
	_line(y + 165, prompt, 18, MINT)
	_line(y + 217, "〔 Enter 〕  繼續", 16, GOLD)

extends Control
## The family portrait on the first and last pages reflects the actual journey.
const INK := Color("081723")
const MINT := Color("a8f5e5")
const GOLD := Color("ffdb91")
var growth := false
var learned: Array[bool] = []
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


@onready var _frame := _panel()


func _panel() -> StyleBoxFlat:
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color("081b29f8")
	frame.set_corner_radius_all(22)
	frame.set_border_width_all(1)
	frame.border_color = Color(MINT, 0.3)
	return frame


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(INK, 0.85))
	var center := size * 0.5
	if growth:
		var panel := Rect2(center - Vector2(438, 263), Vector2(876, 526))
		draw_style_box(_frame, panel)
	var x := center.x
	var y := center.y
	for i in range(0 if growth else 48):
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
		if growth:
			var tint := MINT if learned[i] else Color("b3c3cf")
			var pos := Vector2(x - 313, y + 2 + i * 41)
			draw_rect(Rect2(pos - Vector2(24,25), Vector2(674,37)), Color(tint, 0.065))
			draw_circle(pos - Vector2(5,7), 5, tint, learned[i], -1 if learned[i] else 1.5, true)
			draw_string(ThemeDB.fallback_font, pos + Vector2(14,0), "已習得" if learned[i] else "未習得", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, tint)
			draw_string(ThemeDB.fallback_font, pos + Vector2(102,0), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, tint)
		else:
			_line(y + 7 + i * 36, lines[i], 21, Color("e3f5fa"))
	_line(y + (181 if growth else 165), prompt, 18, MINT)
	_line(y + 217, "〔 I 〕  返回洞窟" if growth else "〔 Enter 〕  繼續", 16, GOLD)

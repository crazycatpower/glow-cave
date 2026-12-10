extends Control
## Ornamental crystal-tablet frame drawn behind the pause menu text (visual only).


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _draw_diamond(c: Vector2, rx: float, ry: float, col: Color, filled := true) -> void:
	var pts := PackedVector2Array([c + Vector2(0, -ry), c + Vector2(rx, 0), c + Vector2(0, ry), c + Vector2(-rx, 0)])
	if filled:
		draw_colored_polygon(pts, col)
	else:
		pts.append(pts[0])
		draw_polyline(pts, col, 1.4, true)


func _rule(cx: float, y: float, half_w: float) -> void:
	var line_col := Color(0.58, 0.90, 1.0, 0.55)
	var gem_col := Color(0.78, 0.96, 1.0, 0.9)
	draw_line(Vector2(cx - half_w, y), Vector2(cx - 16.0, y), line_col, 1.5, true)
	draw_line(Vector2(cx + 16.0, y), Vector2(cx + half_w, y), line_col, 1.5, true)
	_draw_diamond(Vector2(cx, y), 6.5, 4.2, gem_col, false)
	_draw_diamond(Vector2(cx - 18.0, y), 2.4, 2.4, gem_col)
	_draw_diamond(Vector2(cx + 18.0, y), 2.4, 2.4, gem_col)


func _draw() -> void:
	var vp := size
	var cx := vp.x * 0.5
	var cy := vp.y * 0.5
	var outer := Rect2(cx - 306.0, cy - 180.0, 612.0, 360.0)
	var inner := outer.grow(-7.0)
	draw_rect(outer, Color(0.018, 0.034, 0.056, 0.94), true)
	draw_rect(outer, Color(0.32, 0.68, 0.82, 0.45), false, 1.5)
	draw_rect(inner, Color(0.45, 0.85, 0.96, 0.55), false, 1.2)
	for corner in [outer.position, Vector2(outer.end.x, outer.position.y), outer.end, Vector2(outer.position.x, outer.end.y)]:
		_draw_diamond(corner, 5.0, 5.0, Color(0.58, 0.94, 1.0, 0.85))
	_rule(cx, outer.position.y + 20.0, 200.0)
	_rule(cx, outer.end.y - 20.0, 200.0)

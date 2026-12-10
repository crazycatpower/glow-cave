class_name HudFlourish
extends Control
## Procedural Hollow Knight / Ori style ornamental HUD chrome:
## - Translucent dark-slate crystal pill badge behind the top-right Orb Counter
## - Delicate tapered filigree lines + star-diamonds framing Region Titles & Relic Banners

var area_title: Control
var banner_label: Control
var orb_label: Control
var map_hint: Control
var hint_label: Control
var hide_hud := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw_diamond(c: Vector2, rx: float, ry: float, col: Color, filled := true) -> void:
	var pts := PackedVector2Array([
		c + Vector2(0, -ry), c + Vector2(rx, 0),
		c + Vector2(0, ry), c + Vector2(-rx, 0), c + Vector2(0, -ry),
	])
	if filled:
		draw_colored_polygon(pts.slice(0, 4), col)
	else:
		draw_polyline(pts, col, 1.4, true)


func _draw_title_rule(cx: float, y: float, half_w: float, alpha: float) -> void:
	if alpha <= 0.01:
		return
	var line_col := Color(0.58, 0.90, 1.0, 0.55 * alpha)
	var gem_col := Color(0.78, 0.96, 1.0, 0.88 * alpha)
	draw_line(Vector2(cx - half_w, y), Vector2(cx - 16.0, y), line_col, 1.5, true)
	draw_line(Vector2(cx + 16.0, y), Vector2(cx + half_w, y), line_col, 1.5, true)
	_draw_diamond(Vector2(cx, y), 6.5, 4.2, gem_col, false)
	_draw_diamond(Vector2(cx - 18.0, y), 2.4, 2.4, gem_col, true)
	_draw_diamond(Vector2(cx + 18.0, y), 2.4, 2.4, gem_col, true)


func _draw() -> void:
	var vp := get_viewport_rect().size
	var cx := vp.x * 0.5

	# 1. Sleek dark-glass crystal HUD pill in the top-right corner (hidden while map/pause open).
	if not hide_hud and orb_label and orb_label.visible:
		var box := Rect2(vp.x - 196.0, 18.0, 174.0, 62.0)
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.015, 0.032, 0.055, 0.62)
		style.border_color = Color(0.38, 0.80, 0.92, 0.42)
		style.set_border_width_all(1)
		style.set_corner_radius_all(10)
		draw_style_box(style, box)
		draw_line(Vector2(box.position.x + 14.0, box.position.y + 39.0),
			Vector2(box.end.x - 14.0, box.position.y + 39.0),
			Color(0.38, 0.78, 0.90, 0.22), 1.0)

	# 2. Ornamental upper & lower filigree framing the Region Title when fading in/out.
	if not hide_hud and area_title and area_title.modulate.a > 0.01:
		var a := area_title.modulate.a
		_draw_title_rule(cx, area_title.position.y - 6.0, 165.0, a)
		_draw_title_rule(cx, area_title.position.y + area_title.size.y + 4.0, 130.0, a)

	# 4. Subtle dark-glass pill behind the bottom controls hint.
	if not hide_hud and hint_label and hint_label.modulate.a > 0.01:
		var ha := hint_label.modulate.a
		var hbox := Rect2(cx - 470.0, vp.y - 72.0, 940.0, 44.0)
		var hs := StyleBoxFlat.new()
		hs.bg_color = Color(0.015, 0.032, 0.055, 0.50 * ha)
		hs.border_color = Color(0.38, 0.80, 0.92, 0.30 * ha)
		hs.set_border_width_all(1)
		hs.set_corner_radius_all(18)
		draw_style_box(hs, hbox)

	# 3. Ornamental filigree above Relic / Sanctuary banners.
	if not hide_hud and banner_label and banner_label.modulate.a > 0.01:
		var ba := banner_label.modulate.a
		_draw_title_rule(cx, banner_label.position.y - 10.0, 185.0, ba)

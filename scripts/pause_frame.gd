extends Control
## The pause menu: the slime dozes, and in the dark under it stands a grid of keys, each
## with one word for what it does.

var title := ""
var items: Array = []   # [key token, word]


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


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	var vp := size
	var cx := vp.x * 0.5
	var cy := vp.y * 0.5
	var rows := ceili(items.size() / 3.0)
	var tall := 150.0 + rows * 50.0
	var outer := Rect2(cx - 330.0, cy - tall * 0.5, 660.0, tall)
	PageBack.ink(self, Vector2(cx, cy), Vector2(590.0, tall * 0.92), 0.92)
	var t := Time.get_ticks_msec() * 0.001
	PageBack.slime(self, Vector2(cx, outer.position.y - 14.0 + 1.5 * sin(t * 1.6)), 25.0, 0.0, 0.2)
	_rule(cx, outer.position.y + 86.0, 170.0)
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(outer.position.x, outer.position.y + 62.0), title, HORIZONTAL_ALIGNMENT_CENTER, outer.size.x, 29, Color("ffdb91"))
	for i in items.size():
		var p := Vector2(outer.position.x + 46.0 + (i % 3) * 200.0, outer.position.y + 128.0 + floori(i / 3.0) * 50.0)
		var tokens: Array = items[i][0]
		var w := KeyPrompts.row_width(tokens)
		KeyPrompts.draw_keys(self, p + Vector2(w * 0.5, 0.0), tokens, 1.0, 2.0)
		draw_string(font, p + Vector2(w + 12.0, 6.0), items[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(0.72, 0.87, 0.94))


## Puts the menu on a shell scene's PauseOverlay in place of its plain label.
static func install(overlay: Control, heading: String, keys: Array) -> void:
	overlay.get_node("PauseText").hide()
	var frame: Control = load("res://scripts/pause_frame.gd").new()
	frame.name = "PauseFrame"
	frame.title = heading
	frame.items = keys
	overlay.add_child(frame)

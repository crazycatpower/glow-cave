class_name BossPips
extends Control
## The boss's life: a row of violet crystals at the bottom of the screen, one shattering
## with every blow.

const INK := Color("d9a6ff")

var _hp := 0
var _max := 0
var _fade := 0.0
var _shown := false
var _crack := 0.0
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func show_life(hp: int, max_hp: int) -> void:
	if _shown and hp < _hp:
		_crack = 1.0
	_hp = hp
	_max = max_hp
	_shown = true


func put_away() -> void:
	_shown = false


func _process(delta: float) -> void:
	_t += delta
	_crack = maxf(_crack - delta * 1.1, 0.0)
	_fade = move_toward(_fade, 1.0 if _shown and (_hp > 0 or _crack > 0.0) else 0.0, delta * 2.0)
	queue_redraw()


func _draw() -> void:
	if _fade <= 0.0:
		return
	var y := size.y - 52.0
	for side: float in [-1.0, 1.0]:
		var from := size.x * 0.5 + side * (_max * 24.0 + 6.0)
		draw_line(Vector2(from, y), Vector2(from + side * 130.0, y), Color(INK, 0.35 * _fade), 1.4, true)
	for i in _max:
		var at := Vector2(size.x * 0.5 + (i - (_max - 1) * 0.5) * 48.0, y)
		if i < _hp:
			var throb := 1.0 + 0.05 * sin(_t * 3.0 + i)
			for ring in 3:
				draw_circle(at, (16.0 + ring * 5.0) * throb, Color(INK, 0.06 * _fade))
			_gem(at, 14.0 * throb, Color(INK, _fade), true)
		else:
			_gem(at, 14.0, Color(INK, 0.3 * _fade), false)
			if i == _hp and _crack > 0.0:  # shards fly out of the one just broken
				for k in 7:
					var a := TAU * k / 7.0 + 0.4
					_gem(at + Vector2(cos(a), sin(a)) * (1.0 - _crack) * 46.0, 5.0 * _crack, Color(1, 0.95, 1, _crack), true)


func _gem(at: Vector2, r: float, col: Color, full: bool) -> void:
	var pts := PackedVector2Array([at + Vector2(0, -r), at + Vector2(r * 0.62, 0), at + Vector2(0, r), at + Vector2(-r * 0.62, 0)])
	if full and r > 0.5:
		draw_colored_polygon(pts, Color(col, col.a * 0.75))
		draw_line(at + Vector2(-r * 0.62, 0), at + Vector2(r * 0.62, 0), Color(1, 1, 1, col.a * 0.5), 1.0, true)
	pts.append(pts[0])
	draw_polyline(pts, col, 1.6, true)

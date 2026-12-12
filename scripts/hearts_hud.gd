class_name HeartsHud
extends Control
## The slime's hearts as glowing droplets, top-left under the form selector.
## A lost heart cracks and fades out; a mended one swells back in.

const FULL := Color(0.45, 1.25, 1.05)
const EMPTY := Color(0.16, 0.26, 0.32, 0.75)
const GAP := 30.0

var _hp := 4
var _max := 4
var _flash: Array[float] = []   # per heart: >0 just lost (shake + white), <0 just healed (swell)
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(GAP * 6.0, 34.0)


func set_hp(hp: int, max_hp: int) -> void:
	if _flash.size() != max_hp:
		_flash.resize(max_hp)
		_flash.fill(0.0)
	for i in max_hp:
		if i < _max and i >= hp and i < _hp:
			_flash[i] = 0.6      # lost
		elif i < hp and i >= _hp:
			_flash[i] = -0.5     # healed
	_hp = hp
	_max = max_hp
	queue_redraw()


func _process(delta: float) -> void:
	_t += delta
	var busy := false
	for i in _flash.size():
		if _flash[i] > 0.0:
			_flash[i] = maxf(_flash[i] - delta, 0.0)
			busy = true
		elif _flash[i] < 0.0:
			_flash[i] = minf(_flash[i] + delta, 0.0)
			busy = true
	if busy or _hp == 1:
		queue_redraw()


func _draw() -> void:
	for i in _max:
		var c := Vector2(14.0 + i * GAP, 17.0)
		var f := _flash[i] if i < _flash.size() else 0.0
		var full := i < _hp
		var s := 1.0
		if f < 0.0:
			s = 1.0 + sin((0.5 + f) / 0.5 * PI) * 0.35
		if f > 0.0:
			c.x += sin(f * 60.0) * 3.0 * f
		if full and _hp == 1:
			s *= 1.0 + 0.08 * sin(_t * 7.0)   # last heart throbs
		var col := FULL if full else EMPTY
		if f > 0.0:
			col = EMPTY.lerp(Color(1.4, 1.4, 1.4), f / 0.6)
		_drop(c, 10.0 * s, col, full)


## A slime droplet: round bottom, pointed top.
func _drop(c: Vector2, r: float, col: Color, full: bool) -> void:
	var pts := PackedVector2Array()
	for k in 25:
		var a := float(k) / 24.0 * TAU
		var p := Vector2(sin(a), -cos(a))
		var y := p.y
		var w := 1.0 if y > -0.1 else lerpf(1.0, 0.18, clampf((-y - 0.1) / 0.9, 0.0, 1.0))
		pts.append(c + Vector2(p.x * r * w, y * r * (1.25 if y < 0.0 else 0.95)))
	if full:
		draw_colored_polygon(pts, Color(col.r * 0.55, col.g * 0.55, col.b * 0.55, 0.95))
		draw_circle(c + Vector2(-r * 0.32, -r * 0.1), r * 0.26, Color(1.0, 1.0, 1.0, 0.55))
	pts.append(pts[0])
	draw_polyline(pts, col, 2.0, true)

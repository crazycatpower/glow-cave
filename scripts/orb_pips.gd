class_name OrbPips
extends Control
## Top-right HUD: one small lotus per echo of the stage. Closed and dim until its light,
## flying up from where the slime took it, arrives and opens it.

const FLIGHT := 0.95
const LIGHT := Color("9ff6ff")

var got := 0:
	set(v):
		if v > got:
			if _from.is_finite():
				_flights.append({"from": _from, "slot": v - 1, "t": 0.0})
			else:
				_bloom[v - 1] = 0.0
		_from = Vector2.INF
		got = v
		queue_redraw()
var total := 0:
	set(v):
		total = v
		queue_redraw()
var _from := Vector2.INF
var _flights: Array[Dictionary] = []
var _bloom := {}  # slot -> how long ago it opened


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)


## The next light to be counted sets out from here (screen position).
func launch(from: Vector2) -> void:
	_from = from


func _process(delta: float) -> void:
	for f in _flights.duplicate():
		f.t += delta / FLIGHT
		if f.t >= 1.0:
			_flights.erase(f)
			_bloom[f.slot] = 0.0
		queue_redraw()
	for slot in _bloom.keys():
		_bloom[slot] += delta
		if _bloom[slot] > 1.4:
			_bloom.erase(slot)
		queue_redraw()


func _slot(i: int) -> Vector2:
	return Vector2(size.x - 36.0 - (total - 1 - i) * 27.0, 42.0)


## Where a light is on its way: up in a wide bow, slow at first.
func _path(f: Dictionary, t: float) -> Vector2:
	var k := clampf(t, 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	var a: Vector2 = f.from
	var b := _slot(f.slot)
	var bow := a.lerp(b, 0.35) + Vector2(-90.0, -150.0)
	return a.lerp(bow, k).lerp(bow.lerp(b, k), k)


func _draw() -> void:
	var coming := {}
	for f in _flights:
		coming[f.slot] = true
	for i in total:
		var p := _slot(i)
		if i < got and not coming.has(i):
			var k := 0.0
			if _bloom.has(i):
				k = exp(-_bloom[i] * 3.0)
			var wide := 1.0 + 0.35 * k * cos(k * 9.0)
			for ring in 4:
				draw_circle(p + Vector2(0, -2), (6.0 + ring * 3.5) * (1.0 + 1.4 * k), Color(LIGHT, 0.07 + 0.06 * k), true, -1.0, true)
			lotus(self, p, wide, 9.5 * (1.0 + 0.45 * k), Color(LIGHT, 0.95), true)
		else:
			lotus(self, p, 0.42, 8.0, Color(LIGHT, 0.40), false)
	for f in _flights:
		# A soft ribbon behind it, thin at the end.
		for n in 22:
			var fade := 1.0 - n / 22.0
			var q := _path(f, f.t - n * 0.012)
			var before := _path(f, f.t - (n + 1) * 0.012)
			draw_line(q, before, Color(LIGHT, 0.16 * fade), 11.0 * fade + 1.0, true)
			draw_line(q, before, Color(LIGHT, 0.75 * fade * fade), 3.6 * fade + 0.4, true)
		draw_circle(_path(f, f.t), 4.5, LIGHT, true, -1.0, true)
		draw_circle(_path(f, f.t), 11.0, Color(LIGHT, 0.16), true, -1.0, true)


## Five petals seen from the side, `wide` apart.
static func lotus(on: CanvasItem, p: Vector2, wide: float, r: float, col: Color, full: bool) -> void:
	var foot := p + Vector2(0.0, r * 0.55)
	for n: int in [0, 4, 1, 3, 2]:
		var a := (n - 2) * 0.52 * wide
		var fill := Color(col, col.a * (0.42 if n != 2 else 0.85)) if full else Color.TRANSPARENT
		var line := Color(col, col.a * (0.9 if full else 0.8)) if full or n in [1, 2, 3] else Color.TRANSPARENT
		petal(on, foot, Vector2(sin(a), -cos(a)), r * (1.45 - 0.12 * absf(n - 2)), r * 0.36, fill, line, 1.1 if r < 14.0 else 1.6)


static func petal(on: CanvasItem, foot: Vector2, dir: Vector2, long: float, half: float, fill: Color, line: Color, thick := 1.1) -> void:
	var side := dir.orthogonal()
	var pts := PackedVector2Array()
	for k in 11:
		var u := k / 10.0
		pts.append(foot + dir * long * u + side * half * sin(PI * pow(u, 0.8)))
	for k in range(9, 0, -1):
		var u := k / 10.0
		pts.append(foot + dir * long * u - side * half * sin(PI * pow(u, 0.8)))
	if fill.a > 0.0:
		on.draw_colored_polygon(pts, fill)
	if line.a > 0.0:
		pts.append(pts[0])
		on.draw_polyline(pts, line, thick, true)

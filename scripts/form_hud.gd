class_name FormHud
extends Control
## Top-left HUD: the slime's three forms (黏性 / 彈性 / 硬化) as small blobs with their keys.
## The active form swells and glows; elastic shows a lock until its relic is found.

const NAMES := ["黏性", "彈性", "硬化"]
const KEYS := ["1", "2", "3"]
const COLORS := [Color(0.35, 1.0, 0.55), Color(0.55, 1.15, 0.95), Color(0.6, 0.66, 0.66)]
const SPACING := 62.0

var _form := 0
var _hard_unlocked := true
var _elastic_unlocked := false
var _pop: Array[float] = [0.0, 0.0, 0.0]
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(SPACING * 3.0, 64.0)


func set_state(form_id: int, elastic_unlocked: bool, hard_unlocked := true) -> void:
	if form_id != _form:
		_pop[form_id] = 1.0
	_form = form_id
	_elastic_unlocked = elastic_unlocked
	_hard_unlocked = hard_unlocked
	queue_redraw()


func _process(delta: float) -> void:
	_t += delta
	for i in 3:
		_pop[i] = maxf(_pop[i] - delta * 3.0, 0.0)
	queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	for i in 3:
		var c := Vector2(24.0 + i * SPACING, 24.0)
		var active := i == _form
		var locked := (i == 1 and not _elastic_unlocked) or (i == 2 and not _hard_unlocked)
		var col: Color = COLORS[i]
		var a := 1.0 if active else (0.22 if locked else 0.45)
		var r := (15.0 if active else 11.0) * (1.0 + 0.25 * _pop[i])
		if active:
			draw_circle(c, r + 7.0, Color(col.r, col.g, col.b, 0.12 + 0.05 * sin(_t * 3.0)))
		_blob(i, c, r, Color(col.r, col.g, col.b, a))
		if locked:
			draw_rect(Rect2(c + Vector2(-4, -1), Vector2(8, 7)), Color(0.8, 0.85, 0.9, 0.5))
			draw_arc(c + Vector2(0, -2), 3.2, PI, TAU, 8, Color(0.8, 0.85, 0.9, 0.5), 1.5)
		var label := "%s %s" % [KEYS[i], NAMES[i]]
		var fs := 13
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, c + Vector2(-w * 0.5, 34.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
			Color(0.85, 0.95, 0.95, 0.95 if active else 0.45))


## Normal: soft droplet. Elastic: round ball with a shine ring. Hard: faceted stone.
func _blob(i: int, c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	var n := 6 if i == 2 else 24
	for k in n:
		var ang := TAU * k / n + (0.3 if i == 2 else 0.0)
		var rr := r
		if i == 0:
			rr *= 1.0 + 0.06 * sin(ang * 3.0 + _t * 2.0)
			if sin(ang) > 0.0:
				rr *= 1.0 - 0.18 * sin(ang)  # flatter, sagging bottom
		elif i == 1:
			rr *= 1.0 + 0.04 * sin(_t * 9.0) * (1.0 if _form == 1 else 0.0)
		pts.append(c + Vector2(cos(ang), sin(ang)) * rr)
	draw_colored_polygon(pts, col)
	if i == 1:
		draw_arc(c, r * 0.62, -2.4, -1.2, 10, Color(1, 1, 1, col.a * 0.7), 2.0)
	elif i == 2:
		draw_line(c + Vector2(-r * 0.4, -r * 0.2), c + Vector2(r * 0.1, r * 0.3), Color(0.4, 1.0, 0.6, col.a * 0.8), 1.4)
	else:
		draw_circle(c + Vector2(-r * 0.3, -r * 0.3), r * 0.18, Color(1, 1, 1, col.a * 0.7))

class_name FormHud
extends Control
## Top-left HUD: the slime's three forms (黏性 / 彈性 / 硬化) as small blobs with their keys.
## The active form swells and glows; elastic shows a lock until its relic is found.

const NAMES := ["黏性", "彈性", "硬化"]
const KEYS := ["1", "2", "3"]
const COLORS := [Color(0.35, 1.0, 0.55), Color(0.55, 1.15, 0.95), Color(0.6, 0.66, 0.66)]
const SPACING := 62.0

var show_names := true
var _form := 0
var _hard_unlocked := true
var _elastic_unlocked := false
var _pop: Array[float] = [0.0, 0.0, 0.0]
var _signs: Array[ColorRect] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(SPACING * 3.0, 64.0)
	for i in 3:
		var sign := ColorRect.new()
		sign.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/jelly_icon.gdshader")
		mat.set_shader_parameter("kind", i)
		mat.set_shader_parameter("tint", COLORS[i])
		sign.material = mat
		sign.show_behind_parent = true
		add_child(sign)
		_signs.append(sign)
	_place()


func set_state(form_id: int, elastic_unlocked: bool, hard_unlocked := true) -> void:
	if form_id != _form:
		_pop[form_id] = 1.0
	_form = form_id
	_elastic_unlocked = elastic_unlocked
	_hard_unlocked = hard_unlocked
	_place()
	queue_redraw()


func _process(delta: float) -> void:
	var moving := false
	for i in 3:
		moving = moving or _pop[i] > 0.0
		_pop[i] = maxf(_pop[i] - delta * 3.0, 0.0)
	if moving:
		_place()


func _locked(i: int) -> bool:
	return (i == 1 and not _elastic_unlocked) or (i == 2 and not _hard_unlocked)


func _place() -> void:
	for i in _signs.size():
		var on := i == _form
		var r := (15.0 if on else 11.0) * (1.0 + 0.25 * _pop[i]) * 1.9
		_signs[i].position = Vector2(24.0 + i * SPACING - r, 24.0 - r)
		_signs[i].size = Vector2.ONE * r * 2.0
		var mat := _signs[i].material as ShaderMaterial
		mat.set_shader_parameter("active", 1.0 if on else 0.0)
		mat.set_shader_parameter("strength", 1.0 if on else (0.22 if _locked(i) else 0.5))


func _draw() -> void:
	var font := get_theme_default_font()
	for i in 3:
		var c := Vector2(24.0 + i * SPACING, 24.0)
		var active := i == _form
		if _locked(i):
			draw_rect(Rect2(c + Vector2(-4, -1), Vector2(8, 7)), Color(0.8, 0.85, 0.9, 0.5))
			draw_arc(c + Vector2(0, -2), 3.2, PI, TAU, 8, Color(0.8, 0.85, 0.9, 0.5), 1.5)
		var label: String = "%s %s" % [KEYS[i], NAMES[i]] if show_names else KEYS[i]
		var fs := 13
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, c + Vector2(-w * 0.5, 34.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
			Color(0.85, 0.95, 0.95, 0.95 if active else 0.45))


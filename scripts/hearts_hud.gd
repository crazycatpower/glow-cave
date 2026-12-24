class_name HeartsHud
extends Control
## The slime's hearts as drops of its own light, top-left under the form selector.
## A lost heart flashes, shakes and runs empty; a mended one is poured full again.

const GAP := 30.0
const SHEET := Vector2(38.0, 44.0)

var _hp := -1
var _drops: Array[ColorRect] = []
var _busy: Array[Tween] = []
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(GAP * 6.0, 34.0)


func set_hp(hp: int, max_hp: int) -> void:
	while _drops.size() > max_hp:
		(_drops.pop_back() as ColorRect).queue_free()
		_busy.pop_back()
	while _drops.size() < max_hp:
		_add_drop(_drops.size() < hp)
	for i in max_hp:
		if _hp >= 0 and (i < hp) != (i < _hp):
			_change(i, i < hp)
	_hp = hp


func _add_drop(full: bool) -> void:
	var i := _drops.size()
	var drop := ColorRect.new()
	drop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drop.size = SHEET
	drop.position = _home(i)
	drop.pivot_offset = SHEET * 0.5
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/jelly_drop.gdshader")
	mat.set_shader_parameter("fill", 1.0 if full else 0.0)
	mat.set_shader_parameter("flash", 0.0)  # a tween can only move what has been set once
	mat.set_shader_parameter("phase", i * 1.9)
	drop.material = mat
	add_child(drop)
	_drops.append(drop)
	_busy.append(null)


func _home(i: int) -> Vector2:
	return Vector2(14.0 + i * GAP, 16.0) - SHEET * 0.5


func _change(i: int, full: bool) -> void:
	var drop := _drops[i]
	if _busy[i]:
		_busy[i].kill()
	var tw := create_tween()
	_busy[i] = tw
	if full:
		tw.tween_property(drop.material, "shader_parameter/fill", 1.0, 0.55).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tw.parallel().tween_property(drop, "scale", Vector2.ONE, 0.6).from(Vector2.ONE * 1.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_ELASTIC)
	else:
		tw.tween_property(drop.material, "shader_parameter/flash", 0.0, 0.45).from(1.0)
		tw.parallel().tween_property(drop.material, "shader_parameter/fill", 0.0, 0.7).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_QUAD)
		tw.parallel().tween_method(func(k: float) -> void:
			drop.position = _home(i) + Vector2(sin(k * 38.0) * 4.0 * (1.0 - k), 0.0), 0.0, 1.0, 0.5)


func _process(delta: float) -> void:
	if _hp != 1 or _drops.is_empty():
		if _t > 0.0 and not _drops.is_empty():
			_t = 0.0
			_drops[0].material.set_shader_parameter("beat", 0.0)
		return
	_t += delta
	_drops[0].material.set_shader_parameter("beat", pow(0.5 + 0.5 * sin(_t * 7.0), 2.0))

class_name Passage
extends Control
## The slime on its way from one place to the next, carried off by a whirl of glowing water.
## `mouth` is where on the screen the light comes from (0..1).

const SHADER := preload("res://shaders/passage.gdshader")

var _mat := ShaderMaterial.new()
var _slime: Control
var _t := 0.0
var _far := 0.0
var _from := Vector2(0.5, 0.5)


static func open(ui: Node, zone: String, mouth: Vector2, warm := Color(1, 1, 1, 0), with_slime := true) -> Passage:
	var way := Passage.new()
	way.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	way.mouse_filter = Control.MOUSE_FILTER_IGNORE
	way._mat.shader = SHADER
	way.aim(mouth)
	way._mat.set_shader_parameter("warm", warm)
	way._mat.set_shader_parameter("vistas", preload("res://materials/spring_vistas.png"))
	var view: Array = CaveBackdrop.vista_of(zone)
	way._mat.set_shader_parameter("biomes", view[0])
	way._mat.set_shader_parameter("moods", view[1])
	var water := ColorRect.new()
	water.material = way._mat
	water.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	water.mouse_filter = Control.MOUSE_FILTER_IGNORE
	way.add_child(water)
	if with_slime:
		way._slime = Control.new()
		way._slime.modulate.a = 0.0
		way._slime.draw.connect(func() -> void: PageBack.slime(way._slime, Vector2.ZERO, 52.0, 0.0 if way._far < 0.35 else 1.0, 0.9))
		way.add_child(way._slime)
	ui.add_child(way)
	return way


## Where on the screen the light comes from.
func aim(mouth: Vector2) -> void:
	_from = mouth
	_mat.set_shader_parameter("mouth", mouth)


## Puts the whole way on `tw`: the light comes over the picture, then the drift through it.
func ride(tw: Tween, coming: float, drifting: float, how_far := 1.0) -> void:
	tw.tween_method(func(k: float) -> void: _mat.set_shader_parameter("enter", k), 0.0, 1.0, coming).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_method(func(k: float) -> void:
		_far = k
		_mat.set_shader_parameter("far", k)
		_mat.set_shader_parameter("mouth", _from.lerp(Vector2(0.5, 0.5), smoothstep(0.0, 0.75, k))), 0.0, how_far, drifting)


## The light of the way goes out and leaves the dark the next picture opens from.
func close(tw: Tween, seconds: float) -> void:
	tw.tween_method(func(k: float) -> void:
		_mat.set_shader_parameter("dusk", k)
		if _slime:
			_slime.modulate.a = 1.0 - k, 0.0, 1.0, seconds)


## The slime has no strength left: dim water closes in on it, and opens again where it rests.
static func carry_home(ui: Node, slime: Player, zone: String, home: Callable) -> void:
	var way := open(ui, zone, Vector2(0.5, 0.5), Color(1, 1, 1, 0), false)
	way._mat.set_shader_parameter("dusk", 0.45)
	var at_slime := func() -> void:
		way.aim(slime.camera.unproject_position(slime.global_position + Vector3(0.0, 0.56, 0.0)) / way.get_viewport_rect().size)
	var cover := func(k: float) -> void: way._mat.set_shader_parameter("enter", k)
	var tw := way.create_tween()
	tw.tween_interval(0.78)
	tw.tween_callback(at_slime)
	tw.tween_method(cover, 0.0, 1.0, 0.36).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_callback(home)
	tw.tween_interval(0.12)
	tw.tween_callback(at_slime)
	tw.tween_method(cover, 1.0, 0.0, 0.50).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(way.queue_free)


func _process(delta: float) -> void:
	_t += delta
	_mat.set_shader_parameter("now", _t)
	_mat.set_shader_parameter("aspect", size.x / maxf(size.y, 1.0))
	if _slime == null or _far <= 0.0:
		return
	# Curled up and turning at first; then it steadies and looks where it is going.
	var mouth: Vector2 = _mat.get_shader_parameter("mouth")
	var sway := Vector2(sin(_t * 1.9), cos(_t * 1.4)) * 40.0 * (1.0 - _far * 0.7)
	# It comes to rest just where the next page has it, on the water.
	var down := smoothstep(0.55, 1.0, _far)
	_slime.position = (mouth * size + sway * (1.0 - down)).lerp(Vector2(size.x * 0.5, size.y * StageResult.POOL - 26.0), down)
	_slime.rotation = sin(_t * 1.3) * 0.5 * (1.0 - down) + (1.0 - smoothstep(0.0, 0.6, _far)) * -3.4
	_slime.scale = Vector2.ONE * lerpf(lerpf(1.5, 0.50, smoothstep(0.0, 0.7, _far)), 34.0 / 52.0, down)
	if float(_mat.get_shader_parameter("dusk") if _mat.get_shader_parameter("dusk") != null else 0.0) <= 0.0:
		_slime.modulate.a = smoothstep(0.0, 0.14, _far)
	_slime.queue_redraw()

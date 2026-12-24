class_name StageDirector
extends Node
## Runs the stage's short scenes: takes the camera from the player, slides in the
## letterbox, moves between shots and hands everything back. A scene is one Tween, so
## Enter or Esc can skip it: the rest of the tween runs through at once.

const BAR := 74.0

var player: Player
## The scene jumped to another place while the screen was dark.
signal cut_made

var active := false
## Controls that make way for the picture during a scene.
var hud: Array[CanvasItem] = []
var dip: ColorRect

var cam_pos := Vector3.ZERO
var cam_look := Vector3.ZERO
var cam_fov := 42.0
var _bars: Array[ColorRect] = []
var _tween: Tween
var _frame: Tween  # letterbox and HUD
var _attributes: CameraAttributesPractical
var _t := 0.0
var _skip_hint: Control
var _skip_fade := 0.0


func setup(slime: Player, ui: CanvasLayer, attributes: CameraAttributesPractical) -> void:
	player = slime
	_attributes = attributes
	dip = ColorRect.new()
	dip.color = Color("030a12")
	dip.modulate.a = 0.0
	_fill(dip)
	ui.add_child(dip)
	for i in 2:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.anchor_right = 1.0
		bar.anchor_top = float(i)
		bar.anchor_bottom = float(i)
		ui.add_child(bar)
		_bars.append(bar)
	_skip_hint = Control.new()
	_fill(_skip_hint)
	_skip_hint.draw.connect(func() -> void:
		if _skip_fade > 0.0:
			KeyPrompts.draw_keys(_skip_hint, _skip_hint.size - Vector2(64.0, BAR * 0.5 + 2.0), ["Enter"], minf(_skip_fade, 1.0) * 0.8, 2.0))
	ui.add_child(_skip_hint)


static func _fill(c: Control) -> void:
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE


## Takes over from the player. Add the scene's steps to the returned tween, and end it
## with finish().
func start() -> Tween:
	active = true
	player.velocity = Vector3.ZERO
	player.set_physics_process(false)
	player._release_tentacle(false)
	player._cancel_sling()
	player.visual.visible = true
	player._invuln = 99.0
	cam_pos = player.camera.global_position
	cam_look = cam_pos - player.camera.global_basis.z * cam_pos.z
	cam_fov = player.camera.fov
	_attributes.dof_blur_near_enabled = false
	if _tween:
		_tween.kill()
	_tween = create_tween()
	if _frame:
		_frame.kill()  # a scene skipped at once must not leave its bars behind
	_frame = create_tween().set_parallel()
	_frame.tween_method(_letterbox, _bars[0].offset_bottom, BAR, 0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for item in hud:
		_frame.tween_property(item, "modulate:a", 0.0, 0.3)
	return _tween


func _letterbox(h: float) -> void:
	_bars[0].offset_bottom = h
	_bars[1].offset_top = -h


## A camera move to look at `at` from `back` metres away (12.5 or more: the rock shader
## changes its outline when the camera is nearer).
func shot(at: Vector3, fov: float, duration: float, back := 17.0, lift := 0.9) -> void:
	var from := at + Vector3(0.0, lift, back)
	if duration <= 0.0:
		_tween.tween_callback(func() -> void:
			cam_pos = from
			cam_look = at
			cam_fov = fov)
		return
	_tween.tween_property(self, "cam_pos", from, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.parallel().tween_property(self, "cam_look", at, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.parallel().tween_property(self, "cam_fov", fov, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Cut through black to another place.
func cut(at: Vector3, fov: float, back := 17.0, lift := 0.9) -> void:
	_tween.tween_property(dip, "modulate:a", 1.0, 0.3)
	shot(at, fov, 0.0, back, lift)
	_tween.tween_callback(cut_made.emit)
	_tween.tween_property(dip, "modulate:a", 0.0, 0.4)


func wait(seconds: float) -> void:
	_tween.tween_interval(seconds)


func then(what: Callable) -> void:
	_tween.tween_callback(what)


## Gives the camera and the slime back.
func finish() -> void:
	_tween.tween_callback(_release)


func _release() -> void:
	if not active:
		return
	active = false
	dip.modulate.a = 0.0
	_attributes.dof_blur_near_enabled = true
	player._cam_world = cam_pos
	player._invuln = 0.0
	player.set_physics_process(true)
	if _frame:
		_frame.kill()  # a scene skipped at once must not leave its bars behind
	_frame = create_tween().set_parallel()
	_frame.tween_method(_letterbox, _bars[0].offset_bottom, 0.0, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	for item in hud:
		_frame.tween_property(item, "modulate:a", 1.0, 0.5)


func skip() -> void:
	if active and _tween and _tween.is_running():
		_tween.custom_step(60.0)


## Some other key was pressed: show for a moment which one skips.
func hint_skip() -> void:
	_skip_fade = 2.5


func _process(delta: float) -> void:
	if _skip_fade > 0.0:
		_skip_fade = maxf(0.0, _skip_fade - delta * (1.0 if active else 5.0))
		_skip_hint.queue_redraw()
	if not active:
		return
	_t += delta
	# A breath of hand-held drift keeps still shots alive.
	var drift := Vector3(sin(_t * 0.6) * 0.14, cos(_t * 0.47) * 0.09, 0.0)
	var cam := player.camera
	cam.global_position = cam_pos + drift
	cam.look_at(cam_look + drift * 0.4, Vector3.UP)
	cam.fov = cam_fov

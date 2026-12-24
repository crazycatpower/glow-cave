class_name KeySign
extends Node3D
## A row of KeyPrompts tokens that hangs above a thing in the world (a spring, a stone
## tablet) and fades in while its owner sets `shown`. Hides by itself in scenes, on the
## map and while paused.

var tokens: Array = []
var shown := false
var zoom := 1.0
## Uncover the tokens one after another each time the sign comes up.
var one_by_one := false
var _face: Control
var _fade := 0.0
var _since := 0.0
var _t := 0.0


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	var layer := CanvasLayer.new()
	layer.layer = 8
	add_child(layer)
	_face = Control.new()
	_face.set_anchors_preset(Control.PRESET_FULL_RECT)
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.draw.connect(_paint)
	layer.add_child(_face)


func _process(delta: float) -> void:
	_t += delta
	var player := get_tree().get_first_node_in_group("player")
	var up := shown and not get_tree().paused and player != null and player.is_physics_processing()
	_fade = move_toward(_fade, 1.0 if up else 0.0, delta * (3.2 if up else 5.0))
	_since = _since + delta if _fade > 0.0 else 0.0
	_face.visible = _fade > 0.0
	if _face.visible:
		_face.queue_redraw()


func _paint() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.is_position_behind(global_position):
		return
	var p := cam.unproject_position(global_position) + Vector2(0.0, sin(_t * 1.7) * 3.0 + (1.0 - _fade) * 10.0)
	_face.draw_set_transform(p, 0.0, Vector2.ONE * zoom)
	KeyPrompts.draw_keys(_face, Vector2.ZERO, tokens, smoothstep(0.0, 1.0, _fade), _t, _since / 0.32 if one_by_one else 99.0)

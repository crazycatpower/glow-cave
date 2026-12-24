class_name GuideStream
extends MultiMeshInstance3D
## A shoal of small lights drifting ahead of the slime along the way to its goal. It stays
## faint while the slime is on the move and brightens when it stops to look around.

const COUNT := 64
const SPACING := 0.27
const REACH := 16.0
const SPEED := 1.5

var _way: Array[Vector2] = []
var _length := 0.0
var _color := Color.WHITE
var _calm := 0.0
var _show := 0.0
var _t := 0.0


func _ready() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.62
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = quad
	multimesh.instance_count = COUNT
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/soft_mote.gdshader")
	material_override = mat
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 400.0


## Call every frame. `way` runs from the slime to the goal.
func follow(way: Array, color: Color, still: bool, delta: float) -> void:
	_t += delta
	# At the goal the last thread fades out where it was.
	if way.size() > 2 and (way.size() != _way.size() or way[0] != _way[0] or way[-1] != _way[-1]):
		_way.assign(way)
		_length = 0.0
		for i in way.size() - 1:
			_length += _way[i].distance_to(_way[i + 1])
	_color = _color.lerp(color, 1.0 - exp(-4.0 * delta))
	_calm = minf(_calm + delta, 3.0) if still else maxf(_calm - delta * 2.0, 0.0)
	var want := 0.0 if way.size() < 3 else lerpf(0.26, 0.95, smoothstep(0.7, 1.8, _calm))
	_show = lerpf(_show, want, 1.0 - exp(-3.0 * delta))
	visible = _show > 0.02
	if not visible:
		return
	# Spaced from the goal end, so the lights hold their place as the slime walks. Each one
	# keeps its own size and its own way of straying: now and then a few swim close together.
	var first := fposmod(_length + _t * SPEED, SPACING)
	for i in COUNT:
		var d := first + i * SPACING
		var a := smoothstep(1.4, 3.4, d) * (1.0 - smoothstep(REACH * 0.6, REACH, d))
		var n := roundi((_length - d + _t * SPEED) / SPACING)
		var own := fposmod(n * 0.61803399, 1.0)
		var other := fposmod(n * 0.75487767, 1.0)
		var big := n % 11 == 0
		d += (other - 0.5) * 0.9
		if d > _length or d < 0.0:
			a = 0.0
		var p := (_at(d - 0.9) + _at(d) + _at(d + 0.9)) / 3.0
		var ahead := _at(d + 0.9) - _at(d - 0.9)
		var across := Vector2(-ahead.y, ahead.x).normalized() if ahead.length_squared() > 0.0001 else Vector2.UP
		var swim := 0.34 * sin(d * 0.75 + _t * 0.5) + (0.08 if big else 0.55 * own * other) * sin(_t * (0.8 + own) + n * 2.4)
		p += across * swim
		var k := 0.95 if big else 0.16 + 0.30 * other * other
		var pulse := 0.45 + 0.55 * pow(0.5 + 0.5 * sin(d * 0.95 - _t * 2.2), 2.0)  # light runs on ahead through them
		multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * k), Vector3(p.x, p.y, 0.4 - 0.5 * own)))
		multimesh.set_instance_color(i, Color(_color, a * _show * (1.0 if big else pulse)))


func _at(d: float) -> Vector2:
	d = clampf(d, 0.0, _length)
	for i in _way.size() - 1:
		var step := _way[i].distance_to(_way[i + 1])
		if d <= step:
			return _way[i].lerp(_way[i + 1], d / maxf(step, 0.001))
		d -= step
	return _way[-1]

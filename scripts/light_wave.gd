class_name LightWave
extends Node
## The cave answers the slime: a ring of light runs out over the plants and the cracks in
## the rock, which light up one after another and slowly go dark again behind it. Orbs,
## buds, springs, the bell, gates and fallen bosses all speak through this one thing.
##
##   LightWave.send(self, global_position, 0.8, 9.0, 1.1)
##
## The shaders read up to three waves at once (see cave_light() in air.gdshaderinc).

const SLOTS: Array[StringName] = [&"wave_a", &"wave_b", &"wave_c"]
static var _live: Array[LightWave] = [null, null, null]

var _slot := 0
var _at := Vector2.ZERO
var _power := 1.0
var _reach := 10.0
var _time := 1.0
var _t := 0.0
var _air: ShaderMaterial


## `reach` in metres, `time` in seconds until it has faded away.
static func send(from: Node, at: Vector3, power := 1.0, reach := 12.0, time := 1.4) -> void:
	if Engine.is_editor_hint() or from == null or not from.is_inside_tree():
		return
	var slot := -1
	for i in _live.size():
		if not is_instance_valid(_live[i]):
			slot = i
			break
	if slot < 0:  # all busy: the faintest one gives way, if this one is stronger
		for i in _live.size():
			if slot < 0 or _live[i]._now() < _live[slot]._now():
				slot = i
		if _live[slot]._now() > power:
			return
		_live[slot]._give_way()
	_open(from, slot, at, power, reach, time)


static func _open(from: Node, slot: int, at: Vector3, power: float, reach: float, time: float) -> void:
	var wave := LightWave.new()
	wave._slot = slot
	wave._at = Vector2(at.x, at.y)
	wave._power = power
	wave._reach = reach
	wave._time = time
	_live[slot] = wave
	var tree := from.get_tree()
	var ring := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * (reach + 3.0) * 2.0
	ring.mesh = quad
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wave._air = ShaderMaterial.new()
	wave._air.shader = preload("res://shaders/wave_glow.gdshader")
	ring.material_override = wave._air
	ring.position = Vector3(at.x, at.y, -2.6)
	wave.add_child(ring)
	(tree.current_scene if tree.current_scene else tree.root).add_child.call_deferred(wave)


## The slime's own small touches (a landing, a leap, the arm taking hold): a faint short
## ring. It only ever uses the last slot and never pushes a real wave out of it.
static func touch(from: Node, at: Vector3, k: float) -> void:
	if Engine.is_editor_hint() or from == null or not from.is_inside_tree():
		return
	var last := _live[2]
	if is_instance_valid(last):
		if last._reach > 9.0 or last._now() > 0.5 * k:
			return
		last._give_way()
	_open(from, 2, at, 0.22 + 0.38 * k, 3.0 + 4.0 * k, 0.75 + 0.35 * k)


## Another wave takes over the slot. A wave sent in this very frame is still on its way into
## the scene: freeing it now would leave the engine adding a dead node (a crash), so that one
## only leaves once it has arrived.
func _give_way() -> void:
	_slot = -1
	if is_inside_tree():
		queue_free()


func _ready() -> void:
	if _slot < 0:
		queue_free()


func _now() -> float:
	return _power * (1.0 - smoothstep(0.25, 1.0, _t / _time))


func _process(delta: float) -> void:
	_t += delta
	if _slot < 0:
		return
	if _t >= _time:
		queue_free()
		return
	var k := _t / _time
	var now := Vector4(_at.x, _at.y, _reach * (1.0 - pow(1.0 - k, 1.6)), _now())
	RenderingServer.global_shader_parameter_set(SLOTS[_slot], now)
	_air.set_shader_parameter("wave", now)


func _exit_tree() -> void:
	if _slot >= 0:
		RenderingServer.global_shader_parameter_set(SLOTS[_slot], Vector4.ZERO)
		_live[_slot] = null

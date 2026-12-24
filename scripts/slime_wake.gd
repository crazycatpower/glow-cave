class_name SlimeWake
extends MeshInstance3D
## A ribbon of light behind the slime while it flies fast. Follows the path of the body
## it is a child of; still or crawling, there is nothing to see.

const POINTS := 22
const LIFE := 0.42

const TINTS: Array[Color] = [Color(0.35, 1.0, 0.68), Color(0.42, 1.0, 0.94), Color(0.30, 0.66, 0.46)]

var body: Player
var _path: Array[Vector3] = []
var _age: Array[float] = []
var _force: Array[float] = []
var _mesh := ImmediateMesh.new()
var _mat := ShaderMaterial.new()


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	mesh = _mesh
	_mat.shader = preload("res://shaders/wake.gdshader")
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-2000, -2000, -5), Vector3(4000, 4000, 10))


func _process(delta: float) -> void:
	var flying := body.is_physics_processing() and not body._stuck
	follow(body._center(), body.velocity.length() if flying else 0.0, TINTS[body.form], delta)


## `at` the middle of the body, `speed` how fast it flies (0 when it holds on to something).
func follow(at: Vector3, speed: float, tint: Color, delta: float) -> void:
	for i in _age.size():
		_age[i] += delta
	while not _age.is_empty() and (_age[-1] > LIFE or _path.size() > POINTS):
		_path.pop_back()
		_age.pop_back()
		_force.pop_back()
	if not _path.is_empty() and _path[0].distance_to(at) > 3.0:  # it was put somewhere else
		_path.clear()
		_age.clear()
		_force.clear()
	var force := smoothstep(7.0, 15.0, speed)
	if force > 0.0 or not _path.is_empty():
		_path.push_front(at)
		_age.push_front(0.0)
		_force.push_front(force)
	_mesh.clear_surfaces()
	if _path.size() < 3 or _force.max() <= 0.0:
		visible = false
		return
	visible = true
	_mat.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var side := Vector3.UP
	for i in _path.size():
		var dir := _path[maxi(i - 1, 0)] - _path[mini(i + 1, _path.size() - 1)]
		dir.z = 0.0
		if dir.length_squared() > 0.0004:
			side = Vector3(-dir.y, dir.x, 0.0).normalized()
		var u := clampf(_age[i] / LIFE, 0.0, 1.0)
		var wide := lerpf(0.50, 0.16, u)
		for s: float in [1.0, -1.0]:
			_mesh.surface_set_color(Color(1, 1, 1, _force[i]))
			_mesh.surface_set_uv(Vector2(u, 0.5 + 0.5 * s))
			_mesh.surface_add_vertex(Vector3(_path[i].x, _path[i].y, -0.12) + side * wide * s)
	_mesh.surface_end()

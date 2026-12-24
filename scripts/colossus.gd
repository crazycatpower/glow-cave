class_name Colossus
extends Node3D
## Once in every stage, where the cave first opens wide, the giant passes behind it all.
## It is so far away that it hardly moves against the camera, and longer than the picture.
## More of its lamps burn with every stage: it is the same one, waking with the cave.

const DEPTH := -22.6  # where it seems to be
const PLANE := -5.0   # where it is drawn: in front of the far pillars, which would cut it up
const LENGTH := 60.0
const SECONDS := 27.0

signal eye_passed

var lit := 1.0
var heading := 1.0
var asleep := false

var _mat: ShaderMaterial
var _t := 0.0
var _home := Vector2.ZERO
var _met := false


static func pass_by(parent: Node, toward: float, lamps: float) -> Colossus:
	var c := Colossus.new()
	c.heading = 1.0 if toward >= 0.0 else -1.0
	c.lit = lamps
	parent.add_child(c)
	parent.get_tree().call_group("cave_backdrop", "part_mist", 0.72, 3.0)
	return c


## Is there enough open cave around `p` to see it by? Up to 26 of the 119 cells may be rock.
static func room_at(cave: CaveLevel, p: Vector3) -> bool:
	var at := Vector2i(floori((p.x - CaveLevel.X0) / CaveLevel.CELL), floori((CaveLevel.Y_TOP - p.y) / CaveLevel.CELL))
	var stone := 0
	for c in range(at.x - 8, at.x + 9):
		for r in range(at.y - 6, at.y + 1):
			stone += int(cave.solid(c, r))
	return stone <= 26


## The very first time: it lies in the dark behind `parent`'s scene with every lamp out,
## and the bell opens its eye.
static func wake_up(parent: Node, toward: float) -> Colossus:
	var c := pass_by(parent, toward, -1.0)
	c.asleep = true
	parent.get_tree().call_group("cave_backdrop", "part_mist", 0.10, 1.6)
	return c


func _ready() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/colossus.gdshader")
	_mat.render_priority = -10  # motes and the small swimmers show in front of it
	_mat.set_shader_parameter("lit", lit)
	_mat.set_shader_parameter("show", 0.0)
	_mat.set_shader_parameter("lid", 0.0)
	var quad := QuadMesh.new()
	quad.size = Vector2(92.0, 44.0)
	var body := MeshInstance3D.new()
	body.mesh = quad
	body.material_override = _mat
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Mirrored here and only once: a mirrored node that is moved every frame comes back turned over.
	body.scale.x = heading
	add_child(body)
	var cam := get_viewport().get_camera_3d()
	_home = Vector2(cam.global_position.x, cam.global_position.y) if cam else Vector2.ZERO
	_place(cam)


func _process(delta: float) -> void:
	_t += delta
	if asleep:
		_place(get_viewport().get_camera_3d())
		_mat.set_shader_parameter("show", smoothstep(0.0, 1.8, _t))
		_mat.set_shader_parameter("lid", 1.0 - smoothstep(1.7, 3.0, _t) * (1.0 - 0.9 * exp(-pow((_t - 3.7) * 5.0, 2.0))))
		return
	if _t >= SECONDS:
		get_tree().call_group("cave_backdrop", "part_mist", 1.0, 4.0)
		queue_free()
		return
	_place(get_viewport().get_camera_3d())
	# The head comes by first: it looks over, and slowly closes and opens its eye.
	if not _met and _t > SECONDS * 0.32:
		_met = true
		eye_passed.emit()
	var wink := _t - SECONDS * 0.34
	# It opens its eye only once the rest of it has come out of the mist.
	_mat.set_shader_parameter("lid", maxf(1.0 - smoothstep(2.6, 4.2, _t), smoothstep(0.0, 0.5, wink) * (1.0 - smoothstep(0.75, 1.4, wink))))
	_mat.set_shader_parameter("show", smoothstep(0.0, 3.0, _t) * (1.0 - smoothstep(SECONDS - 3.0, SECONDS, _t)))


## Nose at the picture's edge at first, tail at the other edge at last.
func _place(cam: Camera3D) -> void:
	if cam == null:
		return
	var eye := cam.global_position
	var half := (eye.z - DEPTH) * tan(deg_to_rad(42.0) * 0.5)
	var wide := half * get_viewport().get_visible_rect().size.aspect()
	var k := 0.362 + 0.0011 * _t * _t if asleep else _t / SECONDS
	var x := lerpf(-(wide + LENGTH * 0.42), wide + LENGTH * 0.42, k) * heading
	var follow := Vector2(eye.x, eye.y).lerp(_home, 0.22)
	# Same place in the picture, drawn on a nearer plane.
	var seen := Vector3(follow.x + x, follow.y + 4.5 + 1.6 * sin(k * PI), DEPTH)
	var near := (eye.z - PLANE) / (eye.z - DEPTH)
	global_position = eye.lerp(seen, near)
	scale = Vector3.ONE * near

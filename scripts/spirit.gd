class_name Spirit
extends Node3D
## One of the cave's old swimmers, whose bones lie in the rock, back as light for a while.
## When the stage's light is awake it glides by behind the play line toward the way out,
## and the cave answers as it passes. Nothing touches it and it touches nothing.

const SPEED := 2.7

var kind := 0
var heading := 1.0

var _mat: ShaderMaterial
var _from := Vector3.ZERO
var _t := 0.0
var _life := 14.0
var _seed := 0.0


## Lets one swim from `from` along the x axis for `seconds`.
static func pass_by(parent: Node, from: Vector3, toward: float, which: int, seconds := 14.0, size := 1.0) -> Spirit:
	var s := Spirit.new()
	s.kind = which
	s.heading = signf(toward) if toward != 0.0 else 1.0
	s._life = seconds
	s._from = from
	s.scale = Vector3.ONE * size
	parent.add_child(s)
	s.global_position = from
	return s


func _ready() -> void:
	add_to_group("spirit")
	_seed = _from.x * 0.7
	var quad := QuadMesh.new()
	quad.size = Vector2(20.0, 10.0)
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/spirit.gdshader")
	_mat.set_shader_parameter("kind", kind)
	_mat.set_shader_parameter("show", 0.0)
	var body := MeshInstance3D.new()
	body.mesh = quad
	body.material_override = _mat
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.scale.x = heading  # not on the node itself: that one is moved every frame, and would turn over
	add_child(body)

	var player := get_tree().get_first_node_in_group("player")
	if player and "visual" in player:
		player.visual.wonder = self

	# Sparks it leaves behind.
	var trail := CPUParticles3D.new()
	trail.amount = 26
	trail.lifetime = 3.2
	trail.local_coords = false
	trail.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	trail.emission_box_extents = Vector3(4.0, 0.7, 0.2)
	trail.direction = Vector3.UP
	trail.spread = 180.0
	trail.gravity = Vector3(0.0, 0.10, 0.0)
	trail.initial_velocity_min = 0.05
	trail.initial_velocity_max = 0.35
	trail.scale_amount_min = 0.10
	trail.scale_amount_max = 0.26
	var fade := Curve.new()
	fade.add_point(Vector2(0.0, 0.0))
	fade.add_point(Vector2(0.2, 1.0))
	fade.add_point(Vector2(1.0, 0.0))
	trail.scale_amount_curve = fade
	var dot := QuadMesh.new()
	dot.size = Vector2.ONE
	var mote := ShaderMaterial.new()
	mote.shader = preload("res://shaders/soft_mote.gdshader")
	mote.set_shader_parameter("tint", Color(1.0, 0.86, 0.6, 0.7))
	dot.material = mote
	trail.mesh = dot
	add_child(trail)


func _process(delta: float) -> void:
	_t += delta
	if _t >= _life:
		queue_free()
		return
	var x := _t * SPEED
	var rise := 0.9 * sin(x * 0.16 + _seed) + 0.25 * sin(x * 0.43 + _seed)
	var slope := 0.9 * 0.16 * cos(x * 0.16 + _seed) + 0.25 * 0.43 * cos(x * 0.43 + _seed)
	global_position = _from + Vector3(x * heading, rise, 0.0)
	rotation.z = atan(slope) * heading * 0.8
	_mat.set_shader_parameter("show", smoothstep(0.0, 2.6, _t) * (1.0 - smoothstep(_life - 2.8, _life, _t)))

@tool
class_name LightShaft
extends Node3D
## Soft volumetric 3D god-ray beam falling from a fissure in the cave ceiling
## with animated caustic streaks and drifting soft-halo dust motes.
## Origin = top center of the beam; beam extends downward (-Y).

const SHAFT_SHADER := preload("res://shaders/light_shaft.gdshader")
const MOTE_SHADER := preload("res://shaders/soft_mote.gdshader")

@export var length := 22.0
@export var top_width := 2.4
@export var bottom_width := 7.6
@export var color := Color(0.52, 0.88, 1.0, 0.14)
@export var tilt := 0.18
@export var shimmer := 0.28
@export var motes := 14

var _beam_mat: ShaderMaterial
var _sig: Array = []


func _ready() -> void:
	_rebuild()


func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		var s := [length, top_width, bottom_width, color, tilt, shimmer]
		if s != _sig:
			_sig = s
			_rebuild()


func _rebuild() -> void:
	_sig = [length, top_width, bottom_width, color, tilt, shimmer]
	for c in get_children():
		c.queue_free()

	_beam_mat = ShaderMaterial.new()
	_beam_mat.shader = SHAFT_SHADER
	_beam_mat.set_shader_parameter("shaft_color", color)
	_beam_mat.set_shader_parameter("shimmer", shimmer)
	_beam_mat.set_shader_parameter("seed_offset", position.x * 0.37 + position.y * 0.19)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs_y := 8
	var segs_x := 6
	var off := length * tilt
	for iy in segs_y:
		var v0 := float(iy) / float(segs_y)
		var v1 := float(iy + 1) / float(segs_y)
		var hw0 := lerpf(top_width, bottom_width, v0) * 0.5
		var hw1 := lerpf(top_width, bottom_width, v1) * 0.5
		var c0 := Vector3(off * v0, -length * v0, 0.0)
		var c1 := Vector3(off * v1, -length * v1, 0.0)
		for ix in segs_x:
			var u0 := float(ix) / float(segs_x)
			var u1 := float(ix + 1) / float(segs_x)
			var p00 := c0 + Vector3(lerpf(-hw0, hw0, u0), 0.0, 0.0)
			var p10 := c0 + Vector3(lerpf(-hw0, hw0, u1), 0.0, 0.0)
			var p01 := c1 + Vector3(lerpf(-hw1, hw1, u0), 0.0, 0.0)
			var p11 := c1 + Vector3(lerpf(-hw1, hw1, u1), 0.0, 0.0)
			st.set_normal(Vector3.BACK)
			st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
			st.set_uv(Vector2(u1, v0)); st.add_vertex(p10)
			st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
			st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
			st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
			st.set_uv(Vector2(u0, v1)); st.add_vertex(p01)

	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _beam_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

	if not Engine.is_editor_hint() and motes > 0:
		_add_motes()


func _add_motes() -> void:
	var p := CPUParticles3D.new()
	p.amount = motes
	p.lifetime = 8.5
	p.preprocess = 8.5
	var quad := QuadMesh.new()
	quad.size = Vector2(0.18, 0.18)
	p.mesh = quad
	p.position = Vector3(length * tilt * 0.5, -length * 0.5, 0.2)
	p.rotation.z = atan(tilt)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(lerpf(top_width, bottom_width, 0.5) * 0.32, length * 0.38, 1.0)
	p.direction = Vector3(0.3, -0.35, 0.0)
	p.spread = 180.0
	p.gravity = Vector3(0.0, -0.06, 0.0)
	p.initial_velocity_min = 0.06
	p.initial_velocity_max = 0.25
	p.scale_amount_min = 0.45
	p.scale_amount_max = 1.15

	var mat := ShaderMaterial.new()
	mat.shader = MOTE_SHADER
	mat.set_shader_parameter("tint", Color(color.r * 1.6, color.g * 1.6, color.b * 1.6, 0.65))
	mat.set_shader_parameter("core_sharpness", 5.2)
	mat.set_shader_parameter("halo_strength", 0.7)
	p.material_override = mat

	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	p.color_ramp = ramp
	add_child(p)

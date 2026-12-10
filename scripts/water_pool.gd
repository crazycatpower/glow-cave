@tool
class_name WaterPool
extends Node3D
## Natural feathered 3D subterranean cave lake: Voronoi caustic surface waves,
## animated underwater sunbeam curtain, rising bioluminescent micro-bubbles, and 3D splashes.

const WATER_SHADER := preload("res://shaders/water_3d.gdshader")
const CURTAIN_SHADER := preload("res://shaders/underwater_curtain.gdshader")
const MOTE_SHADER := preload("res://shaders/soft_mote.gdshader")

@export var size := Vector3(18.5, 4.4, 4.6)

var _mat: ShaderMaterial
var _age := 100.0
var _sig: Array = []


func _ready() -> void:
	_rebuild()


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		if [size] != _sig:
			_rebuild()
		return
	_age += delta
	if _age < 10.0 and _mat:
		_mat.set_shader_parameter("ripple_age", _age)


func _rebuild() -> void:
	_sig = [size]
	for c in get_children():
		c.queue_free()

	_mat = ShaderMaterial.new()
	_mat.shader = WATER_SHADER

	# Extend slightly into surrounding rock banks on X (+0.35m) so no corner gap ever appears.
	var z_depth := minf(size.z, 4.6)
	var plane := PlaneMesh.new()
	plane.size = Vector2(size.x + 0.35, z_depth)
	plane.subdivide_width = clampi(int(size.x * 3.0), 32, 72)
	plane.subdivide_depth = 12

	var surface := MeshInstance3D.new()
	surface.mesh = plane
	surface.material_override = _mat
	surface.position = Vector3(0.0, size.y * 0.5, -0.15)
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(surface)

	# Animated underwater caustic sunbeam curtain (replaces flat static gradient).
	var curtain_quad := QuadMesh.new()
	curtain_quad.size = Vector2(size.x + 0.2, size.y)
	curtain_quad.subdivide_width = 24
	curtain_quad.subdivide_depth = 8
	var c_mat := ShaderMaterial.new()
	c_mat.shader = CURTAIN_SHADER
	var cm := MeshInstance3D.new()
	cm.mesh = curtain_quad
	cm.material_override = c_mat
	cm.position = Vector3(0.0, 0.0, 0.35)
	cm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cm)

	# Gentle rising underwater luminescence bubbles inside the lake.
	if not Engine.is_editor_hint():
		var bub := CPUParticles3D.new()
		var bquad := QuadMesh.new()
		bquad.size = Vector2(0.18, 0.18)
		bub.mesh = bquad
		var bmat := ShaderMaterial.new()
		bmat.shader = MOTE_SHADER
		bmat.set_shader_parameter("tint", Color(0.45, 1.25, 1.35, 0.72))
		bmat.set_shader_parameter("core_sharpness", 5.5)
		bmat.set_shader_parameter("halo_strength", 0.65)
		bub.material_override = bmat
		bub.amount = clampi(int(size.x * 1.4), 12, 36)
		bub.lifetime = 3.6
		bub.preprocess = 3.6
		bub.position = Vector3(0.0, -size.y * 0.25, 0.2)
		bub.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		bub.emission_box_extents = Vector3(size.x * 0.44, size.y * 0.22, 1.2)
		bub.direction = Vector3.UP
		bub.spread = 18.0
		bub.gravity = Vector3(0.0, 0.38, 0.0)
		bub.initial_velocity_min = 0.12
		bub.initial_velocity_max = 0.35
		bub.scale_amount_min = 0.4
		bub.scale_amount_max = 1.05
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.25, 0.85, 1.0])
		ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0)])
		bub.color_ramp = ramp
		add_child(bub)

	# Upward turquoise glow light from the bioluminescent lake onto surrounding rock banks.
	var pool_light := OmniLight3D.new()
	pool_light.light_color = Color(0.25, 0.92, 0.95)
	pool_light.light_energy = 3.2
	pool_light.omni_range = 15.0
	pool_light.omni_attenuation = 1.25
	pool_light.position = Vector3(0.0, size.y * 0.5 + 1.2, 1.0)
	add_child(pool_light)


func contains_x(global_x: float) -> bool:
	return absf(global_x - global_position.x) <= size.x * 0.5


func ripple(global_x: float) -> void:
	if _mat:
		_mat.set_shader_parameter("ripple_x", global_x)
		_age = 0.0
		_mat.set_shader_parameter("ripple_age", _age)


func splash(global_x: float, strength := 1.0) -> void:
	if has_node("/root/SFX"):
		get_node("/root/SFX").play("splash", -1.5, randf_range(0.92, 1.08))
	if _mat:
		_mat.set_shader_parameter("ripple_x", global_x)
		_age = 0.0
		_mat.set_shader_parameter("ripple_age", _age)
	var surface_pos := Vector3(global_x, global_position.y + size.y * 0.5, 0.0)
	FX.burst_3d(get_parent(), surface_pos, Color(0.5, 1.3, 1.4, 0.9), int(26 * strength),
		Vector2(4.2, 12.5) * strength, Vector3.UP, 32.0, -28.0, Vector2(0.55, 1.25), 0.9, true)
	FX.burst_3d(get_parent(), surface_pos, Color(0.4, 1.0, 1.1, 0.65), int(12 * strength),
		Vector2(2.0, 5.2), Vector3.UP, 75.0, -18.0, Vector2(0.35, 0.75), 0.6, true)

@tool
class_name MovingPlatform
extends AnimatableBody3D
## Smooth floating ancient rune-stone & levitation-crystal platform.

const ROCK_MAT := preload("res://materials/rock_material.tres")
const MOTE_SHADER := preload("res://shaders/soft_mote.gdshader")

@export var size := Vector3(5.2, 1.1, 4.0)
@export var travel := Vector3(7.0, 0.0, 0.0)
@export var speed := 0.9
@export var phase_offset := 0.0

var _origin := Vector3.ZERO
var _ring: MeshInstance3D
var _t := 0.0
var _sig: Array = []


func _ready() -> void:
	_origin = position
	_t = phase_offset
	_rebuild()


func _rebuild() -> void:
	_sig = [size]
	for c in get_children():
		c.queue_free()

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	add_child(col)

	# Smoothly sculpted rounded stone slab (no harsh flat-triangle creases!).
	var body := MeshInstance3D.new()
	body.mesh = CrumblePlatform._smooth_beveled_slab(size, int(position.x * 5.0 + position.y * 3.0))
	body.material_override = ROCK_MAT
	add_child(body)

	# Glowing inlaid turquoise rune trim along the front face + levitation ring underneath.
	var rune_mat := StandardMaterial3D.new()
	rune_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rune_mat.albedo_color = Color(0.45, 1.25, 1.35)

	var trim := CapsuleMesh.new()
	trim.radius = 0.032
	trim.height = maxf(size.x * 0.72, 1.0)
	var tm := MeshInstance3D.new()
	tm.mesh = trim
	tm.material_override = rune_mat
	tm.position = Vector3(0.0, -0.05, size.z * 0.48)
	tm.rotation.z = PI * 0.5
	tm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(tm)

	var tor := TorusMesh.new()
	tor.inner_radius = minf(size.x * 0.34, 1.35)
	tor.outer_radius = tor.inner_radius + 0.045
	tor.rings = 24
	tor.ring_segments = 6
	_ring = MeshInstance3D.new()
	_ring.mesh = tor
	_ring.material_override = rune_mat
	_ring.position = Vector3(0.0, -size.y * 0.58, 0.0)
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)

	# Glowing levitation crystals hanging under the slab.
	var cmat := FX.crystal_material(Color(0.32, 0.98, 1.08), 0.95, 0.90)
	var n := clampi(int(size.x / 1.25), 3, 5)
	for i in n:
		var t := (float(i) + 0.5) / float(n)
		var core := MeshInstance3D.new()
		core.mesh = FX.crystal_prism(0.15 + 0.06 * sin(t * PI), 0.52 + 0.45 * sin(t * PI))
		core.material_override = cmat
		core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		core.position = Vector3(lerpf(-size.x * 0.36, size.x * 0.36, t), -size.y * 0.42, 0.25 * sin(t * 7.0))
		core.rotation = Vector3(PI, t * 4.0, 0.0)
		add_child(core)

	var light := OmniLight3D.new()
	light.light_color = Color(0.32, 0.96, 1.0)
	light.light_energy = 1.55
	light.omni_range = 6.5
	light.omni_attenuation = 1.45
	light.position = Vector3(0.0, -0.75, 0.55)
	add_child(light)

	if not Engine.is_editor_hint():
		var sp := CPUParticles3D.new()
		var pq := QuadMesh.new()
		pq.size = Vector2(0.18, 0.18)
		sp.mesh = pq
		var pm := ShaderMaterial.new()
		pm.shader = MOTE_SHADER
		pm.set_shader_parameter("tint", Color(0.5, 1.3, 1.4, 0.78))
		sp.material_override = pm
		sp.amount = 10
		sp.lifetime = 2.4
		sp.preprocess = 2.4
		sp.local_coords = false
		sp.position = Vector3(0.0, -size.y * 0.65, 0.2)
		sp.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		sp.emission_box_extents = Vector3(size.x * 0.38, 0.1, 0.6)
		sp.direction = Vector3.DOWN
		sp.spread = 25.0
		sp.gravity = Vector3(0.0, -0.15, 0.0)
		sp.initial_velocity_min = 0.1
		sp.initial_velocity_max = 0.35
		sp.scale_amount_min = 0.5
		sp.scale_amount_max = 1.05
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
		ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
		sp.color_ramp = ramp
		add_child(sp)


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		if [size] != _sig:
			_rebuild()
		return
	_t += delta * speed
	position = _origin + travel * sin(_t)
	if _ring:
		_ring.rotation.y = _t * 1.4

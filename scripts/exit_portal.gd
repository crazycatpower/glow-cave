class_name ExitPortal
extends Node3D
## 光之門: the stage exit beside the start. Dormant (a dim stone ring) until the
## stage objective is done, then it lights up; touching it clears the stage.

signal reached

const ROCK_MAT := preload("res://materials/rock_material.tres")
const COL := Color(0.55, 1.25, 1.45)

var active := false
var _ring: MeshInstance3D
var _veil: MeshInstance3D
var _veil_mat: StandardMaterial3D
var _ring_mat: StandardMaterial3D
var _light: OmniLight3D
var _motes: CPUParticles3D
var _player: Node3D
var _done := false
var _t := 0.0


func _ready() -> void:
	add_to_group("exit_portal")
	# Two standing stones framing the gate.
	for side in [-1.0, 1.0]:
		var st := MeshInstance3D.new()
		st.mesh = FX.faceted_slab(Vector3(0.55, 3.4, 0.7), 610 + int(side), 0.08)
		st.material_override = ROCK_MAT
		st.position = Vector3(side * 1.45, 1.7, -0.2)
		st.rotation.z = -side * 0.06
		add_child(st)
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.albedo_color = Color(0.2, 0.32, 0.38)
	_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.12
	tm.outer_radius = 1.3
	_ring.mesh = tm
	_ring.material_override = _ring_mat
	_ring.rotation.x = PI * 0.5
	_ring.position = Vector3(0.0, 1.75, -0.2)
	add_child(_ring)
	_veil_mat = StandardMaterial3D.new()
	_veil_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_veil_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_veil_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_veil_mat.albedo_color = Color(COL.r * 0.5, COL.g * 0.5, COL.b * 0.5, 0.0)
	_veil = MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.12
	disc.bottom_radius = 1.12
	disc.height = 0.02
	_veil.mesh = disc
	_veil.material_override = _veil_mat
	_veil.rotation.x = PI * 0.5
	_veil.position = _ring.position
	add_child(_veil)
	_light = OmniLight3D.new()
	_light.light_color = Color(0.45, 0.9, 1.0)
	_light.light_energy = 0.0
	_light.omni_range = 8.0
	_light.position = Vector3(0.0, 1.8, 1.0)
	add_child(_light)
	_motes = CPUParticles3D.new()
	_motes.emitting = false
	_motes.amount = 26
	_motes.lifetime = 2.2
	_motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_motes.emission_sphere_radius = 1.1
	_motes.direction = Vector3.UP
	_motes.spread = 25.0
	_motes.gravity = Vector3(0.0, 0.6, 0.0)
	_motes.initial_velocity_min = 0.2
	_motes.initial_velocity_max = 0.6
	_motes.scale_amount_min = 0.05
	_motes.scale_amount_max = 0.12
	var dm := SphereMesh.new()
	dm.radius = 0.5
	dm.height = 1.0
	dm.material = _veil_mat.duplicate()
	(dm.material as StandardMaterial3D).albedo_color = Color(COL.r, COL.g, COL.b, 0.9)
	_motes.mesh = dm
	_motes.position = _ring.position
	add_child(_motes)


func activate() -> void:
	if active:
		return
	active = true
	_motes.emitting = true
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_light, "light_energy", 2.2, 1.2)
	tw.tween_method(func(k: float) -> void:
		_ring_mat.albedo_color = Color(0.2, 0.32, 0.38).lerp(COL, k)
		_veil_mat.albedo_color.a = 0.55 * k, 0.0, 1.0, 1.2)


func _process(delta: float) -> void:
	_t += delta
	if not active:
		return
	_ring.rotation.y = sin(_t * 0.8) * 0.12
	_veil_mat.albedo_color.a = 0.45 + 0.12 * sin(_t * 3.0)
	if _done:
		return
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
		return
	var d := _player.global_position + Vector3(0.0, 0.56, 0.0) - _ring.global_position
	d.z = 0.0
	if d.length() < 1.5 and not bool(_player.get("_dead")):
		_done = true
		FX.burst_3d(get_parent(), _ring.global_position, COL, 34,
			Vector2(2.0, 7.0), Vector3.UP, 180.0, 0.0, Vector2(0.3, 0.8), 1.0, true)
		if has_node("/root/SFX"):
			get_node("/root/SFX").play("goal", 0.0, 1.2)
		reached.emit()

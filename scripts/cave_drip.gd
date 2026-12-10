class_name CaveDrip
extends Node3D
## Water dripping from the 3D cave ceiling. Raycasts up/down on start to find
## ceiling and floor, swells a glowing 3D drop, falls, and splashes on impact.

@export var interval := Vector2(1.6, 4.0)
@export var color := Color(0.55, 0.95, 1.1, 0.9)

const GRAVITY := 46.0
const MOTE_SHADER := preload("res://shaders/soft_mote.gdshader")

var _top := Vector3.ZERO
var _bottom := Vector3.ZERO
var _ready_rays := false
var _grow := 0.0
var _period := 2.0
var _drop_active := false
var _drop_y := 0.0
var _drop_vy := 0.0
var _ring_age := 99.0

var _swell_mesh: MeshInstance3D
var _fall_mesh: MeshInstance3D
var _ring_mesh: MeshInstance3D
var _ring_mat: StandardMaterial3D


func _ready() -> void:
	_period = randf_range(interval.x, interval.y)
	_grow = randf()

	var drop_mat := StandardMaterial3D.new()
	drop_mat.albedo_color = Color(color.r * 0.9, color.g * 1.1, color.b * 1.2, 0.82)
	drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop_mat.emission_enabled = true
	drop_mat.emission = Color(color.r, color.g, color.b)
	drop_mat.emission_energy_multiplier = 1.4
	drop_mat.roughness = 0.05
	drop_mat.rim_enabled = true
	drop_mat.rim = 0.9

	var sph := _make_teardrop_mesh()

	var halo_mat := ShaderMaterial.new()
	halo_mat.shader = MOTE_SHADER
	halo_mat.set_shader_parameter("tint", Color(color.r * 1.3, color.g * 1.3, color.b * 1.3, 0.6))
	var halo_quad := QuadMesh.new()
	halo_quad.size = Vector2(0.4, 0.4)

	_swell_mesh = MeshInstance3D.new()
	_swell_mesh.mesh = sph
	_swell_mesh.material_override = drop_mat
	_swell_mesh.visible = false
	add_child(_swell_mesh)
	var h1 := MeshInstance3D.new()
	h1.mesh = halo_quad
	h1.material_override = halo_mat
	h1.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_swell_mesh.add_child(h1)

	_fall_mesh = MeshInstance3D.new()
	_fall_mesh.mesh = sph
	_fall_mesh.material_override = drop_mat
	_fall_mesh.visible = false
	add_child(_fall_mesh)
	var h2 := MeshInstance3D.new()
	h2.mesh = halo_quad
	h2.material_override = halo_mat
	h2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fall_mesh.add_child(h2)

	var torus := TorusMesh.new()
	torus.inner_radius = 0.92
	torus.outer_radius = 1.0
	torus.rings = 20
	torus.ring_segments = 6
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_ring_mat.albedo_color = Color(color.r * 1.6, color.g * 1.6, color.b * 1.6, 0.0)
	_ring_mesh = MeshInstance3D.new()
	_ring_mesh.mesh = torus
	_ring_mesh.material_override = _ring_mat
	_ring_mesh.visible = false
	add_child(_ring_mesh)


func _make_teardrop_mesh() -> ArrayMesh:
	var sph := SphereMesh.new()
	sph.radius = 0.055
	sph.height = 0.15
	sph.radial_segments = 10
	sph.rings = 8
	var arr := sph.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		var v := verts[i]
		if v.y > 0.0:
			var u := v.y / 0.075
			var k := 1.0 - 0.7 * u
			v.x *= k
			v.z *= k
			v.y += 0.05 * u * u
		verts[i] = v
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TANGENT] = null
	var st := SurfaceTool.new()
	var tmp := ArrayMesh.new()
	tmp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	st.create_from(tmp, 0)
	st.generate_normals()
	return st.commit()


func _physics_process(_delta: float) -> void:
	if _ready_rays:
		return
	var space := get_world_3d().direct_space_state
	var up := space.intersect_ray(PhysicsRayQueryParameters3D.create(global_position, global_position + Vector3(0, 60.0, 0)))
	var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(global_position, global_position + Vector3(0, -60.0, 0)))
	_top = up.position if not up.is_empty() else global_position
	_bottom = down.position if not down.is_empty() else global_position + Vector3(0, -18.0, 0)
	_ready_rays = true
	_swell_mesh.visible = true
	set_physics_process(false)


func _process(delta: float) -> void:
	if not _ready_rays:
		return
	_grow += delta / _period
	if _grow >= 1.0:
		_grow = 0.0
		_period = randf_range(interval.x, interval.y)
		_drop_active = true
		_drop_y = _top.y - 0.12
		_drop_vy = 0.0
		_fall_mesh.visible = true

	var g := ease(_grow, 2.0)
	_swell_mesh.global_position = _top - Vector3(0.0, 0.04 + g * 0.09, 0.0)
	_swell_mesh.scale = Vector3(0.5 + 0.6 * g, 0.6 + 1.1 * g, 0.5 + 0.6 * g)

	if _drop_active:
		_drop_vy += GRAVITY * delta
		_drop_y -= _drop_vy * delta
		_fall_mesh.global_position = Vector3(_top.x, _drop_y, _top.z)
		_fall_mesh.scale = Vector3(0.75, 1.0 + minf(_drop_vy * 0.08, 2.2), 0.75)
		if _drop_y <= _bottom.y:
			_drop_active = false
			_fall_mesh.visible = false
			_ring_age = 0.0
			_ring_mesh.visible = true
			_ring_mesh.global_position = _bottom + Vector3(0.0, 0.03, 0.0)
			FX.burst_3d(get_parent(), _bottom + Vector3(0.0, 0.05, 0.0), color, 5,
				Vector2(1.5, 4.2), Vector3.UP, 65.0, -24.0, Vector2(0.28, 0.55), 0.4, true)
			for water in get_tree().get_nodes_in_group("water_pool"):
				if water.has_method("contains_x") and water.contains_x(_bottom.x) \
						and absf(water.global_position.y - _bottom.y) < 5.0 and water.has_method("ripple"):
					water.ripple(_bottom.x)
			var player := get_tree().get_first_node_in_group("player") as Node3D
			if player and has_node("/root/SFX"):
				var d := _bottom.distance_to(player.global_position)
				if d < 14.0:
					var vol := lerpf(-14.5, -24.0, d / 14.0)
					get_node("/root/SFX").play("drip", vol, randf_range(0.88, 1.22))

	if _ring_age < 0.42:
		_ring_age += delta
		var t := clampf(_ring_age / 0.42, 0.0, 1.0)
		var rad := 0.08 + t * 0.55
		_ring_mesh.scale = Vector3(rad, 0.06, rad)
		_ring_mat.albedo_color.a = (1.0 - t) * 0.65
		if t >= 1.0:
			_ring_mesh.visible = false

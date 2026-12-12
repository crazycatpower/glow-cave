@tool
class_name CrumblePlatform
extends StaticBody3D
## Translucent gemstone crystal bridge: shimmers and shakes when stepped on,
## shatters into 3D crystal shards after `crumble_delay`, and reforms after `reform_time`.

const MOTE_SHADER := preload("res://shaders/soft_mote.gdshader")

@export var size := Vector3(4.2, 0.9, 3.6)
@export var crumble_delay := 0.72
@export var reform_time := 3.0
@export var platform_color := Color(0.36, 0.88, 1.02)

var _mesh_node: Node3D
var _mat: StandardMaterial3D
var _core_mat: StandardMaterial3D
var _col: CollisionShape3D
var _state := 0  # 0=solid, 1=shaking, 2=broken
var _timer := 0.0
var _sig: Array = []


func _ready() -> void:
	_rebuild()


func _rebuild() -> void:
	_sig = [size, platform_color]
	for c in get_children():
		c.queue_free()

	_col = CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	_col.shape = shape
	add_child(_col)

	_mesh_node = Node3D.new()
	add_child(_mesh_node)

	var mx := maxf(maxf(platform_color.r, maxf(platform_color.g, platform_color.b)), 0.01)
	var base_c := Color(platform_color.r / mx, platform_color.g / mx, platform_color.b / mx)

	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(base_c.r * 0.24, base_c.g * 0.24, base_c.b * 0.28, 0.78)
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.emission_enabled = true
	_mat.emission = base_c
	_mat.emission_energy_multiplier = 0.20
	_mat.roughness = 0.06
	_mat.metallic = 0.28
	_mat.metallic_specular = 0.90
	_mat.clearcoat_enabled = true
	_mat.clearcoat = 0.95
	_mat.clearcoat_roughness = 0.05
	_mat.rim_enabled = true
	_mat.rim = 0.92
	_mat.rim_tint = 0.85

	var slab := MeshInstance3D.new()
	slab.mesh = _smooth_beveled_slab(size, int(position.x * 7.0 + position.y * 3.0))
	slab.material_override = _mat
	slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh_node.add_child(slab)

	# Glowing inner crystal core filaments visible inside the translucent glass bridge!
	_core_mat = StandardMaterial3D.new()
	_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_core_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_core_mat.albedo_color = Color(base_c.r * 0.9 + 0.2, base_c.g * 0.9 + 0.2, base_c.b * 0.9 + 0.2, 0.42)

	var core_bar := CapsuleMesh.new()
	core_bar.radius = 0.06
	core_bar.height = maxf(size.x * 0.84, 0.8)
	var core_mi := MeshInstance3D.new()
	core_mi.mesh = core_bar
	core_mi.material_override = _core_mat
	core_mi.rotation.z = PI * 0.5
	core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh_node.add_child(core_mi)

	# Crystal icicle shards growing down from the underside.
	var rng := RandomNumberGenerator.new()
	rng.seed = int(position.x * 13.0 + position.y * 7.0)
	for i in clampi(int(size.x / 1.0), 3, 8):
		var shard := MeshInstance3D.new()
		shard.mesh = FX.crystal_prism(rng.randf_range(0.11, 0.22), rng.randf_range(0.42, 1.05))
		shard.material_override = _mat
		shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shard.position = Vector3(rng.randf_range(-size.x * 0.42, size.x * 0.42), -size.y * 0.32, rng.randf_range(-size.z * 0.28, size.z * 0.28))
		shard.rotation = Vector3(PI + rng.randf_range(-0.22, 0.22), rng.randf_range(0.0, TAU), rng.randf_range(-0.22, 0.22))
		_mesh_node.add_child(shard)

	# Soft radial underglow halo.
	var hmat := ShaderMaterial.new()
	hmat.shader = MOTE_SHADER
	hmat.set_shader_parameter("tint", Color(base_c.r * 1.1, base_c.g * 1.1, base_c.b * 1.15, 0.28))
	var hquad := QuadMesh.new()
	hquad.size = Vector2(size.x * 0.95, 1.6)
	var halo := MeshInstance3D.new()
	halo.mesh = hquad
	halo.material_override = hmat
	halo.position = Vector3(0.0, -0.15, -0.2)
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh_node.add_child(halo)


static func _smooth_beveled_slab(sz: Vector3, seed_val: int) -> ArrayMesh:
	var box := BoxMesh.new()
	box.size = sz
	box.subdivide_width = clampi(int(sz.x / 0.65), 3, 24)
	box.subdivide_height = 2
	box.subdivide_depth = 4
	var arrays := box.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx_arr: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var h := sz * 0.5
	var r := minf(0.32, minf(sz.x, minf(sz.y, sz.z)) * 0.36)
	var inner := h - Vector3(r, r, r)
	var rounded_n := PackedVector3Array()
	rounded_n.resize(verts.size())
	for i in verts.size():
		var v := verts[i]
		var cl := v.clamp(-inner, inner)
		var dv := v - cl
		var n := dv.normalized() if dv.length_squared() > 0.000001 else Vector3.UP
		v = cl + n * r
		rounded_n[i] = n
		var key := (v * 6.0).round() + Vector3(seed_val, 0.0, 0.0)
		var und := FX._h3(key, 1.0) * 0.05
		if n.y > 0.6:
			und *= 0.15
		verts[i] = v + n * und
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	for t in range(0, idx_arr.size(), 3):
		var ia := idx_arr[t]; var ib := idx_arr[t + 1]; var ic := idx_arr[t + 2]
		var fn := (verts[ib] - verts[ia]).cross(verts[ic] - verts[ia])
		normals[ia] += fn; normals[ib] += fn; normals[ic] += fn
	var weld := {}
	for i in verts.size():
		var wkey := Vector3i((verts[i] * 256.0).round())
		weld[wkey] = weld.get(wkey, Vector3.ZERO) + normals[i] * (1.0 if normals[i].dot(rounded_n[i]) >= 0.0 else -1.0)
	for i in verts.size():
		var wn: Vector3 = weld[Vector3i((verts[i] * 256.0).round())]
		normals[i] = wn.normalized() if wn.length_squared() > 0.0 else rounded_n[i]
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = null
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		if [size, platform_color] != _sig:
			_rebuild()
		return

	match _state:
		0:
			var player := get_tree().get_first_node_in_group("player") as CharacterBody3D
			var grounded: bool = player != null and (player.is_on_floor() or (player.has_method("is_grounded") and bool(player.call("is_grounded"))))
			if grounded:
				var p := player.global_position
				var top := global_position.y + size.y * 0.5
				if absf(p.x - global_position.x) <= size.x * 0.5 + 0.42 and absf(p.y - top) < 0.42:
					if player.has_method("is_hard") and player.is_hard():
						_shatter()  # hardened slime is too heavy: it breaks straight through
						return
					_state = 1
					_timer = crumble_delay
					if has_node("/root/SFX"):
						get_node("/root/SFX").play("crumble_warn", -4.0, 1.0)
		1:
			_timer -= delta
			var frac := 1.0 - clampf(_timer / crumble_delay, 0.0, 1.0)
			_mesh_node.position = Vector3(randf_range(-0.1, 0.1), randf_range(-0.06, 0.06), 0.0) * (0.4 + frac)
			_mat.emission_energy_multiplier = 0.20 + frac * 1.75
			if _core_mat:
				_core_mat.albedo_color.a = 0.42 + frac * 0.55
			if _timer <= 0.0:
				_shatter()
		2:
			_timer -= delta
			if _timer <= 0.0:
				_reform()


## The hardened slime rammed into it.
func smash_by_player(_v: Vector3) -> void:
	if _state != 2:
		_shatter()


func _shatter() -> void:
	_state = 2
	_timer = reform_time
	_col.disabled = true
	_mesh_node.visible = false
	_mesh_node.position = Vector3.ZERO
	if has_node("/root/SFX"):
		get_node("/root/SFX").play("crumble_break", -2.5, randf_range(0.92, 1.08))
	FX.burst_3d(get_parent(), global_position, Color(platform_color.r * 1.4, platform_color.g * 1.4, platform_color.b * 1.5, 0.9),
		18, Vector2(1.8, 5.5), Vector3.DOWN, 120.0, -22.0, Vector2(0.55, 1.25), 0.75, true)


func _reform() -> void:
	var player := get_tree().get_first_node_in_group("player") as Player
	if player:
		var offset := (player._center() - global_position).abs() - size * 0.5
		if offset.max(Vector3.ZERO).length() <= Player.BODY_R + 0.05:
			_timer = 0.12
			return
	_state = 0
	_col.disabled = false
	_mesh_node.visible = true
	_mat.emission_energy_multiplier = 0.20
	if _core_mat:
		_core_mat.albedo_color.a = 0.42
	_mesh_node.scale = Vector3.ONE

@tool
class_name BounceMushroom
extends Node3D
## Bioluminescent 3D bounce mushroom: sculpted scalloped umbrella cap, pleated radial
## luminous gills, curved bulbous stem, and drifting spores.
## Origin = ground contact point.

const MOTE_SHADER := preload("res://shaders/soft_mote.gdshader")

@export var bounce_velocity := 31.5
@export var cap_color := Color(0.75, 0.35, 1.0)
@export var mushroom_scale := 1.0

var _cap_root: Node3D
var _light: OmniLight3D
var _stretch := 1.0
var _stretch_v := 0.0
var _cooldown := 0.0
var _t := 0.0
var _sig: Array = []


func _ready() -> void:
	_rebuild()
	_t = randf() * 10.0


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		var s := [cap_color, mushroom_scale]
		if s != _sig:
			_sig = s
			_rebuild()
		return

	_t += delta
	_cooldown = maxf(_cooldown - delta, 0.0)

	# Underdamped spring wobble for the mushroom cap after a bounce.
	var dt := minf(delta, 1.0 / 30.0)
	_stretch_v += (1.0 - _stretch) * 280.0 * dt
	_stretch_v *= exp(-10.5 * dt)
	_stretch = clampf(_stretch + _stretch_v * dt, 0.45, 1.55)
	if _cap_root:
		var sx := 1.0 / sqrt(_stretch)
		_cap_root.scale = Vector3(sx, _stretch, sx)
	if _light:
		var flash := maxf(absf(_stretch - 1.0) * 3.0, 0.0)
		_light.light_energy = 1.65 + 0.24 * sin(_t * 2.2) + flash * 1.5


func _rebuild() -> void:
	_sig = [cap_color, mushroom_scale]
	for c in get_children():
		c.queue_free()

	var s := mushroom_scale
	var stem_mat := StandardMaterial3D.new()
	stem_mat.albedo_color = Color(0.34, 0.44, 0.52)
	stem_mat.emission_enabled = true
	stem_mat.emission = cap_color.lerp(Color(0.35, 0.85, 0.95), 0.45)
	stem_mat.emission_energy_multiplier = 0.22
	stem_mat.roughness = 0.62
	stem_mat.rim_enabled = true
	stem_mat.rim = 0.55

	var cap_mat := StandardMaterial3D.new()
	cap_mat.albedo_color = cap_color.darkened(0.34)
	cap_mat.emission_enabled = true
	cap_mat.emission = cap_color
	cap_mat.emission_energy_multiplier = 0.48
	cap_mat.roughness = 0.22
	cap_mat.clearcoat_enabled = true
	cap_mat.clearcoat = 0.55
	cap_mat.clearcoat_roughness = 0.14
	cap_mat.rim_enabled = true
	cap_mat.rim = 0.85
	cap_mat.rim_tint = 0.8
	cap_mat.backlight_enabled = true
	cap_mat.backlight = cap_color.lightened(0.25)

	var gill_mat := StandardMaterial3D.new()
	gill_mat.albedo_color = cap_color.lightened(0.25)
	gill_mat.emission_enabled = true
	gill_mat.emission = cap_color.lerp(Color(1.0, 0.86, 0.98), 0.48)
	gill_mat.emission_energy_multiplier = 1.05
	gill_mat.roughness = 0.35

	var spot_mat := StandardMaterial3D.new()
	spot_mat.albedo_color = cap_color.lightened(0.45)
	spot_mat.emission_enabled = true
	spot_mat.emission = cap_color.lerp(Color(1.0, 0.96, 1.0), 0.68)
	spot_mat.emission_energy_multiplier = 1.15
	spot_mat.roughness = 0.25

	# 1. Gracefully curved bulbous-base organic mushroom stem + tiny side baby-shroom!
	var stem := MeshInstance3D.new()
	stem.mesh = _make_organic_stem(s)
	stem.material_override = stem_mat
	add_child(stem)

	# Tiny companion sprout mushroom tucked at the base behind play line for natural charm.
	var baby := Node3D.new()
	baby.position = Vector3(-0.42 * s, 0.0, -0.35 * s)
	baby.rotation.z = 0.34
	baby.scale = Vector3.ONE * 0.34
	var b_stem := MeshInstance3D.new()
	b_stem.mesh = _make_organic_stem(s)
	b_stem.material_override = stem_mat
	b_stem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	baby.add_child(b_stem)
	var b_cap := MeshInstance3D.new()
	b_cap.mesh = _make_umbrella_cap(s)
	b_cap.material_override = cap_mat
	b_cap.position = Vector3(0.0, 0.62 * s, 0.0)
	b_cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	baby.add_child(b_cap)
	add_child(baby)

	# 2. Springing cap root.
	_cap_root = Node3D.new()
	_cap_root.position = Vector3(0.0, 0.62 * s, 0.0)
	add_child(_cap_root)

	var cap := MeshInstance3D.new()
	cap.mesh = _make_umbrella_cap(s)
	cap.material_override = cap_mat
	_cap_root.add_child(cap)

	# 3. Sculpted radial pleated luminous gills underneath the cap!
	var gills := MeshInstance3D.new()
	gills.mesh = _make_pleated_gills(s)
	gills.material_override = gill_mat
	gills.position = Vector3(0.0, 0.02 * s, 0.0)
	gills.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cap_root.add_child(gills)

	# 4. Varied organic glowing spots following the curved umbrella dome.
	var dot := SphereMesh.new()
	dot.radius = 1.0
	dot.height = 0.7
	dot.radial_segments = 8
	dot.rings = 4
	var spots := [
		Vector4(-0.42, 0.24, 0.26, 0.095),
		Vector4(0.38, 0.26, 0.28, 0.088),
		Vector4(0.02, 0.39, 0.08, 0.115),
		Vector4(-0.18, 0.32, 0.44, 0.072),
		Vector4(0.22, 0.19, 0.52, 0.062),
		Vector4(-0.48, 0.16, -0.18, 0.075),
		Vector4(0.42, 0.20, -0.22, 0.078),
	]
	for sp: Vector4 in spots:
		var m := MeshInstance3D.new()
		m.mesh = dot
		m.material_override = spot_mat
		var p := Vector3(sp.x, sp.y, sp.z) * s
		m.position = p
		m.scale = Vector3(sp.w, sp.w * 0.55, sp.w) * s
		m.rotation = Vector3(sp.z * 0.55, 0.0, -sp.x * 0.55)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_cap_root.add_child(m)

	# 5. Soft OmniLight3D + gentle drifting spore motes under the gills.
	_light = OmniLight3D.new()
	_light.light_color = cap_color
	_light.light_energy = 1.65
	_light.omni_range = 6.8 * s
	_light.omni_attenuation = 1.4
	_light.position = Vector3(0.0, 0.88 * s, 0.55)
	add_child(_light)

	if not Engine.is_editor_hint():
		var spores := CPUParticles3D.new()
		var pquad := QuadMesh.new()
		pquad.size = Vector2(0.15, 0.15)
		spores.mesh = pquad
		var pmat := ShaderMaterial.new()
		pmat.shader = MOTE_SHADER
		pmat.set_shader_parameter("tint", Color(cap_color.r * 1.45, cap_color.g * 1.45, cap_color.b * 1.55, 0.72))
		spores.material_override = pmat
		spores.amount = 8
		spores.lifetime = 3.2
		spores.preprocess = 3.2
		spores.position = Vector3(0.0, 0.55 * s, 0.15)
		spores.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		spores.emission_box_extents = Vector3(0.75 * s, 0.2 * s, 0.5 * s)
		spores.direction = Vector3.UP
		spores.spread = 90.0
		spores.gravity = Vector3(0.0, 0.08, 0.0)
		spores.initial_velocity_min = 0.05
		spores.initial_velocity_max = 0.18
		spores.scale_amount_min = 0.45
		spores.scale_amount_max = 1.0
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.3, 0.75, 1.0])
		ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		spores.color_ramp = ramp
		add_child(spores)

		var area := Area3D.new()
		area.monitoring = true
		area.monitorable = false
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(1.55 * s, 0.65 * s, 1.8)
		col.shape = shape
		col.position = Vector3(0.0, 0.78 * s, 0.0)
		area.add_child(col)
		area.body_entered.connect(_on_body_entered)
		add_child(area)


func _make_organic_stem(s: float) -> ArrayMesh:
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 0.66 * s
	cyl.radial_segments = 12
	cyl.rings = 7
	var arr := cyl.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var h := 0.66 * s
	for i in verts.size():
		var v := verts[i]
		var u := clampf(v.y / h + 0.5, 0.0, 1.0)  # 0 at base, 1 under cap
		# Bulbous root base tapering to a slender waist, flaring slightly into gills.
		var rad := s * (0.31 * pow(1.0 - u, 1.8) + 0.155 + 0.05 * pow(u, 3.0))
		var bend_x := sin(u * PI) * 0.055 * s
		v.x = v.x * rad + bend_x
		v.z = v.z * rad
		v.y += h * 0.46
		verts[i] = v
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TANGENT] = null
	var st := SurfaceTool.new()
	var tmp := ArrayMesh.new()
	tmp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	st.create_from(tmp, 0)
	st.generate_normals()
	return st.commit()


func _make_umbrella_cap(s: float) -> ArrayMesh:
	var sph := SphereMesh.new()
	sph.radius = 0.90 * s
	sph.height = 0.74 * s
	sph.radial_segments = 24
	sph.rings = 12
	var arr := sph.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		var v := verts[i]
		var r_xz := Vector2(v.x, v.z).length() / maxf(0.90 * s, 0.01)
		var ang := atan2(v.z, v.x)
		if v.y < 0.0:
			# Tuck lower hemisphere cleanly up into an umbrella skirt lip!
			v.y *= 0.22
		else:
			# Gentle central umbo dome + flared scalloped skirt rim!
			var umbo := exp(-r_xz * r_xz * 4.5) * 0.09 * s
			v.y += umbo
		var scallop := 1.0 + 0.045 * sin(ang * 7.0) * smoothstep(0.45, 1.0, r_xz)
		var skirt_drop := -0.04 * s * cos(ang * 7.0) * smoothstep(0.6, 1.0, r_xz)
		v.x *= scallop
		v.z *= scallop
		v.y += skirt_drop + 0.08 * s
		verts[i] = v
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TANGENT] = null
	var st := SurfaceTool.new()
	var tmp := ArrayMesh.new()
	tmp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	st.create_from(tmp, 0)
	st.generate_normals()
	return st.commit()


func _make_pleated_gills(s: float) -> ArrayMesh:
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.82 * s
	cyl.bottom_radius = 0.18 * s
	cyl.height = 0.12 * s
	cyl.radial_segments = 32
	cyl.rings = 2
	var arr := cyl.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		var v := verts[i]
		var ang := atan2(v.z, v.x)
		var pleat := sin(ang * 16.0) * 0.022 * s
		v.y += pleat
		verts[i] = v
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TANGENT] = null
	var st := SurfaceTool.new()
	var tmp := ArrayMesh.new()
	tmp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	st.create_from(tmp, 0)
	st.generate_normals()
	return st.commit()


func _on_body_entered(body: Node3D) -> void:
	if _cooldown > 0.0:
		return
	if not body.is_in_group("player"):
		return
	_cooldown = 0.18
	_stretch = 0.52
	_stretch_v = 11.5
	if body.has_method("on_mushroom_bounce"):
		body.on_mushroom_bounce(bounce_velocity)
	if has_node("/root/SFX"):
		get_node("/root/SFX").play("bounce", -2.0, randf_range(0.95, 1.08))
	for water in get_tree().get_nodes_in_group("water_pool"):
		if water.has_method("contains_x") and water.contains_x(global_position.x) \
				and absf(water.global_position.y - global_position.y) < 4.0 and water.has_method("ripple"):
			water.ripple(global_position.x)
	FX.burst_3d(get_parent(), global_position + Vector3(0.0, 0.95 * mushroom_scale, 0.0),
		Color(cap_color.r * 1.4, cap_color.g * 1.4, cap_color.b * 1.5, 0.9), 14,
		Vector2(2.5, 6.5), Vector3.UP, 65.0, -14.0, Vector2(0.45, 0.95), 0.6, true)

@tool
class_name Lantern
extends Node3D
## Bioluminescent glow-fruit hanging from the ceiling on a braided root vine:
## sculpted leafy calyx petals, translucent amber sac with glowing inner seed,
## soft warm aura halo, and orbiting pollen motes.
## Origin = ceiling anchor; the sac hangs downward (-Y).

const MOTE_SHADER := preload("res://shaders/soft_mote.gdshader")

@export var chain_length := 6.0
@export var light_color := Color(1.0, 0.74, 0.38)
@export var light_energy := 2.4
@export var light_range := 13.5
@export var is_checkpoint := true

var _light: OmniLight3D
var _glass_mat: StandardMaterial3D
var _sac: MeshInstance3D
var _halo: MeshInstance3D
var _pollen: Array[MeshInstance3D] = []
var _t := 0.0
var _activated := false
var _flare := 0.0
var _sig: Array = []


func _ready() -> void:
	_rebuild()
	_t = randf() * 10.0


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		var s := [chain_length, light_color, light_energy, light_range]
		if s != _sig:
			_sig = s
			_rebuild()
		return
	_t += delta
	_flare = maxf(_flare - delta * 2.2, 0.0)
	var swing := 0.032 + _flare * 0.08
	rotation.z = sin(_t * 1.15) * swing
	var base_y := -chain_length - 0.48
	if _sac:
		var b := 1.0 + 0.045 * sin(_t * 2.2) + _flare * 0.16
		_sac.scale = Vector3(b, 2.0 - b, b)
	if _halo:
		var hs := (1.0 + 0.08 * sin(_t * 2.6)) * (1.28 if _activated else 1.0) + _flare * 0.5
		_halo.scale = Vector3.ONE * hs
	for i in _pollen.size():
		var ang := _t * (1.2 + float(i) * 0.35) + float(i) * TAU / 3.0
		var rad := 0.48 + 0.10 * sin(_t * 2.1 + float(i))
		_pollen[i].position = Vector3(cos(ang) * rad, base_y + sin(_t * 1.7 + float(i) * 2.0) * 0.22, sin(ang) * rad * 0.6)
	if _light:
		var base_e := light_energy * (1.30 if _activated else 1.0)
		_light.light_energy = (base_e + _flare * 4.5) * (0.93 + 0.07 * sin(_t * 8.5) * sin(_t * 3.4))

	if is_checkpoint and not _activated:
		var player := get_tree().get_first_node_in_group("player") as Node3D
		if player:
			var lamp_pos := global_position + Vector3(0.0, -chain_length - 0.5, 0.0)
			if absf(player.global_position.x - lamp_pos.x) < 3.2 and absf(player.global_position.y - lamp_pos.y) < 5.5:
				_activate_checkpoint(player, lamp_pos)


func _activate_checkpoint(player: Node3D, lamp_pos: Vector3) -> void:
	_activated = true
	_flare = 1.0
	if _glass_mat:
		_glass_mat.emission_energy_multiplier = 2.2
	if player.has_method("set_checkpoint"):
		player.set_checkpoint(player.global_position)
	if has_node("/root/SFX"):
		get_node("/root/SFX").play("checkpoint", -3.0, 1.0)
	FX.burst_3d(get_parent(), lamp_pos, Color(1.25, 0.92, 0.45, 0.95), 18,
		Vector2(2.0, 5.8), Vector3.UP, 150.0, -9.0, Vector2(0.35, 0.85), 0.75, true)


func _rebuild() -> void:
	_sig = [chain_length, light_color, light_energy, light_range]
	for c in get_children():
		c.queue_free()
	_pollen.clear()

	var vine_mat := StandardMaterial3D.new()
	vine_mat.albedo_color = Color(0.08, 0.15, 0.13)
	vine_mat.roughness = 0.85
	vine_mat.rim_enabled = true
	vine_mat.rim = 0.45

	var sac_mat := StandardMaterial3D.new()
	sac_mat.albedo_color = Color(light_color.r * 0.85, light_color.g * 0.65, light_color.b * 0.45, 0.74)
	sac_mat.emission_enabled = true
	sac_mat.emission = light_color
	sac_mat.emission_energy_multiplier = 0.85
	sac_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sac_mat.roughness = 0.16
	sac_mat.rim_enabled = true
	sac_mat.rim = 0.75
	sac_mat.rim_tint = 0.8
	_glass_mat = sac_mat

	var seed_mat := StandardMaterial3D.new()
	seed_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	seed_mat.albedo_color = Color(1.38, 1.12, 0.65)

	var base_y := -chain_length

	# 1. Organic kinked root vine + tiny side leaf shoots along the stem.
	var segs := maxi(3, int(chain_length / 1.4))
	var prev := Vector3.ZERO
	var tiny_leaf := SphereMesh.new()
	tiny_leaf.radius = 0.10
	tiny_leaf.height = 0.05
	tiny_leaf.radial_segments = 6
	tiny_leaf.rings = 3
	for i in segs:
		var t := float(i + 1) / float(segs)
		var p := Vector3(sin(t * 5.2 + chain_length) * 0.10 * (1.0 - t), base_y * t, 0.0)
		var seg := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = lerpf(0.072, 0.032, float(i) / segs)
		cyl.bottom_radius = lerpf(0.072, 0.032, t)
		cyl.height = prev.distance_to(p)
		cyl.radial_segments = 6
		cyl.rings = 1
		seg.mesh = cyl
		seg.material_override = vine_mat
		seg.position = (prev + p) * 0.5
		seg.rotation.z = atan2(p.x - prev.x, prev.y - p.y)
		seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(seg)
		if i > 0 and i < segs - 1:
			var lf := MeshInstance3D.new()
			lf.mesh = tiny_leaf
			lf.material_override = vine_mat
			var side := -1.0 if (i % 2 == 0) else 1.0
			lf.position = p + Vector3(side * 0.10, 0.0, 0.0)
			lf.rotation.z = side * -0.45
			lf.scale = Vector3(1.4, 0.8, 0.8)
			lf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(lf)
		prev = p

	# 2. Four curled organic calyx petals cupping the top of the glow-fruit.
	var petal_mesh := SphereMesh.new()
	petal_mesh.radius = 0.14
	petal_mesh.height = 0.36
	petal_mesh.radial_segments = 8
	petal_mesh.rings = 5
	for k in 5:
		var a := TAU * float(k) / 5.0
		var pet := MeshInstance3D.new()
		pet.mesh = petal_mesh
		pet.material_override = vine_mat
		pet.scale = Vector3(0.75, 1.0, 0.35)
		pet.position = Vector3(cos(a) * 0.16, base_y - 0.16, sin(a) * 0.16)
		pet.rotation = Vector3(sin(a) * 0.55, -a + PI * 0.5, -cos(a) * 0.55)
		pet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(pet)

	# 3. Soft radial warm amber halo behind the sac.
	var hmat := ShaderMaterial.new()
	hmat.shader = MOTE_SHADER
	hmat.set_shader_parameter("tint", Color(light_color.r * 1.25, light_color.g * 1.15, light_color.b * 0.95, 0.52))
	hmat.set_shader_parameter("core_sharpness", 2.8)
	hmat.set_shader_parameter("halo_strength", 0.90)
	var hquad := QuadMesh.new()
	hquad.size = Vector2(1.75, 1.75)
	_halo = MeshInstance3D.new()
	_halo.mesh = hquad
	_halo.material_override = hmat
	_halo.position = Vector3(0.0, base_y - 0.48, -0.15)
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_halo)

	# 4. Translucent teardrop glow-sac + bright inner seed core.
	var sac := MeshInstance3D.new()
	sac.mesh = _make_teardrop_sac()
	sac.material_override = sac_mat
	sac.position = Vector3(0.0, base_y - 0.48, 0.0)
	sac.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sac)
	_sac = sac

	var inner_seed := MeshInstance3D.new()
	var s_sph := SphereMesh.new()
	s_sph.radius = 0.13
	s_sph.height = 0.32
	s_sph.radial_segments = 10
	s_sph.rings = 6
	inner_seed.mesh = s_sph
	inner_seed.material_override = seed_mat
	inner_seed.position = Vector3(0.0, -0.04, 0.0)
	inner_seed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sac.add_child(inner_seed)

	# 5. Three tiny warm pollen motes orbiting gently around the fruit.
	var pquad := QuadMesh.new()
	pquad.size = Vector2(0.18, 0.18)
	var pmat := ShaderMaterial.new()
	pmat.shader = MOTE_SHADER
	pmat.set_shader_parameter("tint", Color(1.35, 1.05, 0.48, 0.88))
	for i in 3:
		var pm := MeshInstance3D.new()
		pm.mesh = pquad
		pm.material_override = pmat
		pm.position = Vector3(0.35, base_y - 0.48, 0.0)
		pm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(pm)
		_pollen.append(pm)

	# Warm flickering 3D point light.
	_light = OmniLight3D.new()
	_light.light_color = light_color
	_light.light_energy = light_energy
	_light.omni_range = light_range
	_light.omni_attenuation = 1.35
	_light.position = Vector3(0.0, base_y - 0.52, 0.8)
	add_child(_light)


func _make_teardrop_sac() -> ArrayMesh:
	var sph := SphereMesh.new()
	sph.radius = 0.32
	sph.height = 0.78
	sph.radial_segments = 16
	sph.rings = 10
	var arr := sph.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		var v := verts[i]
		var u := clampf(v.y / 0.78 + 0.5, 0.0, 1.0)  # 0 at bottom, 1 at top stem
		var plump := 1.16 - 0.52 * pow(u, 1.5)
		var rib := 1.0 + 0.05 * cos(atan2(v.z, v.x) * 5.0)
		v.x *= plump * rib
		v.z *= plump * rib
		verts[i] = v
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TANGENT] = null
	var st := SurfaceTool.new()
	var tmp := ArrayMesh.new()
	tmp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	st.create_from(tmp, 0)
	st.generate_normals()
	return st.commit()

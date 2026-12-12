@tool
class_name RelicShrine
extends Node3D
## Ancient Metroidvania Ability Pedestal: sculpted crescent stone monolith arch
## with glowing rune inlays, floating faceted relic gem, and rising sacred motes.
## Grants a permanent movement ability ("elastic", "ceiling" or "assimilate").

signal unlocked(ability_id: String, title: String, subtitle: String)

const ROCK_MAT := preload("res://materials/rock_material.tres")
const MOTE_SHADER := preload("res://shaders/soft_mote.gdshader")

@export var ability_id := "elastic"
@export var title := "彈 性 身 軀"
@export var subtitle := "貼在牆面時按住空白鍵蓄力、放開彈射"
@export var relic_color := Color(0.45, 1.4, 1.55)

var _ring_outer: MeshInstance3D
var _ring_inner: MeshInstance3D
var _orb: MeshInstance3D
var _halo: MeshInstance3D
var _motes: CPUParticles3D
var _light: OmniLight3D
var _t := 0.0
var _claimed := false


func _ready() -> void:
	add_to_group("relic_shrine")
	_build()


func set_claimed_silent() -> void:
	_claimed = true
	if _orb:
		_orb.visible = false
	if _ring_inner:
		_ring_inner.visible = false
	if _halo:
		_halo.visible = false
	if _motes:
		_motes.emitting = false
	if _light:
		_light.light_energy = 1.15


func _build() -> void:
	for c in get_children():
		c.queue_free()

	var mx := maxf(maxf(relic_color.r, maxf(relic_color.g, relic_color.b)), 0.01)
	var norm_col := Color(relic_color.r / mx, relic_color.g / mx, relic_color.b / mx)
	var seal := MeshInstance3D.new()
	var disk := QuadMesh.new()
	disk.size = Vector2(8.2, 8.2)
	var etching := ShaderMaterial.new()
	etching.shader = preload("res://shaders/spring_seal.gdshader")
	etching.set_shader_parameter("tint", norm_col)
	etching.set_shader_parameter("petals", {"elastic": 6.0, "ceiling": 9.0, "assimilate": 12.0}.get(ability_id, 8.0))
	seal.mesh = disk
	seal.position = Vector3(0, 2.1, -1.9)
	seal.material_override = etching
	seal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(seal)

	var glow_mat := StandardMaterial3D.new()
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.albedo_color = relic_color

	var rune_mat := StandardMaterial3D.new()
	rune_mat.albedo_color = norm_col.darkened(0.35)
	rune_mat.emission_enabled = true
	rune_mat.emission = norm_col
	rune_mat.emission_energy_multiplier = 1.15
	rune_mat.roughness = 0.25

	var gold_mat := StandardMaterial3D.new()
	gold_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gold_mat.albedo_color = Color(1.42, 1.18, 0.62)

	# 1. Two-tiered hewn stone altar dais (replaces raw BoxMesh).
	var base_low := MeshInstance3D.new()
	base_low.mesh = FX.faceted_slab(Vector3(3.6, 0.34, 2.3), 301, 0.07)
	base_low.material_override = ROCK_MAT
	base_low.position = Vector3(0.0, 0.14, -0.15)
	base_low.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(base_low)

	var base_high := MeshInstance3D.new()
	base_high.mesh = FX.faceted_slab(Vector3(2.5, 0.32, 1.7), 307, 0.06)
	base_high.material_override = ROCK_MAT
	base_high.position = Vector3(0.0, 0.38, -0.22)
	base_high.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(base_high)

	# 2. Pair of sculpted inward-curving ancient stone monolith horns forming a crescent sanctuary arch!
	var horn_l := MeshInstance3D.new()
	horn_l.mesh = _make_monolith_horn(-1.0)
	horn_l.material_override = ROCK_MAT
	horn_l.position = Vector3(0.0, 0.32, -0.42)
	horn_l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(horn_l)

	var horn_r := MeshInstance3D.new()
	horn_r.mesh = _make_monolith_horn(1.0)
	horn_r.material_override = ROCK_MAT
	horn_r.position = Vector3(0.0, 0.32, -0.42)
	horn_r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(horn_r)

	# 3. Glowing carved rune inlays & small flanking crystals along the monolith arch.
	for side in [-1.0, 1.0]:
		for k in 4:
			var frac := 0.18 + float(k) * 0.21
			var p := _horn_curve(side, frac) + Vector3(0.0, 0.32, -0.14)
			var rune := MeshInstance3D.new()
			var rbox := SphereMesh.new()
			rbox.radius = 0.055
			rbox.height = 0.22
			rbox.radial_segments = 6
			rbox.rings = 3
			rune.mesh = rbox
			rune.material_override = rune_mat
			rune.position = p
			rune.rotation.z = side * frac * 0.65
			rune.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(rune)

		var shard := MeshInstance3D.new()
		shard.mesh = FX.crystal_prism(0.14, 0.68)
		shard.material_override = FX.crystal_material(relic_color, 0.72, 0.90)
		shard.position = Vector3(side * 1.48, 0.28, -0.30)
		shard.rotation.z = -side * 0.28
		shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(shard)

	# 4. Soft radial glowing aura behind the floating relic core.
	var halo_mat := ShaderMaterial.new()
	halo_mat.shader = MOTE_SHADER
	halo_mat.set_shader_parameter("tint", Color(norm_col.r * 1.2, norm_col.g * 1.2, norm_col.b * 1.2, 0.62))
	halo_mat.set_shader_parameter("core_sharpness", 2.8)
	halo_mat.set_shader_parameter("halo_strength", 0.95)
	var hquad := QuadMesh.new()
	hquad.size = Vector2(2.3, 2.3)
	_halo = MeshInstance3D.new()
	_halo.mesh = hquad
	_halo.material_override = halo_mat
	_halo.position = Vector3(0.0, 1.92, -0.32)
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_halo)

	# 5. Orbiting sacred rings + faceted floating relic crystal core.
	var tor1 := TorusMesh.new()
	tor1.inner_radius = 0.72
	tor1.outer_radius = 0.78
	tor1.rings = 28
	tor1.ring_segments = 8
	_ring_outer = MeshInstance3D.new()
	_ring_outer.mesh = tor1
	_ring_outer.material_override = glow_mat
	_ring_outer.position = Vector3(0.0, 1.92, -0.25)
	_ring_outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring_outer)

	var tor2 := TorusMesh.new()
	tor2.inner_radius = 0.44
	tor2.outer_radius = 0.49
	tor2.rings = 24
	tor2.ring_segments = 8
	_ring_inner = MeshInstance3D.new()
	_ring_inner.mesh = tor2
	_ring_inner.material_override = gold_mat
	_ring_inner.position = Vector3(0.0, 1.92, -0.25)
	_ring_inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring_inner)

	_orb = MeshInstance3D.new()
	_orb.mesh = _make_relic_gem()
	_orb.material_override = glow_mat
	_orb.position = Vector3(0.0, 1.92, -0.25)
	_orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_orb)

	# 6. Rising sacred spirit motes around the altar.
	if not Engine.is_editor_hint():
		_motes = CPUParticles3D.new()
		var pquad := QuadMesh.new()
		pquad.size = Vector2(0.18, 0.18)
		_motes.mesh = pquad
		var pmat := ShaderMaterial.new()
		pmat.shader = MOTE_SHADER
		pmat.set_shader_parameter("tint", Color(norm_col.r * 1.4, norm_col.g * 1.4, norm_col.b * 1.4, 0.85))
		_motes.material_override = pmat
		_motes.amount = 16
		_motes.lifetime = 3.2
		_motes.preprocess = 3.2
		_motes.position = Vector3(0.0, 1.5, -0.1)
		_motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_motes.emission_box_extents = Vector3(1.1, 0.9, 0.6)
		_motes.direction = Vector3.UP
		_motes.spread = 25.0
		_motes.gravity = Vector3(0.0, 0.35, 0.0)
		_motes.initial_velocity_min = 0.12
		_motes.initial_velocity_max = 0.38
		_motes.scale_amount_min = 0.45
		_motes.scale_amount_max = 1.15
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
		ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		_motes.color_ramp = ramp
		add_child(_motes)

	_light = OmniLight3D.new()
	_light.light_color = norm_col
	_light.light_energy = 3.6
	_light.omni_range = 12.5
	_light.omni_attenuation = 1.28
	_light.position = Vector3(0.0, 1.92, 0.85)
	add_child(_light)


func _horn_curve(side: float, t: float) -> Vector3:
	# Sweeps outward from stone dais then arcs gracefully inward toward a gothic crown!
	var x := side * (1.28 + 0.32 * sin(t * PI * 0.82) - 1.22 * pow(t, 2.05))
	var y := t * 3.35
	return Vector3(x, y, 0.0)


func _make_monolith_horn(side: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 14
	var sides := 7
	for i in segs:
		var t0 := float(i) / float(segs)
		var t1 := float(i + 1) / float(segs)
		var c0 := _horn_curve(side, t0)
		var c1 := _horn_curve(side, t1)
		var tang := (c1 - c0).normalized()
		var nrm := Vector3(-tang.y, tang.x, 0.0).normalized()
		var r0 := lerpf(0.40, 0.07, pow(t0, 0.88))
		var r1 := lerpf(0.40, 0.07, pow(t1, 0.88))
		for k in sides:
			var a0 := TAU * float(k) / float(sides)
			var a1 := TAU * float(k + 1) / float(sides)
			var ch0 := 1.0 + 0.14 * cos(a0 * 3.0 + t0 * 5.0)
			var ch1 := 1.0 + 0.14 * cos(a1 * 3.0 + t0 * 5.0)
			var ch2 := 1.0 + 0.14 * cos(a0 * 3.0 + t1 * 5.0)
			var ch3 := 1.0 + 0.14 * cos(a1 * 3.0 + t1 * 5.0)
			var v00 := c0 + nrm * (cos(a0) * r0 * ch0) + Vector3.BACK * (sin(a0) * r0 * 0.85)
			var v01 := c0 + nrm * (cos(a1) * r0 * ch1) + Vector3.BACK * (sin(a1) * r0 * 0.85)
			var v10 := c1 + nrm * (cos(a0) * r1 * ch2) + Vector3.BACK * (sin(a0) * r1 * 0.85)
			var v11 := c1 + nrm * (cos(a1) * r1 * ch3) + Vector3.BACK * (sin(a1) * r1 * 0.85)
			st.add_vertex(v00); st.add_vertex(v10); st.add_vertex(v11)
			st.add_vertex(v00); st.add_vertex(v11); st.add_vertex(v01)
	# Pointed apex cap.
	var tip_base := _horn_curve(side, 1.0)
	var tip_top := tip_base + Vector3(-side * 0.10, 0.14, 0.0)
	for k in sides:
		var a0 := TAU * float(k) / float(sides)
		var a1 := TAU * float(k + 1) / float(sides)
		var v0 := tip_base + Vector3(cos(a0) * 0.07, 0.0, sin(a0) * 0.06)
		var v1 := tip_base + Vector3(cos(a1) * 0.07, 0.0, sin(a1) * 0.06)
		st.add_vertex(v0); st.add_vertex(tip_top); st.add_vertex(v1)
	st.generate_normals()
	return st.commit()


func _make_relic_gem() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var sides := 6
	var r := 0.25
	var top := Vector3(0.0, 0.38, 0.0)
	var bot := Vector3(0.0, -0.38, 0.0)
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var m0 := Vector3(cos(a0) * r, 0.0, sin(a0) * r)
		var m1 := Vector3(cos(a1) * r, 0.0, sin(a1) * r)
		st.add_vertex(m0); st.add_vertex(top); st.add_vertex(m1)
		st.add_vertex(m1); st.add_vertex(bot); st.add_vertex(m0)
	st.generate_normals()
	return st.commit()


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_t += delta
	if _ring_outer:
		_ring_outer.rotation = Vector3(PI * 0.5 + sin(_t * 0.8) * 0.25, _t * 0.9, 0.0)
	if _ring_inner:
		_ring_inner.rotation = Vector3(_t * 1.4, -_t * 1.2, 0.5)
	if _orb and not _claimed:
		_orb.position.y = 1.92 + sin(_t * 2.8) * 0.14
		_orb.rotation.y = _t * 1.35
	if _halo and not _claimed:
		_halo.position.y = 1.92 + sin(_t * 2.8) * 0.14
		var s := 0.94 + 0.08 * sin(_t * 3.2)
		_halo.scale = Vector3.ONE * s

	if _claimed:
		return

	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player:
		var d := global_position.distance_to(player.global_position)
		if d < 1.85:
			_claim(player)


func _claim(player: Node3D) -> void:
	_claimed = true
	if _orb:
		_orb.visible = false
	if _ring_inner:
		_ring_inner.visible = false
	if _halo:
		_halo.visible = false
	if _motes:
		_motes.emitting = false
	if _light:
		_light.light_energy = 1.35
	if player.has_method("unlock_ability"):
		player.unlock_ability(ability_id)
	if has_node("/root/SFX"):
		get_node("/root/SFX").play("goal", -1.5, 1.0)
	FX.burst_3d(get_parent(), global_position + Vector3(0.0, 1.92, 0.0),
		relic_color, 32, Vector2(3.0, 9.5), Vector3.UP, 160.0, -7.0,
		Vector2(0.5, 1.2), 1.1, true)
	unlocked.emit(ability_id, title, subtitle)

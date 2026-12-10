@tool
class_name LeylineHeart
extends Node3D
## The Heart of the Leyline (地脈之心) suspended at the deepest sanctum of〈虛空聖堂〉.
## Stepping before the crystalline heart and pressing W / ↑ resonates the slime's light
## with the ancient leyline, triggering either:
##   - Normal Ending〈微光長存〉(partial echo orbs)
##   - True Ending  〈群星重燃〉(all echo orbs collected!)
## Post-ending exploration continues seamlessly without locking the save.

signal resonated

const ROCK_MAT := preload("res://materials/rock_material.tres")
const MOTE_SHADER := preload("res://shaders/soft_mote.gdshader")

var _heart: MeshInstance3D
var _ring_a: MeshInstance3D
var _ring_b: MeshInstance3D
var _ring_c: MeshInstance3D
var _halo: MeshInstance3D
var _light: OmniLight3D
var _canvas: CanvasLayer
var _prompt: Label
var _t := 0.0
var _flare := 0.0
var _cooldown := 0.0
var _awakened := false


func _ready() -> void:
	add_to_group("leyline_heart")
	_build()


func set_awakened_visual(full_true_ending: bool) -> void:
	_awakened = true
	_cooldown = 2.5
	_flare = 1.6 if full_true_ending else 1.0
	if _light:
		_light.light_color = Color(0.95, 0.98, 0.78) if full_true_ending else Color(0.55, 0.96, 1.0)


func _build() -> void:
	for c in get_children():
		c.queue_free()

	# 1. Ancient cradling stone ribs curving up around the suspended Leyline Heart (z < -0.9, no collision).
	for side in [-1.0, 1.0]:
		var rib := MeshInstance3D.new()
		rib.mesh = _make_cradle_rib(side)
		rib.material_override = ROCK_MAT
		rib.position = Vector3(0.0, 0.1, -1.15)
		rib.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(rib)

	# 2. Radiant multi-faceted Leyline Heart prism + inner starlight core.
	var heart_mat := StandardMaterial3D.new()
	heart_mat.albedo_color = Color(0.16, 0.58, 0.68, 0.88)
	heart_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	heart_mat.emission_enabled = true
	heart_mat.emission = Color(0.45, 1.25, 1.38)
	heart_mat.emission_energy_multiplier = 1.15
	heart_mat.roughness = 0.05
	heart_mat.metallic = 0.25
	heart_mat.rim_enabled = true
	heart_mat.rim = 0.9

	_heart = MeshInstance3D.new()
	_heart.mesh = _make_heart_crystal()
	_heart.material_override = heart_mat
	_heart.position = Vector3(0.0, 2.55, -0.85)
	_heart.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_heart)

	# 3. Three interlocking celestial astrolabe rings (cyan, emerald, warm gold).
	var cols := [
		Color(0.48, 1.28, 1.45),
		Color(0.42, 1.35, 0.78),
		Color(1.45, 1.20, 0.58),
	]
	var radii := [1.18, 0.92, 0.68]
	var rings_out: Array[MeshInstance3D] = []
	for i in 3:
		var rmat := StandardMaterial3D.new()
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rmat.albedo_color = cols[i]
		var tor := TorusMesh.new()
		tor.inner_radius = radii[i] - 0.035
		tor.outer_radius = radii[i] + 0.035
		tor.rings = 32
		tor.ring_segments = 8
		var rm := MeshInstance3D.new()
		rm.mesh = tor
		rm.material_override = rmat
		rm.position = Vector3(0.0, 2.55, -0.85)
		rm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(rm)
		rings_out.append(rm)
	_ring_a = rings_out[0]
	_ring_b = rings_out[1]
	_ring_c = rings_out[2]

	# 4. Grand soft radial starlight halo + rising leyline stardust particles.
	var hmat := ShaderMaterial.new()
	hmat.shader = MOTE_SHADER
	hmat.set_shader_parameter("tint", Color(0.52, 1.28, 1.35, 0.68))
	hmat.set_shader_parameter("core_sharpness", 2.4)
	hmat.set_shader_parameter("halo_strength", 0.95)
	var hquad := QuadMesh.new()
	hquad.size = Vector2(3.8, 3.8)
	_halo = MeshInstance3D.new()
	_halo.mesh = hquad
	_halo.material_override = hmat
	_halo.position = Vector3(0.0, 2.55, -1.05)
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_halo)

	if not Engine.is_editor_hint():
		var dust := CPUParticles3D.new()
		var pquad := QuadMesh.new()
		pquad.size = Vector2(0.22, 0.22)
		dust.mesh = pquad
		var pmat := ShaderMaterial.new()
		pmat.shader = MOTE_SHADER
		pmat.set_shader_parameter("tint", Color(0.68, 1.38, 1.25, 0.85))
		dust.material_override = pmat
		dust.amount = 26
		dust.lifetime = 3.8
		dust.preprocess = 3.8
		dust.position = Vector3(0.0, 2.3, -0.7)
		dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		dust.emission_sphere_radius = 1.45
		dust.direction = Vector3.UP
		dust.spread = 45.0
		dust.gravity = Vector3(0.0, 0.35, 0.0)
		dust.initial_velocity_min = 0.1
		dust.initial_velocity_max = 0.45
		dust.scale_amount_min = 0.45
		dust.scale_amount_max = 1.25
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
		ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		dust.color_ramp = ramp
		add_child(dust)

	_light = OmniLight3D.new()
	_light.light_color = Color(0.52, 0.96, 1.0)
	_light.light_energy = 3.8
	_light.omni_range = 15.0
	_light.omni_attenuation = 1.25
	_light.position = Vector3(0.0, 2.55, 0.9)
	add_child(_light)

	if not Engine.is_editor_hint():
		_canvas = CanvasLayer.new()
		_canvas.layer = 8
		add_child(_canvas)
		_prompt = Label.new()
		_prompt.text = "按 W / ↑ 與「地脈之心」共鳴"
		_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_prompt.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		_prompt.size = Vector2(360.0, 48.0)
		_prompt.add_theme_font_size_override("font_size", 19)
		_prompt.add_theme_color_override("font_color", Color(0.92, 0.99, 1.0, 1.0))
		_prompt.add_theme_color_override("font_outline_color", Color(0.02, 0.08, 0.14, 0.92))
		_prompt.add_theme_constant_override("outline_size", 7)
		_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_prompt.modulate.a = 0.0
		_prompt.visible = false
		_canvas.add_child(_prompt)


func _make_cradle_rib(side: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 14
	var sides := 7
	for i in segs:
		var t0 := float(i) / float(segs)
		var t1 := float(i + 1) / float(segs)
		var c0 := Vector3(side * (1.55 + 0.55 * sin(t0 * PI) - 0.95 * t0 * t0), t0 * 4.1, 0.0)
		var c1 := Vector3(side * (1.55 + 0.55 * sin(t1 * PI) - 0.95 * t1 * t1), t1 * 4.1, 0.0)
		var tang := (c1 - c0).normalized()
		var nrm := Vector3(-tang.y, tang.x, 0.0).normalized()
		var r0 := lerpf(0.38, 0.08, pow(t0, 0.85))
		var r1 := lerpf(0.38, 0.08, pow(t1, 0.85))
		for k in sides:
			var a0 := TAU * float(k) / float(sides)
			var a1 := TAU * float(k + 1) / float(sides)
			var v00 := c0 + nrm * (cos(a0) * r0) + Vector3.BACK * (sin(a0) * r0 * 0.8)
			var v01 := c0 + nrm * (cos(a1) * r0) + Vector3.BACK * (sin(a1) * r0 * 0.8)
			var v10 := c1 + nrm * (cos(a0) * r1) + Vector3.BACK * (sin(a0) * r1 * 0.8)
			var v11 := c1 + nrm * (cos(a1) * r1) + Vector3.BACK * (sin(a1) * r1 * 0.8)
			st.add_vertex(v00); st.add_vertex(v10); st.add_vertex(v11)
			st.add_vertex(v00); st.add_vertex(v11); st.add_vertex(v01)
	st.generate_normals()
	return st.commit()


func _make_heart_crystal() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var sides := 8
	var r := 0.44
	var waist := 0.16
	var top := Vector3(0.0, 0.72, 0.0)
	var bot := Vector3(0.0, -0.72, 0.0)
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var u0 := Vector3(cos(a0) * r, waist, sin(a0) * r)
		var u1 := Vector3(cos(a1) * r, waist, sin(a1) * r)
		var l0 := Vector3(cos(a0) * r * 0.88, -waist, sin(a0) * r * 0.88)
		var l1 := Vector3(cos(a1) * r * 0.88, -waist, sin(a1) * r * 0.88)
		st.add_vertex(u0); st.add_vertex(top); st.add_vertex(u1)
		st.add_vertex(l0); st.add_vertex(u0); st.add_vertex(u1)
		st.add_vertex(l0); st.add_vertex(u1); st.add_vertex(l1)
		st.add_vertex(l1); st.add_vertex(bot); st.add_vertex(l0)
	st.generate_normals()
	return st.commit()


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_t += delta
	_cooldown = maxf(_cooldown - delta, 0.0)
	_flare = maxf(_flare - delta * 0.9, 0.0)

	var bob := sin(_t * 2.1) * 0.16
	if _heart:
		_heart.position.y = 2.55 + bob
		_heart.rotation.y = _t * 0.95
	if _ring_a:
		_ring_a.position.y = 2.55 + bob
		_ring_a.rotation = Vector3(0.65, _t * 0.72, _t * 0.25)
	if _ring_b:
		_ring_b.position.y = 2.55 + bob
		_ring_b.rotation = Vector3(-0.55, -_t * 1.05, 0.4)
	if _ring_c:
		_ring_c.position.y = 2.55 + bob
		_ring_c.rotation = Vector3(_t * 1.35, 0.35, -_t * 0.85)
	if _halo:
		_halo.position.y = 2.55 + bob
		_halo.scale = Vector3.ONE * (0.96 + 0.08 * sin(_t * 2.6) + _flare * 0.45)
	if _light:
		var base_e := 4.8 if _awakened else 3.8
		_light.light_energy = (base_e + _flare * 5.0) * (0.92 + 0.08 * sin(_t * 3.4))

	var player := get_tree().get_first_node_in_group("player") as CharacterBody3D
	var near := false
	if player:
		near = global_position.distance_to(player.global_position) < 2.8
		if near and _cooldown <= 0.0 and Input.is_action_just_pressed("move_up"):
			_trigger_resonance()

	if _prompt:
		var map_node := get_tree().root.find_child("WorldMap", true, false) as Control
		var map_open := map_node != null and map_node.visible
		var target_a := 0.96 if (near and _cooldown <= 0.0 and not map_open and not get_tree().paused) else 0.0
		var next_a := lerpf(_prompt.modulate.a, target_a, 1.0 - exp(-10.0 * delta))
		_prompt.modulate.a = next_a
		var cam := get_viewport().get_camera_3d()
		var anchor := global_position + Vector3(0.0, 4.1, 0.0)
		if cam and next_a > 0.02 and not cam.is_position_behind(anchor):
			var sp := cam.unproject_position(anchor)
			_prompt.position = sp - Vector2(_prompt.size.x * 0.5, _prompt.size.y)
			_prompt.visible = true
		else:
			_prompt.visible = false


func _trigger_resonance() -> void:
	_cooldown = 2.5
	_awakened = true
	_flare = 1.6
	if has_node("/root/SFX"):
		get_node("/root/SFX").play("goal", 0.0, 0.95)
	FX.burst_3d(get_parent(), global_position + Vector3(0.0, 2.55, 0.0),
		Color(0.58, 1.45, 1.35, 0.98), 42, Vector2(3.5, 12.0), Vector3.UP, 180.0, -5.0,
		Vector2(0.55, 1.35), 1.35, true)
	FX.burst_3d(get_parent(), global_position + Vector3(0.0, 2.55, 0.0),
		Color(1.45, 1.25, 0.62, 0.95), 24, Vector2(2.5, 9.0), Vector3.UP, 180.0, -3.5,
		Vector2(0.45, 1.15), 1.2, true)
	resonated.emit()

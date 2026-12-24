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

const MOTE_SHADER := preload("res://shaders/soft_mote.gdshader")

var _heart: MeshInstance3D
var _ring_a: MeshInstance3D
var _ring_b: MeshInstance3D
var _ring_c: MeshInstance3D
var _halo: MeshInstance3D
var _light: OmniLight3D
var _prompt: KeySign
var _t := 0.0
var _flare := 0.0
var _cooldown := 0.0
var _awakened := false
## Dim until set_awakened_visual (the last stage).
var asleep := false
## Whether the slime can make it resonate.
var answers := true


func _ready() -> void:
	add_to_group("leyline_heart")
	_build()


func set_awakened_visual(full_true_ending: bool) -> void:
	_awakened = true
	asleep = false
	_cooldown = 2.5
	if is_inside_tree() and not Engine.is_editor_hint():
		LightWave.send(self, global_position + Vector3(0.0, 2.6, 0.0), 1.4, 46.0, 4.5)
	_flare = 1.6 if full_true_ending else 1.0
	if _light:
		_light.light_color = Color(0.95, 0.98, 0.78) if full_true_ending else Color(0.55, 0.96, 1.0)


func _build() -> void:
	for c in get_children():
		c.queue_free()

	# 1. Ancient cradling stone ribs curving up around the suspended Leyline Heart (z < -0.9, no collision).
	var bark := Sculpt.bark({"moss": 0.6})
	for side in [-1.0, 1.0]:
		var rib := MeshInstance3D.new()
		rib.mesh = _make_cradle_rib(side)
		rib.material_override = bark
		rib.position = Vector3(0.0, 0.1, -1.15)
		rib.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(rib)

	# 2. Radiant multi-faceted Leyline Heart prism + inner starlight core.
	var heart_mat := Sculpt.facet(Color(0.40, 1.25, 1.35), 0.72, -0.72)
	_heart = MeshInstance3D.new()
	_heart.mesh = _make_heart_crystal()
	_heart.material_override = heart_mat
	_heart.position = Vector3(0.0, 2.55, -0.85)
	_heart.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_heart)

	Sculpt.halo(_heart, Vector3.ZERO, 1.5, Color(0.40, 0.95, 0.95, 0.20))
	# 3. Three interlocking celestial astrolabe rings (cyan, emerald, warm gold).
	var cols := [
		Color(0.48, 1.28, 1.45),
		Color(0.42, 1.35, 0.78),
		Color(1.45, 1.20, 0.58),
	]
	var radii := [1.18, 0.92, 0.68]
	var rings_out: Array[MeshInstance3D] = []
	for i in 3:
		var c: Color = cols[i]
		var rmat := Sculpt.lit(c * 0.26, 0.40, 0.45, 0.35)
		var tor := Sculpt.wreath(radii[i], 0.024, i + 3)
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
	hmat.set_shader_parameter("tint", Color(0.32, 0.80, 0.90, 0.20))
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
		_prompt = KeySign.new()
		_prompt.tokens = ["up"]
		_prompt.position = Vector3(0.0, 4.1, 0.0)
		add_child(_prompt)


## An old root that rose beside the heart and bent over it, curled up at its end.
func _make_cradle_rib(side: float) -> ArrayMesh:
	var pts: Array[Vector3] = [Vector3(side * 2.1, -0.5, 0.0)]
	for i in 8:
		var t := i / 7.4
		pts.append(Vector3(side * (1.55 + 0.55 * sin(t * PI) - 0.95 * t * t), t * 4.1, 0.10 * sin(i * 1.7)))
	var tip := pts[-1]
	for k in 7:
		var a := (0.30 + k * 0.85) * side
		tip += Vector3(sin(a) * -0.05, cos(a), 0.0).normalized() * (0.32 - k * 0.034)
		pts.append(tip)
	var radii: Array[float] = [0.44, 0.36, 0.30, 0.25, 0.19, 0.13, 0.07, 0.03]
	return Sculpt.tube(pts, radii, 21 if side > 0.0 else 22, 10, 0.13)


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
		_halo.scale = Vector3.ONE * (0.96 + 0.08 * sin(_t * 2.6) + _flare * 0.45) * (0.45 if asleep else 1.0)
	if _light:
		var base_e := 3.2 if _awakened else 2.4
		_light.light_energy = (base_e + _flare * 5.0) * (0.92 + 0.08 * sin(_t * 3.4)) * (0.2 if asleep else 1.0)

	var player := get_tree().get_first_node_in_group("player") as CharacterBody3D
	var near := false
	if player and answers:
		near = global_position.distance_to(player.global_position) < 2.8
		if near and _cooldown <= 0.0 and Input.is_action_just_pressed("move_up"):
			_trigger_resonance()

	if _prompt:
		_prompt.shown = near and _cooldown <= 0.0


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

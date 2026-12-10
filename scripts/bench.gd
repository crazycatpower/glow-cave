@tool
class_name RestBench
extends Node3D
## Bioluminescent Sanctuary Spring (癒光靈泉) nestled in a mossy stone grotto.
## Step into the shallow glowing mineral pool and press W / Up to soak, heal all
## goo (health), save world progress, and set the respawn point.

signal rested(bench: RestBench)

const ROCK_MAT := preload("res://materials/rock_material.tres")
const WATER_SHADER := preload("res://shaders/water_3d.gdshader")
const MOTE_SHADER := preload("res://shaders/soft_mote.gdshader")

@export var bench_id := "bench_crossroads"
@export var bench_name := "幽光入口"

var _light: OmniLight3D
var _water: MeshInstance3D
var _aura: MeshInstance3D
var _prompt: Label3D
var _bubbles: Array[MeshInstance3D] = []
var _bubble_phases: Array[float] = []
var _t := 0.0
var _player_near := false
var _cooldown := 0.0
var _soak_glow := 0.0


func _ready() -> void:
	add_to_group("rest_bench")
	_build()


func _build() -> void:
	for c in get_children():
		c.queue_free()
	_bubbles.clear()
	_bubble_phases.clear()

	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.12, 0.25, 0.28)
	rim_mat.emission_enabled = true
	rim_mat.emission = Color(0.24, 0.72, 0.68)
	rim_mat.emission_energy_multiplier = 0.26
	rim_mat.roughness = 0.68

	var bud_mat := StandardMaterial3D.new()
	bud_mat.albedo_color = Color(0.82, 0.74, 0.40)
	bud_mat.emission_enabled = true
	bud_mat.emission = Color(1.18, 0.92, 0.46)
	bud_mat.emission_energy_multiplier = 0.95
	bud_mat.roughness = 0.3

	# 1. Natural sculpted rock hollow + exact gentle sloped-rim collision.
	var base := MeshInstance3D.new()
	base.mesh = FX.faceted_slab(Vector3(3.6, 0.36, 2.9), 77, 0.08)
	base.material_override = ROCK_MAT
	base.position = Vector3(0.0, 0.1, -0.15)
	add_child(base)

	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	col.shape = _build_basin_collision()
	body.add_child(col)
	add_child(body)

	# 2. Iconic cradling sanctuary standing stones & glowing lotus-buds BEHIND the play line
	#    (z = -1.0..-1.65, zero collision!) so from side-on the spring reads immediately as a warm haven!
	var rng := RandomNumberGenerator.new()
	rng.seed = bench_id.hash()
	var stele_specs := [
		{"pos": Vector3(-1.18, 0.68, -1.15), "sz": Vector3(0.75, 1.55, 0.65), "rot": -0.16, "seed": 41},
		{"pos": Vector3(0.08, 0.92, -1.42), "sz": Vector3(0.95, 2.05, 0.72), "rot": 0.05, "seed": 53},
		{"pos": Vector3(1.22, 0.62, -1.12), "sz": Vector3(0.72, 1.42, 0.62), "rot": 0.18, "seed": 67},
	]
	for sp in stele_specs:
		var st_mesh := MeshInstance3D.new()
		st_mesh.mesh = FX.faceted_slab(sp.sz, sp.seed, 0.09)
		st_mesh.material_override = ROCK_MAT
		st_mesh.position = sp.pos
		st_mesh.rotation.z = sp.rot
		st_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(st_mesh)

	# Warm glowing jade-gold crystal/mineral veins nestled on the sanctuary backdrop stones.
	var vein_mat := FX.crystal_material(Color(0.65, 1.35, 0.85), 0.85, 0.92)
	for vspec in [
		Vector3(-0.92, 0.25, -0.95),
		Vector3(0.42, 0.30, -1.10),
		Vector3(0.98, 0.22, -0.92),
	]:
		var cr := MeshInstance3D.new()
		cr.mesh = FX.crystal_prism(rng.randf_range(0.10, 0.16), rng.randf_range(0.45, 0.85))
		cr.material_override = vein_mat
		cr.position = vspec
		cr.rotation = Vector3(rng.randf_range(-0.18, 0.18), rng.randf_range(0, TAU), rng.randf_range(-0.28, 0.28))
		cr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(cr)

	# 3. Ring of mossy pebbles cupping the spring.
	var pebble := SphereMesh.new()
	pebble.radius = 0.5
	pebble.height = 1.0
	pebble.radial_segments = 10
	pebble.rings = 6
	for i in 12:
		var a := TAU * float(i) / 12.0 + rng.randf_range(-0.10, 0.10)
		var st := MeshInstance3D.new()
		st.mesh = pebble
		st.material_override = rim_mat
		var w := rng.randf_range(0.36, 0.58)
		st.scale = Vector3(w * 1.32, rng.randf_range(0.24, 0.38), w)
		st.position = Vector3(cos(a) * 1.32, 0.21, sin(a) * 1.05 - 0.15)
		st.rotation.y = -a
		st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(st)

	# 4. Shimmering caustic warm-jade healing spring surface inside the basin!
	var water_mat := ShaderMaterial.new()
	water_mat.shader = WATER_SHADER
	water_mat.set_shader_parameter("shallow_color", Color(0.36, 0.92, 0.74, 0.88))
	water_mat.set_shader_parameter("deep_color", Color(0.08, 0.38, 0.34, 0.94))
	water_mat.set_shader_parameter("glow_color", Color(0.62, 1.38, 0.95))
	_water = MeshInstance3D.new()
	var wplane := PlaneMesh.new()
	wplane.size = Vector2(2.65, 2.15)
	wplane.subdivide_width = 18
	wplane.subdivide_depth = 14
	_water.mesh = wplane
	_water.material_override = water_mat
	_water.position = Vector3(0.0, 0.25, -0.15)
	_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_water)

	# Soft warm golden-emerald sanctuary mist aura hovering above the pool.
	var aura_mat := ShaderMaterial.new()
	aura_mat.shader = MOTE_SHADER
	aura_mat.set_shader_parameter("tint", Color(0.62, 1.18, 0.85, 0.13))
	aura_mat.set_shader_parameter("core_sharpness", 2.2)
	aura_mat.set_shader_parameter("halo_strength", 0.65)
	var aquad := QuadMesh.new()
	aquad.size = Vector2(3.4, 2.4)
	_aura = MeshInstance3D.new()
	_aura.mesh = aquad
	_aura.material_override = aura_mat
	_aura.position = Vector3(0.0, 1.05, -0.55)
	_aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_aura)

	# Tiny warm glowing mineral buds nestled on the basin rim.
	var bud_mesh := SphereMesh.new()
	bud_mesh.radius = 0.12
	bud_mesh.height = 0.26
	bud_mesh.radial_segments = 8
	bud_mesh.rings = 5
	for off in [Vector3(-1.26, 0.30, -0.35), Vector3(1.24, 0.29, -0.45), Vector3(-0.98, 0.32, -0.85), Vector3(0.85, 0.31, -0.92)]:
		var b := MeshInstance3D.new()
		b.mesh = bud_mesh
		b.material_override = bud_mat
		b.position = off
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(b)

	# Gentle rising soft-halo healing bubbles.
	var bub_quad := QuadMesh.new()
	bub_quad.size = Vector2(0.24, 0.24)
	var bub_mat := ShaderMaterial.new()
	bub_mat.shader = MOTE_SHADER
	bub_mat.set_shader_parameter("tint", Color(0.82, 1.42, 0.98, 0.82))
	bub_mat.set_shader_parameter("core_sharpness", 4.8)
	bub_mat.set_shader_parameter("halo_strength", 0.75)
	for i in 7:
		var bm := MeshInstance3D.new()
		bm.mesh = bub_quad
		bm.material_override = bub_mat
		bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bm.position = Vector3(rng.randf_range(-0.85, 0.85), 0.35, rng.randf_range(-0.65, 0.25))
		add_child(bm)
		_bubbles.append(bm)
		_bubble_phases.append(float(i) / 7.0)

	# Warm sanctuary OmniLight3D rising from the spring.
	_light = OmniLight3D.new()
	_light.light_color = Color(0.80, 0.98, 0.74)
	_light.light_energy = 1.95
	_light.omni_range = 10.0
	_light.omni_attenuation = 1.4
	_light.position = Vector3(0.0, 1.4, 0.65)
	add_child(_light)

	_prompt = Label3D.new()
	_prompt.text = "按 W / ↑ 浸泡靈泉存檔"
	_prompt.font_size = 32
	_prompt.pixel_size = 0.0075
	_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	_prompt.modulate = Color(0.88, 1.0, 0.88, 0.0)
	_prompt.outline_modulate = Color(0.03, 0.12, 0.10, 0.0)
	_prompt.visible = false
	_prompt.position = Vector3(0.0, 2.25, 0.25)
	add_child(_prompt)


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_t += delta
	_cooldown = maxf(_cooldown - delta, 0.0)
	_soak_glow = maxf(_soak_glow - delta * 1.8, 0.0)

	if _water:
		_water.position.y = 0.25 + sin(_t * 2.2) * 0.012
	if _aura:
		_aura.scale = Vector3.ONE * (0.95 + 0.08 * sin(_t * 1.8) + _soak_glow * 0.35)
	if _light:
		_light.light_energy = (1.95 + _soak_glow * 2.4) * (0.93 + 0.07 * sin(_t * 4.2))

	# Animate rising healing bubbles above the spring.
	for i in _bubbles.size():
		_bubble_phases[i] = fmod(_bubble_phases[i] + delta * 0.36, 1.0)
		var u := _bubble_phases[i]
		var bm := _bubbles[i]
		bm.position.y = 0.32 + u * 1.75
		bm.position.x += sin(_t * 2.4 + float(i) * 1.7) * delta * 0.14
		var s := sin(u * PI)
		bm.scale = Vector3.ONE * (0.35 + 0.85 * s)

	var player := get_tree().get_first_node_in_group("player") as CharacterBody3D
	_player_near = false
	if player and player.is_on_floor():
		var d := global_position.distance_to(player.global_position)
		if d < 1.95:
			_player_near = true
			if _cooldown <= 0.0 and Input.is_action_just_pressed("move_up"):
				_trigger_rest(player)

	if _prompt:
		var target_a := 0.95 if _player_near else 0.0
		var next_a := lerpf(_prompt.modulate.a, target_a, 1.0 - exp(-10.0 * delta))
		_prompt.modulate.a = next_a
		_prompt.outline_modulate.a = next_a * 0.85
		_prompt.visible = next_a > 0.02


func _trigger_rest(player: Node3D) -> void:
	_cooldown = 0.8
	_soak_glow = 1.0
	if player.has_method("rest_at_bench"):
		player.rest_at_bench(global_position + Vector3(0.0, 0.16, 0.0))
	if has_node("/root/SFX"):
		get_node("/root/SFX").play("checkpoint", -2.0, 1.05)
	FX.burst_3d(get_parent(), global_position + Vector3(0.0, 0.55, 0.0),
		Color(0.75, 1.35, 0.95, 0.95), 24, Vector2(1.8, 5.4), Vector3.UP, 110.0, -5.0,
		Vector2(0.4, 0.95), 0.95, true)
	rested.emit(self)


## Gentle sloped-rim shallow basin collision profile along the XY play line.
func _build_basin_collision() -> ConcavePolygonShape3D:
	var profile := [
		Vector2(-1.78, 0.0),
		Vector2(-1.35, 0.25),
		Vector2(-1.05, 0.25),
		Vector2(-0.85, 0.11),
		Vector2(0.85, 0.11),
		Vector2(1.05, 0.25),
		Vector2(1.35, 0.25),
		Vector2(1.78, 0.0),
	]
	var faces := PackedVector3Array()
	var z_half := 1.4
	for i in profile.size() - 1:
		var a: Vector2 = profile[i]
		var b: Vector2 = profile[i + 1]
		var a0 := Vector3(a.x, a.y, -z_half)
		var a1 := Vector3(a.x, a.y, z_half)
		var b0 := Vector3(b.x, b.y, -z_half)
		var b1 := Vector3(b.x, b.y, z_half)
		faces.append(a0); faces.append(b0); faces.append(b1)
		faces.append(a0); faces.append(b1); faces.append(a1)
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	return shape

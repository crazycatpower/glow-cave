@tool
class_name DashCrystal
extends Node3D
## Floating emerald-cyan anchor crystal: faceted double-terminated prism, orbiting
## shardlets, and soft energy halo. Touching it lets the slime wrap & hang mid-air.

const MOTE_SHADER := preload("res://shaders/soft_mote.gdshader")

@export var respawn_time := 2.4
@export var crystal_color := Color(0.3, 1.35, 1.0)

var _diamond: Node3D
var _shards: Node3D
var _halo: MeshInstance3D
var _outline: MeshInstance3D
var _light: OmniLight3D
var _ready_flag := true
var _cooldown := 0.0
var _t := 0.0


func _ready() -> void:
	_t = randf() * TAU
	_build()


func _build() -> void:
	for c in get_children():
		c.queue_free()

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.08, 0.42, 0.36, 0.90)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.28, 1.0, 0.82)
	mat.emission_energy_multiplier = 0.85
	mat.roughness = 0.06
	mat.metallic = 0.22
	mat.rim_enabled = true
	mat.rim = 0.85
	mat.rim_tint = 0.85

	var core_mat := StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.albedo_color = Color(0.75, 1.45, 1.25)

	var prism := _make_bipyramid(0.26, 0.82)
	_diamond = Node3D.new()
	add_child(_diamond)

	var body := MeshInstance3D.new()
	body.mesh = prism
	body.material_override = mat
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_diamond.add_child(body)

	var heart := MeshInstance3D.new()
	heart.mesh = _make_bipyramid(0.11, 0.48)
	heart.material_override = core_mat
	heart.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_diamond.add_child(heart)

	# Three tiny satellite crystal shardlets orbiting the main prism.
	_shards = Node3D.new()
	_diamond.add_child(_shards)
	var mini_prism := _make_bipyramid(0.065, 0.24)
	for i in 3:
		var a := TAU * float(i) / 3.0
		var sm := MeshInstance3D.new()
		sm.mesh = mini_prism
		sm.material_override = mat
		sm.position = Vector3(cos(a) * 0.42, sin(a * 2.0) * 0.10, sin(a) * 0.42)
		sm.rotation.z = 0.25
		sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_shards.add_child(sm)

	# Soft radial energy aura.
	var hmat := ShaderMaterial.new()
	hmat.shader = MOTE_SHADER
	hmat.set_shader_parameter("tint", Color(0.32, 1.28, 0.98, 0.55))
	hmat.set_shader_parameter("core_sharpness", 3.2)
	hmat.set_shader_parameter("halo_strength", 0.88)
	var hquad := QuadMesh.new()
	hquad.size = Vector2(1.25, 1.25)
	_halo = MeshInstance3D.new()
	_halo.mesh = hquad
	_halo.material_override = hmat
	_halo.position = Vector3(0.0, 0.0, -0.1)
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_halo)

	# Translucent ghost outline visible while recharging.
	var ghost_mat := StandardMaterial3D.new()
	ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost_mat.albedo_color = Color(0.35, 1.0, 0.85, 0.24)
	_outline = MeshInstance3D.new()
	_outline.mesh = prism
	_outline.material_override = ghost_mat
	_outline.scale = Vector3.ONE * 0.86
	_outline.visible = false
	_outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_outline)

	_light = OmniLight3D.new()
	_light.light_color = Color(0.35, 1.0, 0.82)
	_light.light_energy = 1.75
	_light.omni_range = 5.8
	_light.omni_attenuation = 1.4
	add_child(_light)


func _make_bipyramid(rad: float, hgt: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var sides := 6
	var hh := hgt * 0.5
	var waist := hgt * 0.12
	var top := Vector3(0.0, hh, 0.0)
	var bot := Vector3(0.0, -hh, 0.0)
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var u0 := Vector3(cos(a0) * rad, waist, sin(a0) * rad)
		var u1 := Vector3(cos(a1) * rad, waist, sin(a1) * rad)
		var l0 := Vector3(cos(a0) * rad * 0.92, -waist, sin(a0) * rad * 0.92)
		var l1 := Vector3(cos(a1) * rad * 0.92, -waist, sin(a1) * rad * 0.92)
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
	var bob := sin(_t * 3.0) * 0.14
	if _diamond:
		_diamond.position.y = bob
		_diamond.rotation.y = _t * 1.4
	if _shards:
		_shards.rotation.y = -_t * 2.6
	if _halo:
		_halo.position.y = bob
		_halo.scale = Vector3.ONE * (0.94 + 0.10 * sin(_t * 3.5))
	if _outline:
		_outline.position.y = bob
		_outline.rotation.y = _t * 0.9

	if not _ready_flag:
		_cooldown -= delta
		if _cooldown <= 0.0:
			_reform()
		return

	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player:
		var d := global_position.distance_to(player.global_position + Vector3(0.0, 0.4, 0.0))
		if d < 0.95:
			_trigger(player)


## The slime wraps around the crystal and hangs from it (see Player.on_dash_crystal).
func _trigger(player: Node3D) -> void:
	_ready_flag = false
	_cooldown = 1.0
	_light.light_energy = 3.5
	if _halo:
		_halo.visible = false
	if player.has_method("on_dash_crystal"):
		player.on_dash_crystal(global_position)
	if has_node("/root/SFX"):
		get_node("/root/SFX").play("crystal_refresh", -2.5, randf_range(0.96, 1.06))
	FX.burst_3d(get_parent(), global_position, crystal_color, 16,
		Vector2(2.2, 6.2), Vector3.UP, 180.0, -8.0, Vector2(0.4, 0.95), 0.55, true)


func _reform() -> void:
	_ready_flag = true
	if _diamond:
		_diamond.visible = true
		_diamond.scale = Vector3.ONE * 0.65
		var tw := create_tween()
		tw.tween_property(_diamond, "scale", Vector3.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _halo:
		_halo.visible = true
	_outline.visible = false
	_light.light_energy = 1.75

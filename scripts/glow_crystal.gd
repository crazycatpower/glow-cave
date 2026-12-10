@tool
class_name GlowCrystal
extends Node3D
## Cluster of cut gemstone bioluminescent crystal shards nestled in mossy stone + pulsing OmniLight3D.
## Origin = ground contact point.

const ROCK_MAT := preload("res://materials/rock_material.tres")
const MOTE_SHADER := preload("res://shaders/soft_mote.gdshader")

@export var crystal_color := Color(0.35, 0.85, 1.0)
@export var crystal_seed := 1
@export var crystal_scale := 1.0
@export var light_energy := 1.45
@export var light_range := 8.8

var _light: OmniLight3D
var _halo: MeshInstance3D
var _t := 0.0
var _drained := 0.0  # > 0 while regrowing after the slime soaked up its light
var _sig: Array = []


func _ready() -> void:
	_rebuild()
	_t = float(crystal_seed) * 1.7


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		var s := [crystal_color, crystal_seed, crystal_scale, light_energy, light_range]
		if s != _sig:
			_sig = s
			_rebuild()
		return
	_t += delta
	_drained = maxf(_drained - delta / 25.0, 0.0)
	var lit := 1.0 - smoothstep(0.0, 0.3, _drained)
	var pulse := 0.85 + 0.15 * sin(_t * 1.7)
	if _light:
		_light.light_energy = light_energy * pulse * lerpf(0.08, 1.0, lit)
	if _halo:
		_halo.visible = lit > 0.1
		_halo.scale = Vector3.ONE * (0.92 + 0.10 * sin(_t * 2.1)) * lit
	scale = Vector3.ONE * lerpf(0.55, 1.0, lit)


func can_absorb() -> bool:
	return _drained <= 0.0


## 同化: the slime drinks the light; the crystal dims and slowly grows back.
func absorb() -> void:
	_drained = 1.0


func _rebuild() -> void:
	_sig = [crystal_color, crystal_seed, crystal_scale, light_energy, light_range]
	for c in get_children():
		c.queue_free()

	var s := crystal_scale
	# Deep jewel-toned translucent crystal shell (dark rich albedo so facets catch crisp speculars without looking chalky).
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(crystal_color.r * 0.22, crystal_color.g * 0.36, crystal_color.b * 0.48, 0.88)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = crystal_color
	mat.emission_energy_multiplier = 0.44
	mat.roughness = 0.06
	mat.metallic = 0.24
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.92
	mat.clearcoat_roughness = 0.06
	mat.rim_enabled = true
	mat.rim = 0.82
	mat.rim_tint = 0.90

	var core_mat := StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	core_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	core_mat.albedo_color = Color(crystal_color.r * 0.95 + 0.25, crystal_color.g * 0.95 + 0.25, crystal_color.b * 0.95 + 0.25, 0.72)

	# Grounding mossy rock collar at base so shards emerge organically from the stone floor.
	var base_rock := MeshInstance3D.new()
	base_rock.mesh = FX.faceted_slab(Vector3(1.15 * s, 0.28 * s, 0.95 * s), crystal_seed + 19, 0.06)
	base_rock.material_override = ROCK_MAT
	base_rock.position = Vector3(0.0, 0.04 * s, 0.0)
	base_rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(base_rock)

	var rng := RandomNumberGenerator.new()
	rng.seed = crystal_seed
	var count := rng.randi_range(5, 7)

	for i in count:
		var hgt := rng.randf_range(0.45, 1.18) * s
		var rad := rng.randf_range(0.10, 0.21) * s
		var bx := rng.randf_range(-0.46, 0.46) * s
		var bz := rng.randf_range(-0.34, 0.34) * s
		var tilt_z := rng.randf_range(-0.52, 0.52)
		var tilt_x := rng.randf_range(-0.28, 0.28)
		if i == 0:
			bx = 0.0
			bz = 0.0
			tilt_z *= 0.22
			tilt_x *= 0.22
			hgt = 1.52 * s
			rad = 0.25 * s

		var shard := _make_crystal_mesh(rad, hgt, i)
		var mi := MeshInstance3D.new()
		mi.mesh = shard
		mi.material_override = mat
		mi.position = Vector3(bx, -0.06, bz)
		mi.rotation = Vector3(tilt_x, rng.randf_range(0, TAU), tilt_z)
		add_child(mi)

		# Inner additive luminous filament inside main crystal shards.
		if i < 3:
			var core := MeshInstance3D.new()
			core.mesh = _make_crystal_mesh(rad * 0.38, hgt * 0.74, i)
			core.material_override = core_mat
			core.position = Vector3(0.0, hgt * 0.06, 0.0)
			core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.add_child(core)

	# Soft radial bioluminescent halo behind the crystal cluster.
	var hmat := ShaderMaterial.new()
	hmat.shader = MOTE_SHADER
	hmat.set_shader_parameter("tint", Color(crystal_color.r * 1.15, crystal_color.g * 1.15, crystal_color.b * 1.15, 0.42))
	hmat.set_shader_parameter("core_sharpness", 2.6)
	hmat.set_shader_parameter("halo_strength", 0.85)
	var hquad := QuadMesh.new()
	hquad.size = Vector2(2.1 * s, 2.1 * s)
	_halo = MeshInstance3D.new()
	_halo.mesh = hquad
	_halo.material_override = hmat
	_halo.position = Vector3(0.0, 0.72 * s, -0.22)
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_halo)

	_light = OmniLight3D.new()
	_light.light_color = crystal_color
	_light.light_energy = light_energy
	_light.omni_range = light_range * s
	_light.omni_attenuation = 1.4
	_light.position = Vector3(0.0, 0.75 * s, 0.65)
	add_child(_light)


## Flat-shaded asymmetrical 6-sided quartz prism for crisp gemstone facets.
func _make_crystal_mesh(rad: float, hgt: float, salt: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var sides := 6
	var tip := Vector3(0.02 * rad * sin(float(salt)), hgt, 0.0)
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var r0 := rad * (1.0 + 0.12 * sin(a0 * 2.0 + float(salt)))
		var r1 := rad * (1.0 + 0.12 * sin(a1 * 2.0 + float(salt)))
		var sh0 := hgt * (0.70 + 0.08 * cos(a0 + float(salt) * 1.3))
		var sh1 := hgt * (0.70 + 0.08 * cos(a1 + float(salt) * 1.3))
		var b0 := Vector3(cos(a0) * r0, 0.0, sin(a0) * r0)
		var b1 := Vector3(cos(a1) * r1, 0.0, sin(a1) * r1)
		var s0 := Vector3(cos(a0) * r0 * 0.90, sh0, sin(a0) * r0 * 0.90)
		var s1 := Vector3(cos(a1) * r1 * 0.90, sh1, sin(a1) * r1 * 0.90)
		st.add_vertex(b0); st.add_vertex(s0); st.add_vertex(s1)
		st.add_vertex(b0); st.add_vertex(s1); st.add_vertex(b1)
		st.add_vertex(s0); st.add_vertex(tip); st.add_vertex(s1)
	st.generate_normals()
	return st.commit()

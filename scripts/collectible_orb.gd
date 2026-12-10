@tool
class_name CollectibleOrb
extends Node3D
## Floating bioluminescent spirit-echo orb: faceted starlight core, soft radial aura,
## dual counter-rotating etheric rings, and trailing sparkles.

signal collected

const MOTE_SHADER := preload("res://shaders/soft_mote.gdshader")

@export var orb_color := Color(0.45, 1.35, 1.45)

var _core: MeshInstance3D
var _halo: MeshInstance3D
var _ring_a: MeshInstance3D
var _ring_b: MeshInstance3D
var _light: OmniLight3D
var _base_pos := Vector3.ZERO
var _t := 0.0
var _collected := false


func _ready() -> void:
	add_to_group("collectible_orb")
	_base_pos = position
	_t = randf() * TAU
	_build()


func _build() -> void:
	for c in get_children():
		c.queue_free()

	# Soft radial outer spirit aura (replaces harsh lollipop look!).
	var halo_mat := ShaderMaterial.new()
	halo_mat.shader = MOTE_SHADER
	halo_mat.set_shader_parameter("tint", Color(orb_color.r * 0.92, orb_color.g * 0.92, orb_color.b * 0.95, 0.78))
	halo_mat.set_shader_parameter("core_sharpness", 3.6)
	halo_mat.set_shader_parameter("halo_strength", 0.95)
	var hquad := QuadMesh.new()
	hquad.size = Vector2(0.95, 0.95)
	_halo = MeshInstance3D.new()
	_halo.mesh = hquad
	_halo.material_override = halo_mat
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_halo)

	var core_mat := StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.albedo_color = Color(minf(orb_color.r * 0.6 + 0.55, 1.4), minf(orb_color.g * 0.6 + 0.55, 1.4), minf(orb_color.b * 0.6 + 0.55, 1.4))

	# Faceted starlight octahedron-sphere core.
	var sph := SphereMesh.new()
	sph.radius = 0.14
	sph.height = 0.30
	sph.radial_segments = 8
	sph.rings = 4
	_core = MeshInstance3D.new()
	_core.mesh = sph
	_core.material_override = core_mat
	_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_core)

	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ring_mat.albedo_color = Color(orb_color.r * 0.75, orb_color.g * 0.75, orb_color.b * 0.75, 0.38)

	var tor := TorusMesh.new()
	tor.inner_radius = 0.24
	tor.outer_radius = 0.265
	tor.rings = 20
	tor.ring_segments = 6

	_ring_a = MeshInstance3D.new()
	_ring_a.mesh = tor
	_ring_a.material_override = ring_mat
	_ring_a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring_a)

	_ring_b = MeshInstance3D.new()
	_ring_b.mesh = tor
	_ring_b.scale = Vector3.ONE * 0.82
	_ring_b.material_override = ring_mat
	_ring_b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring_b)

	var mx := maxf(maxf(orb_color.r, orb_color.g), maxf(orb_color.b, 0.01))
	_light = OmniLight3D.new()
	_light.light_color = Color(orb_color.r / mx, orb_color.g / mx, orb_color.b / mx)
	_light.light_energy = 0.85
	_light.omni_range = 4.2
	_light.omni_attenuation = 1.5
	add_child(_light)


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or _collected:
		return
	_t += delta
	var bob := Vector3(0.0, sin(_t * 2.6) * 0.18, 0.0)
	position = _base_pos + bob
	if _ring_a:
		_ring_a.rotation = Vector3(_t * 1.5, _t * 2.0, 0.45)
	if _ring_b:
		_ring_b.rotation = Vector3(-_t * 1.8, _t * 1.3, -0.55)
	if _core:
		var pulse := 0.90 + 0.12 * sin(_t * 4.5)
		_core.scale = Vector3.ONE * pulse
		_core.rotation.y = _t * 1.4
	if _halo:
		_halo.scale = Vector3.ONE * (0.94 + 0.12 * sin(_t * 3.6))

	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player:
		var target := player.global_position + Vector3(0.0, 0.42, 0.0)
		var d := global_position.distance_to(target)
		if d < 1.85:
			# Magnetic pull toward the slime before pickup!
			_base_pos = _base_pos.lerp(target, 1.0 - exp(-12.0 * delta))
		if d < 0.72:
			_collect()


func _collect() -> void:
	_collected = true
	collected.emit()
	FX.burst_3d(get_parent(), global_position, orb_color, 16,
		Vector2(2.0, 5.8), Vector3.UP, 180.0, -6.0, Vector2(0.35, 0.85), 0.55, true)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ZERO, 0.14).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)

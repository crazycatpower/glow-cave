@tool
class_name CollectibleOrb
extends Node3D
## An echo: a floating bud of glass petals round a drop of turning light. It opens as the
## slime comes near and lets its petals go when it is taken.

signal collected

const PETALS := 6
const BUD_SHADER := preload("res://shaders/echo_bud.gdshader")
const MOTE_SHADER := preload("res://shaders/soft_mote.gdshader")

@export var orb_color := Color(0.45, 1.35, 1.45)

var _core: MeshInstance3D
var _halo: MeshInstance3D
var _bud: Node3D
var _petals: Array[Node3D] = []
var _core_mat: ShaderMaterial
var _open := 0.0

static var _petal_mesh: ArrayMesh

var _light: OmniLight3D
var _base_pos := Vector3.ZERO
var _t := 0.0
var _collected := false


func _ready() -> void:
	add_to_group("collectible_orb")
	_base_pos = position
	_t = randf() * TAU
	scale = Vector3.ONE * 1.25
	_build()


func _build() -> void:
	for c in get_children():
		c.queue_free()
	_petals.clear()

	var halo_mat := ShaderMaterial.new()
	halo_mat.shader = MOTE_SHADER
	halo_mat.set_shader_parameter("tint", Color(orb_color.r * 0.92, orb_color.g * 0.92, orb_color.b * 0.95, 0.10))
	halo_mat.set_shader_parameter("core_sharpness", 2.2)
	halo_mat.set_shader_parameter("halo_strength", 0.80)
	var hquad := QuadMesh.new()
	hquad.size = Vector2(1.7, 1.7)
	_halo = MeshInstance3D.new()
	_halo.mesh = hquad
	_halo.material_override = halo_mat
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_halo)

	var hue := Vector3(orb_color.r, orb_color.g, orb_color.b)
	_core_mat = ShaderMaterial.new()
	_core_mat.shader = BUD_SHADER
	_core_mat.set_shader_parameter("tint", hue)
	_core_mat.set_shader_parameter("core", 1.0)
	var sph := SphereMesh.new()
	sph.radius = 0.105
	sph.height = 0.27
	sph.radial_segments = 24
	sph.rings = 14
	_core = MeshInstance3D.new()
	_core.mesh = sph
	_core.material_override = _core_mat
	_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_core)

	var glass := ShaderMaterial.new()
	glass.shader = BUD_SHADER
	glass.set_shader_parameter("tint", hue)
	_bud = Node3D.new()
	add_child(_bud)
	for i in PETALS:
		var turn := Node3D.new()
		turn.rotation.y = i * TAU / PETALS
		turn.position.y = -0.24
		_bud.add_child(turn)
		var leaf := MeshInstance3D.new()
		leaf.mesh = _petal()
		leaf.material_override = glass
		leaf.scale = Vector3.ONE * (1.0 if i % 2 == 0 else 0.84)
		leaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		turn.add_child(leaf)
		_petals.append(leaf)

	var mx := maxf(maxf(orb_color.r, orb_color.g), maxf(orb_color.b, 0.01))
	_light = OmniLight3D.new()
	_light.light_color = Color(orb_color.r / mx, orb_color.g / mx, orb_color.b / mx)
	_light.light_energy = 0.85
	_light.omni_range = 4.2
	_light.omni_attenuation = 1.5
	add_child(_light)


## One petal, 0.66 long, bent round the drop and turned out a little at the tip.
static func _petal() -> ArrayMesh:
	if _petal_mesh == null:
		_petal_mesh = Sculpt.sheet(14, 8, func(u: float, v: float) -> Vector3:
			var side := v * 2.0 - 1.0
			var half := 0.19 * pow(sin(PI * clampf(u * 0.90 + 0.07, 0.0, 1.0)), 0.8) * (1.0 - 0.25 * u)
			var out := 0.22 * sin(PI * minf(u * 1.05, 1.0)) + 0.05 * u * u * u
			return Vector3(half * side, 0.66 * u, out - 0.06 * side * side * sin(PI * u)),
			func(u: float, v: float) -> Color: return Color(u, absf(v * 2.0 - 1.0), 0.0), false)
	return _petal_mesh


func _unfold(angle: float) -> void:
	for i in _petals.size():
		_petals[i].rotation.x = angle * (1.0 if i % 2 == 0 else 0.72)


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or _collected:
		return
	_t += delta
	var bob := Vector3(0.0, sin(_t * 2.6) * 0.18, 0.0)
	position = _base_pos + bob
	if _core:
		var pulse := 0.90 + 0.12 * sin(_t * 4.5)
		_core.scale = Vector3.ONE * pulse
		_core.rotation.y = _t * 1.4
	if _halo:
		_halo.scale = Vector3.ONE * (0.94 + 0.12 * sin(_t * 3.6))

	var want := 0.0
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player:
		var target := player.global_position + Vector3(0.0, 0.42, 0.0)
		var d := global_position.distance_to(target)
		want = smoothstep(6.5, 2.0, d)
		if d < 1.85:
			# Magnetic pull toward the slime before pickup!
			_base_pos = _base_pos.lerp(target, 1.0 - exp(-12.0 * delta))
		if d < 0.72:
			_collect()
			return
	_open = lerpf(_open, want, 1.0 - exp(-4.0 * delta))
	_bud.rotation = Vector3(0.10 * sin(_t * 0.9), _t * (0.35 + 0.9 * _open), 0.12 * sin(_t * 0.7))
	_unfold(0.05 + 0.05 * sin(_t * 1.8) + 0.85 * _open)
	_core_mat.set_shader_parameter("open", _open)


func _collect() -> void:
	_collected = true
	collected.emit()
	LightWave.send(self, global_position, 0.85, 10.0, 1.5)
	FX.burst_3d(get_parent(), global_position, orb_color, 16,
		Vector2(2.0, 5.8), Vector3.UP, 180.0, -6.0, Vector2(0.35, 0.85), 0.55, true)
	var tw := create_tween()
	# Wide open for a moment, then the petals close over nothing and are gone.
	tw.tween_method(_unfold, 0.1 + 1.05 * _open, 1.9, 0.16).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.parallel().tween_property(_core, "scale", Vector3.ZERO, 0.16)
	tw.parallel().tween_property(self, "scale", Vector3.ONE * 1.65, 0.16).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "scale", Vector3.ZERO, 0.24).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(_bud, "rotation:y", _bud.rotation.y + 2.5, 0.24)
	tw.tween_callback(queue_free)

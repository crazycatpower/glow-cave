@tool
class_name Wisp
extends Node3D
## Small glowing 3D cave firefly that drifts around its home spot and darts away
## when the 3D slime gets close.

const MOTE_SHADER := preload("res://shaders/soft_mote.gdshader")

@export var color := Color(0.75, 1.5, 0.9)
@export var wander := Vector3(4.2, 2.2, 1.2)
@export var light_energy := 1.4
@export var flee_radius := 3.6

var _home := Vector3.ZERO
var _t := 0.0
var _flee := Vector3.ZERO
var _light: OmniLight3D
var _wing_l: Node3D
var _wing_r: Node3D


func _ready() -> void:
	_home = position
	_t = randf() * 100.0
	_build()


func _build() -> void:
	for c in get_children():
		c.queue_free()

	var core_mat := StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.albedo_color = Color(color.r * 1.8, color.g * 1.8, color.b * 1.8, 1.0)

	var core := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.045
	sph.height = 0.15
	sph.radial_segments = 10
	sph.rings = 6
	core.mesh = sph
	core.material_override = core_mat
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core.rotation.x = 0.4
	add_child(core)

	var hmat := ShaderMaterial.new()
	hmat.shader = MOTE_SHADER
	hmat.set_shader_parameter("tint", Color(color.r * 1.15, color.g * 1.15, color.b * 1.15, 0.12))
	hmat.set_shader_parameter("core_sharpness", 2.4)
	hmat.set_shader_parameter("halo_strength", 0.90)
	var hquad := QuadMesh.new()
	hquad.size = Vector2(0.95, 0.95)
	var halo := MeshInstance3D.new()
	halo.mesh = hquad
	halo.material_override = hmat
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(halo)

	_wing_l = _wings(-1.0)
	_wing_r = _wings(1.0)

	_light = OmniLight3D.new()
	_light.light_color = Color(minf(color.r, 1.0), minf(color.g, 1.0), minf(color.b, 1.0))
	_light.light_energy = light_energy
	_light.omni_range = 4.5
	_light.omni_attenuation = 1.5
	_light.position = Vector3.ZERO
	add_child(_light)


## The two clear wings of one side, on a hinge at the back.
func _wings(side: float) -> Node3D:
	var hinge := Node3D.new()
	hinge.position = Vector3(side * 0.02, 0.03, 0.0)
	add_child(hinge)
	var near := Color(color.r, color.g, color.b, 0.55)
	var far := Color(color.r, color.g, color.b, 0.12)
	var fore: Array[Vector2] = [Vector2(side * 0.01, 0.01), Vector2(side * 0.10, 0.085), Vector2(side * 0.22, 0.13), Vector2(side * 0.27, 0.10), Vector2(side * 0.18, 0.03), Vector2(side * 0.01, -0.005)]
	var hind: Array[Vector2] = [Vector2(side * 0.01, 0.0), Vector2(side * 0.12, 0.0), Vector2(side * 0.17, -0.045), Vector2(side * 0.10, -0.06), Vector2(side * 0.01, -0.02)]
	for rim: Array[Vector2] in [fore, hind]:
		var wing := MeshInstance3D.new()
		wing.mesh = Sculpt.fan(Vector2.ZERO, rim, near, far)
		wing.material_override = Sculpt.gauze()
		wing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hinge.add_child(wing)
	return hinge


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_t += delta
	var target := _home + Vector3(
		sin(_t * 0.43) * 0.7 + sin(_t * 1.13 + 1.0) * 0.3,
		sin(_t * 0.61 + 2.0) * 0.6 + sin(_t * 1.7) * 0.4,
		sin(_t * 0.37 + 0.5) * 0.5
	) * wander
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player:
		var away := global_position - (player.global_position + Vector3(0.0, 0.45, 0.0))
		var d := away.length()
		if d < flee_radius and d > 0.01:
			_flee += (away / d) * (1.0 - d / flee_radius) * 28.0 * delta
	_flee = _flee.move_toward(Vector3.ZERO, 4.0 * delta).limit_length(7.0)
	position = position.lerp(target + _flee, 1.0 - exp(-2.2 * delta))

	var flap := sin(_t * 28.0) * 0.55
	if _wing_l and _wing_r:
		_wing_l.rotation.z = flap
		_wing_r.rotation.z = -flap
	if _light:
		var pulse := 0.75 + 0.25 * sin(_t * 5.0) * sin(_t * 1.3)
		_light.light_energy = light_energy * pulse

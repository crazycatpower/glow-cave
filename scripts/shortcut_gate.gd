@tool
class_name ShortcutGate
extends StaticBody3D
## Barrier that blocks a shortcut until it is opened, then stays open (saved in world state).
## kind "impact": crystal wall that shatters when the slime slams into it with a fast
##   elastic launch. kind "absorb": a dark living membrane the slime dissolves by
##   assimilating it (attack key next to it, needs 同化).

signal broken(gate_id: String)

const MEMBRANE_SHADER := preload("res://shaders/shadow_membrane.gdshader")
const MOTE_SHADER := preload("res://shaders/soft_mote.gdshader")

@export var gate_id := "gate_grotto"
@export var size := Vector3(1.6, 5.2, 4.4)
@export var gate_color := Color(0.35, 1.15, 1.35)
@export_enum("impact", "absorb", "return") var kind := "impact"
var keeper := ""

var _broken := false
var _mat: Material
var _t := 0.0
var _sig: Array = []


func _ready() -> void:
	add_to_group("shortcut_gate")
	_rebuild()


func set_broken_silent() -> void:
	_broken = true
	queue_free()


func _rebuild() -> void:
	_sig = [size, gate_color, kind]
	for c in get_children():
		c.queue_free()

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	add_child(col)

	if kind == "return":
		_build_sluice()
		return
	if kind == "absorb":
		_build_membrane()
		return

	var mat := FX.crystal_material(gate_color, 0.28)
	var rng := RandomNumberGenerator.new()
	rng.seed = gate_id.hash()
	# Columns packed across the gate's depth, two rows deep, tallest in the middle.
	var cols := maxi(3, int(size.z / 0.75))
	for row in 2:
		for i in cols:
			var t := (float(i) + 0.5) / float(cols)
			var rad := rng.randf_range(0.34, 0.5) * minf(size.x, 1.6) * 0.6
			var hgt := size.y * rng.randf_range(0.97, 1.04)
			var m := MeshInstance3D.new()
			m.mesh = FX.crystal_prism(rad, hgt)
			m.material_override = mat
			m.position = Vector3((float(row) - 0.5) * size.x * 0.45, -size.y * 0.5 - 0.1,
				lerpf(-size.z * 0.5, size.z * 0.5, t) + rng.randf_range(-0.15, 0.15))
			m.rotation = Vector3(rng.randf_range(-0.12, 0.12), rng.randf_range(0.0, TAU), rng.randf_range(-0.1, 0.1))
			add_child(m)
	_mat = mat

	# Glowing branching fractures on the camera side telegraph "dash-breakable".
	var crack_mat := StandardMaterial3D.new()
	crack_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	crack_mat.albedo_color = Color(gate_color.r * 0.95, gate_color.g * 0.95, gate_color.b * 0.95)
	var bar := CapsuleMesh.new()
	bar.radius = 0.028
	bar.height = size.x * 0.88
	for sy in [-1.25, -0.18, 0.95]:
		var bm := MeshInstance3D.new()
		bm.mesh = bar
		bm.material_override = crack_mat
		bm.position = Vector3(0.0, sy, size.z * 0.42)
		bm.rotation.z = PI * 0.5 + (0.45 if sy != -0.18 else -0.38)
		bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(bm)
	var glight := OmniLight3D.new()
	glight.light_color = Color(0.32, 0.88, 1.0)
	glight.light_energy = 1.1
	glight.omni_range = 5.5
	glight.position = Vector3(0.0, 0.0, 0.9)
	add_child(glight)


func _build_sluice() -> void:
	var basalt := StandardMaterial3D.new()
	basalt.albedo_color = Color("223544")
	basalt.metallic = 0.32
	var inlay := StandardMaterial3D.new()
	inlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inlay.albedo_color = gate_color
	for i in 6:
		var stone := MeshInstance3D.new()
		var height := size.y / 6.0
		stone.mesh = CrumblePlatform._smooth_beveled_slab(Vector3(size.x,height-0.025,1.1),i)
		stone.position.y = (i - 2.5)*height
		stone.material_override = basalt
		add_child(stone)
	for i in [-1,1]:
		var band := MeshInstance3D.new()
		var bar := BoxMesh.new()
		bar.size = Vector3(0.055,size.y,0.065)
		band.mesh = bar
		band.position = Vector3(i*size.x*0.31,0,0.55)
		band.material_override = inlay
		add_child(band)
	var seal := MeshInstance3D.new()
	var gem := BoxMesh.new()
	gem.size = Vector3(0.68,0.68,0.16)
	seal.mesh = gem
	seal.rotation.z = PI/4
	seal.position.z = 0.64
	seal.material_override = inlay
	add_child(seal)


## A living curtain of dark goo: overlapping lumpy blobs with faint violet veins.
func _build_membrane() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = MEMBRANE_SHADER
	_mat = mat
	var rng := RandomNumberGenerator.new()
	rng.seed = gate_id.hash()
	var blob := SphereMesh.new()
	blob.radial_segments = 12
	blob.rings = 8
	var n := maxi(4, int(size.y / 0.55))
	for i in n:
		var t := (float(i) + 0.5) / float(n)
		for k in 3:
			var m := MeshInstance3D.new()
			m.mesh = blob
			m.material_override = mat
			var r := rng.randf_range(0.55, 0.85)
			m.scale = Vector3(r * size.x * 0.8, r * 1.4, r * 1.6)
			m.position = Vector3(rng.randf_range(-0.2, 0.2), lerpf(-size.y * 0.5, size.y * 0.5, t),
				(float(k) - 1.0) * size.z * 0.3 + rng.randf_range(-0.3, 0.3))
			add_child(m)

	var vlight := OmniLight3D.new()
	vlight.light_color = Color(0.55, 0.22, 0.95)
	vlight.light_energy = 1.45
	vlight.omni_range = 6.5
	vlight.position = Vector3(0.0, 0.0, 1.8)
	add_child(vlight)

	var motes := CPUParticles3D.new()
	var pq := QuadMesh.new()
	pq.size = Vector2(0.2, 0.2)
	motes.mesh = pq
	var pm := ShaderMaterial.new()
	pm.shader = MOTE_SHADER
	pm.set_shader_parameter("tint", Color(0.72, 0.35, 1.2, 0.7))
	motes.material_override = pm
	motes.amount = 10
	motes.lifetime = 3.0
	motes.preprocess = 3.0
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(size.x * 0.6, size.y * 0.45, size.z * 0.35)
	motes.direction = Vector3.UP
	motes.spread = 60.0
	motes.gravity = Vector3(0.0, 0.1, 0.0)
	motes.initial_velocity_min = 0.05
	motes.initial_velocity_max = 0.2
	motes.scale_amount_min = 0.5
	motes.scale_amount_max = 1.1
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.3, 0.75, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	motes.color_ramp = ramp
	add_child(motes)


func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		if [size, gate_color, kind] != _sig:
			_rebuild()
		return
	if _broken:
		return
	_t += _delta
	if _mat is StandardMaterial3D:
		(_mat as StandardMaterial3D).emission_energy_multiplier = 0.28 + 0.1 * sin(_t * 2.2)
	if kind == "absorb":
		# Slow breathing so it reads as alive.
		var b := 1.0 + 0.04 * sin(_t * 1.7)
		for c in get_children():
			if c is MeshInstance3D:
				c.position.x = sin(_t * 1.3 + c.position.y) * 0.06 * b


func closest_point(point: Vector3) -> Vector3:
	return global_position + (point - global_position).clamp(-size * 0.5, size * 0.5)


func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint() or _broken or not Input.is_action_just_pressed("attack"):
		return
	var player := get_tree().get_first_node_in_group("player") as Player
	if not player:
		return
	var center := player._center()
	var contact := closest_point(center)
	if kind == "impact":
		if player.is_hard() and contact.distance_to(center) <= 0.95:
			_shatter()
	elif kind == "absorb" and contact.distance_to(center) <= 1.65 and player.try_assimilate(contact):
		_shatter()


## The hardened slime rammed into it.
func smash_by_player(v: Vector3) -> void:
	if kind == "impact" and not _broken and v.length() > 2.5:
		_shatter()


func _shatter() -> void:
	_broken = true
	if has_node("/root/SFX"):
		get_node("/root/SFX").play("crumble_break", -1.0, 0.85)
	FX.burst_3d(get_parent(), global_position, gate_color, 26,
		Vector2(3.0, 9.0), Vector3.UP, 160.0, -20.0, Vector2(0.6, 1.4), 0.9, true)
	broken.emit(gate_id)
	queue_free()

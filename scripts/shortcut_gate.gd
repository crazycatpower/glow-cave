@tool
class_name ShortcutGate
extends StaticBody3D
## Barrier that blocks a shortcut until it is opened, then stays open (saved in world state).
## kind "impact": crystal wall that shatters when the slime slams into it with a fast
##   elastic launch. kind "absorb": a hanging of shadow silk the slime dissolves by
##   assimilating it (attack key next to it, needs 同化).

signal broken(gate_id: String)

const DRAPE_SHADER := preload("res://shaders/shadow_drape.gdshader")
const GATE_SHADER := preload("res://shaders/crystal_gate.gdshader")
const MOTE_SHADER := preload("res://shaders/soft_mote.gdshader")

@export var gate_id := "gate_grotto"
@export var size := Vector3(1.6, 5.2, 4.4)
@export var gate_color := Color(0.35, 1.15, 1.35)
@export_enum("impact", "absorb", "return") var kind := "impact"
var keeper := ""

var _broken := false
var _mat: Material
var _t := 0.0
var _near := 0.0
var _sig: Array = []
var _drapes: Array[ShaderMaterial] = []


func _ready() -> void:
	add_to_group("shortcut_gate")
	_rebuild()


func set_broken_silent() -> void:
	_broken = true
	queue_free()


## The way back opens: the slabs grind up into the roof.
func raise() -> void:
	if _broken:
		return
	_broken = true
	if has_node("/root/SFX"):
		get_node("/root/SFX").play("crumble_warn", -2.0, 0.55)
	var tw := create_tween()
	tw.tween_property(self, "position:y", position.y + size.y * 0.98, 1.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(queue_free)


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

	_build_crystals()


## Two clusters of crystal, one grown up from the floor and one
## down from the roof, locked into each other, with a glowing seam where they meet.
func _build_crystals() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = GATE_SHADER
	mat.set_shader_parameter("tint", Vector3(gate_color.r, gate_color.g, gate_color.b) * 0.85)
	mat.set_shader_parameter("lean", 0.62)
	mat.set_shader_parameter("flush", 1.0)
	mat.set_shader_parameter("weak", Vector2(global_position.y, size.y * 0.5))
	_look_through.call_deferred()
	var seam_mat := Sculpt.facet(gate_color * 1.1, 0.6, -0.2)
	seam_mat.set_shader_parameter("inner", 1.0)
	seam_mat.set_shader_parameter("flush", 1.0)
	_mat = mat
	var rng := RandomNumberGenerator.new()
	rng.seed = gate_id.hash()
	for side: float in [1.0, -1.0]:  # up from the floor, down from the roof
		for i in 9:
			var hgt := size.y * (rng.randf_range(0.34, 0.60) if i % 3 else rng.randf_range(0.62, 0.76))
			var m := MeshInstance3D.new()
			m.mesh = FX.crystal_prism(rng.randf_range(0.26, 0.46), hgt)
			m.material_override = mat
			m.position = Vector3(rng.randf_range(-0.42, 0.42) * size.x, -side * (size.y * 0.5 + 0.1), lerpf(-0.42, 0.42, i / 8.0) * size.z)
			m.rotation = Vector3(0.0 if side > 0.0 else PI, rng.randf_range(0.0, TAU), rng.randf_range(-0.13, 0.13))
			add_child(m)
	for i in 7 if size.y < 6.5 else 0:
		var shard := MeshInstance3D.new()
		shard.mesh = FX.crystal_prism(rng.randf_range(0.07, 0.13), rng.randf_range(0.5, 1.1))
		shard.material_override = seam_mat
		shard.position = Vector3(rng.randf_range(-0.4, 0.4) * size.x, rng.randf_range(-0.16, 0.16) * size.y, size.z * 0.44)
		shard.rotation = Vector3(0.0, rng.randf_range(0.0, TAU), rng.randf_range(-1.3, 1.3))
		shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(shard)
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.32, 0.88, 1.0)
	glow.light_energy = 1.3
	glow.omni_range = 6.5
	glow.position = Vector3(0.0, 0.0, 2.6)
	add_child(glow)


## The painting behind shows through, once there is one.
func _look_through() -> void:
	var view := get_tree().get_first_node_in_group("cave_backdrop") if is_inside_tree() else null
	if view and _mat is ShaderMaterial and kind == "impact":
		view.lend(_mat)
		(_mat as ShaderMaterial).set_shader_parameter("clear", 0.82)


func _build_sluice() -> void:
	Sculpt.root_wall(self, Vector3(size.x, size.y, 2.2), gate_id.hash() % 97)
	Sculpt.part(self, Sculpt.curl(0.36, 0.07), Sculpt.lit(gate_color * 0.62, 0.7, 0.15), Vector3(0, 0, 1.45))
	Sculpt.halo(self, Vector3(0, 0, 1.4), 2.2, Color(gate_color, 0.22))


## Shadow silk hung from the roof and caught on the floor: the stuff of the shadow mother's
## own veil, gathered in the middle, four hangings one behind the other.
func _build_membrane() -> void:
	_drapes.clear()
	var half := size * 0.5
	var rng := RandomNumberGenerator.new()
	rng.seed = gate_id.hash()
	for i in 4:
		var mat := ShaderMaterial.new()
		mat.shader = DRAPE_SHADER
		mat.set_shader_parameter("tall", size.y)
		mat.set_shader_parameter("layer", float(i) + rng.randf())
		mat.render_priority = i
		_drapes.append(mat)
		var wide := half.x * ([1.45, 1.25, 1.10, 0.80][i] as float)
		var folds := rng.randf_range(1.3, 2.1)
		var turn := rng.randf() * TAU
		var off := rng.randf_range(-0.18, 0.18)
		var waist := rng.randf_range(0.42, 0.60)
		var mesh := Sculpt.sheet(56, 36, func(u: float, v: float) -> Vector3:
			var s := u * 2.0 - 1.0
			# Gathered at the waist, wide where the rock holds it.
			var tie := exp(-pow((v - waist) * 2.6, 2.0))
			var w := wide * (1.0 - 0.52 * tie) * (1.0 + 0.22 * pow(absf(v * 2.0 - 1.0), 5.0))
			var deep := 0.42 * (1.0 - 0.45 * tie)
			var a := s * folds * PI + turn + 0.7 * sin(v * 4.0 + turn)
			return Vector3(off + s * w + 0.16 * cos(a) + 0.12 * sin(v * 7.0 + turn), lerpf(half.y + 0.25, -half.y - 0.15, v), deep * sin(a)),
			func(u: float, v: float) -> Color: return Color(u, v, 0.0))
		var m := Sculpt.part(self, mesh, mat, Vector3(0.0, 0.0, lerpf(-1.3, 1.2, i / 3.0)))
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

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
	if kind == "impact" and _mat:
		(_mat as ShaderMaterial).set_shader_parameter("pulse", _t * 2.2)
	if kind == "absorb":
		# It stirs when the slime comes near.
		var player := get_tree().get_first_node_in_group("player") as Node3D
		var near := 0.0
		if player:
			near = smoothstep(6.0, 1.6, closest_point(player.global_position).distance_to(player.global_position))
		_near = lerpf(_near, near, 0.06)
		for m in _drapes:
			m.set_shader_parameter("near", _near)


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
	if kind == "absorb":
		_burn_away()
	else:
		FX.burst_3d(get_parent(), global_position, gate_color, 26,
			Vector2(3.0, 9.0), Vector3.UP, 160.0, -20.0, Vector2(0.6, 1.4), 0.9, true)
	broken.emit(gate_id)
	queue_free()


## The silk burns away from where the slime took hold of it; the lights inside go free.
func _burn_away() -> void:
	var left := Node3D.new()
	get_parent().add_child(left)
	left.global_position = global_position
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var at := closest_point(player.global_position) if player else global_position
	for c in get_children():
		if c is MeshInstance3D:
			c.reparent(left)
	for m in _drapes:
		m.set_shader_parameter("touched", Vector2(at.x, at.y))
	var sheets := _drapes.duplicate()
	var tw := left.create_tween()
	tw.tween_method(func(k: float) -> void:
		for m: ShaderMaterial in sheets:
			m.set_shader_parameter("gone", k), 0.0, 1.0, 1.5)
	tw.tween_callback(left.queue_free)
	for i in 5:
		FX.burst_3d(get_parent(), Vector3(global_position.x, lerpf(at.y, global_position.y + size.y * (0.45 if i % 2 else -0.45), i / 5.0), 0.4),
			Color(0.8, 0.6, 1.3), 9, Vector2(0.6, 2.6), Vector3.UP, 160.0, 1.2, Vector2(0.25, 0.7), 1.8, true)
	LightWave.send(self.get_parent(), at, 0.8, 16.0, 1.6)

class_name SeedFluff
extends Node3D
## 黏絮: a puff of glowing seed fluff drifting low over the floor.
##   It catches on the 黏性 slime and rides along on its skin.
##   Sit still on any surface (floor, wall, ceiling) and it lets go there and
##   sprouts a glowing flower (FormLife.plant).
##   Switching to 彈性 or 硬化 shakes it off; a fast non-sticky slime blows it away.
## A new puff drifts back to its home spot a while after it has been planted.

const ACTIVE_RANGE := 30.0
const CATCH := Player.BODY_R + 0.35
const RESPAWN := 25.0
const PLANT_AFTER := 1.0

enum { FREE, RIDING, GONE }

var color := Color(0.85, 1.2, 1.4)

var _player: Player
var _home := Vector3.ZERO
var _state := FREE
var _vel := Vector3.ZERO
var _offset := Vector3.ZERO
var _still := 0.0
var _cd := 0.0
var _gone := 0.0
var _t := 0.0
var _ph := 0.0
var _puff: Node3D

static var _hair_mesh: ArrayMesh


func _ready() -> void:
	_home = global_position
	_ph = randf() * TAU
	_t = randf() * 30.0
	_puff = Node3D.new()
	add_child(_puff)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(color.r * 0.55, color.g * 0.55, color.b * 0.55, 0.9)
	var hair := MeshInstance3D.new()
	hair.mesh = _hairs()
	hair.material_override = mat
	hair.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_puff.add_child(hair)
	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = Color(color.r * 0.4, color.g * 0.4, color.b * 0.4)
	core_mat.emission_enabled = true
	core_mat.emission = color
	core_mat.emission_energy_multiplier = 1.6
	var core := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.045
	s.height = 0.09
	s.radial_segments = 8
	s.rings = 4
	core.mesh = s
	core.material_override = core_mat
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_puff.add_child(core)


func _physics_process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Player
		if _player == null:
			return
	if _state != RIDING and _player.global_position.distance_squared_to(_home) > ACTIVE_RANGE * ACTIVE_RANGE:
		return
	_t += delta
	_cd = maxf(_cd - delta, 0.0)
	_puff.rotation = Vector3(sin(_t * 0.7 + _ph) * 0.4, _t * 0.6, sin(_t * 0.5) * 0.3)
	match _state:
		FREE:
			_drift(delta)
		RIDING:
			_ride(delta)
		GONE:
			_gone -= delta
			if _gone <= 0.0:
				_state = FREE
				global_position = _home + Vector3(0.0, 1.2, 0.0)
				_vel = Vector3.ZERO
				visible = true
				scale = Vector3.ONE * 0.001
	if _state == FREE and scale.x < 1.0:
		scale = Vector3.ONE * minf(scale.x + delta * 0.7, 1.0)


func _drift(delta: float) -> void:
	var target := _home + Vector3(sin(_t * 0.31 + _ph) * 1.2, sin(_t * 0.53 + _ph * 2.0) * 0.3, 0.0)
	_vel = _vel.lerp((target - global_position) * 0.6, minf(delta * 1.2, 1.0))
	var pc := _player.global_position + Vector3(0.0, Player.BODY_R, 0.0)
	var d := global_position - pc
	d.z = 0.0
	var dist := d.length()
	var sticky := _player.form == Player.Form.NORMAL
	if sticky and dist < CATCH and _cd <= 0.0:
		_state = RIDING
		_still = 0.0
		var dir := d.normalized() if dist > 0.05 else Vector3.UP
		_offset = dir * Player.BODY_R * 0.95 + Vector3(0.0, 0.0, 0.35)
		_sfx("drip", -10.0, 1.7)
		return
	if not sticky and dist < 1.6:
		var spd := _player.velocity.length()
		if spd > 3.0:
			# Blown aside by the slime rushing past.
			_vel += (d.normalized() if dist > 0.05 else Vector3.UP) * spd * 1.5 * delta
	global_position += _vel * delta
	global_position.z = 0.0


func _ride(delta: float) -> void:
	var pc := _player.global_position + Vector3(0.0, Player.BODY_R, 0.0)
	global_position = pc + _offset
	if _player.form != Player.Form.NORMAL:
		_shake_off()
		return
	var still := _player._stuck and _player.velocity.length() < 0.4
	_still = _still + delta if still else 0.0
	if _still > PLANT_AFTER + absf(sin(_ph)) * 0.6:
		_plant()


func _shake_off() -> void:
	_state = FREE
	_cd = 1.5
	_vel = _offset.normalized() * 3.5 + Vector3(0.0, 1.5, 0.0)
	_vel.z = 0.0
	global_position.z = 0.0


func _plant() -> void:
	var n: Vector3 = _player._n
	if n.length() < 0.1:
		n = Vector3.UP
	var pc := _player.global_position + Vector3(0.0, Player.BODY_R, 0.0)
	var tangent := Vector3(n.y, -n.x, 0.0)
	var at := pc - n * Player.BODY_R + tangent * randf_range(-0.4, 0.4)
	var life := get_parent()
	if life and life.has_method("plant"):
		life.plant(at, n, color)
	_sfx("heal", -9.0, 1.5)
	FX.burst_3d(get_parent(), at + n * 0.2, color, 8, Vector2(0.8, 2.0), n, 60.0, 0.0,
		Vector2(0.2, 0.4), 0.6, true)
	_state = GONE
	_gone = RESPAWN
	visible = false


func _sfx(sound: String, vol: float, pitch: float) -> void:
	if has_node("/root/SFX"):
		get_node("/root/SFX").play(sound, vol, pitch * randf_range(0.95, 1.05))


## Shared mesh: fine hairs radiating from the seed, each with a bright tip.
static func _hairs() -> ArrayMesh:
	if _hair_mesh:
		return _hair_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	for i in 22:
		# Even spread over a sphere (golden spiral).
		var y := 1.0 - 2.0 * (float(i) + 0.5) / 22.0
		var rr := sqrt(1.0 - y * y)
		var a := float(i) * 2.39996
		var dir := Vector3(cos(a) * rr, y, sin(a) * rr)
		var side := dir.cross(Vector3.FORWARD if absf(dir.z) < 0.9 else Vector3.UP).normalized()
		var hl := rng.randf_range(0.2, 0.28)
		var tip := dir * hl
		var w := 0.008
		st.add_vertex(-side * w)
		st.add_vertex(side * w)
		st.add_vertex(tip)
		st.add_vertex(side * w)
		st.add_vertex(-side * w)
		st.add_vertex(tip)
		# Tip: a tiny cross of quads.
		var up := dir.cross(side).normalized()
		for ax in [side, up]:
			var q: Vector3 = ax * 0.028
			var r2: Vector3 = dir.cross(ax).normalized() * 0.028
			st.add_vertex(tip - q - r2)
			st.add_vertex(tip + q - r2)
			st.add_vertex(tip + q + r2)
			st.add_vertex(tip - q - r2)
			st.add_vertex(tip + q + r2)
			st.add_vertex(tip - q + r2)
	_hair_mesh = st.commit()
	return _hair_mesh

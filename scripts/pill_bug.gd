class_name PillBug
extends Node3D
## 球甲蟲: a plump crystal-backed bug that potters along the floor on the play line.
##   Any form coming at it fast makes it curl into a ball.
##   硬化 landing hard nearby makes it curl up and hop.
##   硬化 rolling into it bowls it away: it rolls, picks up speed down slopes and
##   bounces off walls. The other forms can only nudge the ball.
## Once it has lain still a while with the slime away, it uncurls and walks on.

const R := 0.3
const ACTIVE_RANGE := 40.0
const GRAVITY := 16.0

var color := Color(0.55, 1.2, 1.5)

var _player: Player
var _home := Vector3.ZERO
var _anchor_x := 0.0
var _ball := false
var _curl := 0.0
var _vx := 0.0
var _vy := 0.0
var _dir := 1.0
var _on_floor := true
var _floor_n := Vector3.UP
var _calm := 0.0
var _hit_cd := 0.0
var _prev_pvy := 0.0
var _t := 0.0
var _walker: Node3D
var _roller: Node3D
var _exclude: Array[RID] = []


func _ready() -> void:
	_home = global_position
	_anchor_x = global_position.x
	_dir = 1.0 if randf() < 0.5 else -1.0
	_t = randf() * 10.0
	_build()


func _physics_process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Player
		if _player == null:
			return
		_exclude = [_player.get_rid()]
	if _player.global_position.distance_squared_to(global_position) > ACTIVE_RANGE * ACTIVE_RANGE:
		return
	_t += delta
	_hit_cd = maxf(_hit_cd - delta, 0.0)
	_react()
	if _ball:
		_roll(delta)
	else:
		_walk(delta)
	if global_position.y < _home.y - 80.0 or not global_position.is_finite():
		_reset()
	# Visual blend between walking bug and ball.
	_curl = move_toward(_curl, 1.0 if _ball else 0.0, delta * 7.0)
	_walker.scale = Vector3(_dir, 1.0, 1.0) * maxf(1.0 - _curl, 0.001)
	_roller.scale = Vector3.ONE * maxf(_curl, 0.001)
	_walker.position.y = absf(sin(_t * 18.0)) * 0.015 * (1.0 - _curl)


## How the slime's movement and form affect the bug.
func _react() -> void:
	var pc := _player.global_position + Vector3(0.0, Player.BODY_R, 0.0)
	var me := global_position + Vector3(0.0, R, 0.0)
	var d := me - pc
	d.z = 0.0
	var dist := d.length()
	var pv := _player.velocity
	var hard := _player.form == Player.Form.HARD
	# A hard landing shakes the floor.
	if hard and _prev_pvy < -6.0 and pv.y > -1.0 and dist < 6.0 and _on_floor:
		_curl_up()
		_vy = lerpf(4.0, 1.5, dist / 6.0)
		_vx += signf(d.x) * 1.2
		_on_floor = false
	_prev_pvy = pv.y
	if dist < R + Player.BODY_R + 0.08 and _hit_cd <= 0.0:
		_hit_cd = 0.3
		var away := signf(d.x) if absf(d.x) > 0.01 else -signf(pv.x)
		if hard and pv.length() > 1.0:
			_curl_up()
			_vx = away * maxf(absf(pv.x) * 1.45, 4.0)
			_vy = maxf(_vy, 1.2)
			_on_floor = false
			_sfx("bump", -4.0, 1.5)
		elif _ball:
			_vx = away * maxf(maxf(absf(_vx), absf(pv.x) * 0.8), 1.2)
			_sfx("bump", -12.0, 1.8)
		else:
			_curl_up()
	elif not _ball and dist < 2.2 and pv.length() > 4.0:
		_curl_up()


func _curl_up() -> void:
	if not _ball:
		_ball = true
		_sfx("step", -10.0, 1.9)
	_calm = 0.0


func _walk(delta: float) -> void:
	if absf(global_position.x - _anchor_x) > 2.5:
		_dir = signf(_anchor_x - global_position.x)
	var foot := global_position + Vector3(_dir * 0.45, 0.4, 0.0)
	var mid := global_position + Vector3(0.0, R, 0.0)
	if _ray(foot, foot + Vector3(0.0, -0.9, 0.0)).is_empty() \
			or not _ray(mid, mid + Vector3(_dir * 0.5, 0.0, 0.0)).is_empty():
		_dir = -_dir
	_vx = _dir * 0.45 * (0.6 + 0.4 * absf(sin(_t * 1.3)))
	_move_on_floor(delta)


func _roll(delta: float) -> void:
	if _on_floor:
		_vx += GRAVITY * 0.7 * _floor_n.x * delta
		_vx = move_toward(_vx, 0.0, 1.3 * delta)
		_move_on_floor(delta)
	else:
		_vy = maxf(_vy - GRAVITY * delta, -14.0)
		_wall(delta)
		var from := global_position + Vector3(0.0, R, 0.0)
		var to := global_position + Vector3(0.0, _vy * delta, 0.0)
		var hit := _ray(from, to) if _vy < 0.0 else {}
		if hit.is_empty():
			global_position.y += _vy * delta
		else:
			global_position.y = (hit.position as Vector3).y
			_floor_n = _up_normal(hit.normal)
			if _vy < -5.0:
				_vy = -_vy * 0.3
				_sfx("bump", -10.0, 1.6)
			else:
				_vy = 0.0
				_on_floor = true
	_roller.rotation.z -= _vx / R * delta
	# Settle: lying still with the slime away for a while.
	var far := _player.global_position.distance_to(global_position) > 2.8
	if _on_floor and absf(_vx) < 0.2 and far:
		_calm += delta
		if _calm > 2.2:
			_ball = false
			_anchor_x = global_position.x
	else:
		_calm = 0.0


func _move_on_floor(delta: float) -> void:
	_wall(delta)
	var p := global_position
	var hit := _ray(p + Vector3(0.0, 0.5, 0.0), p + Vector3(0.0, -0.6, 0.0))
	if hit.is_empty():
		_on_floor = false
		_vy = 0.0
		_ball = true  # lost its footing: falls curled up
		return
	global_position.y = (hit.position as Vector3).y
	_floor_n = _up_normal(hit.normal)


## Move along x, bouncing off steep walls.
func _wall(delta: float) -> void:
	var step := _vx * delta
	if absf(step) < 0.0001:
		return
	var mid := global_position + Vector3(0.0, R, 0.0)
	var hit := _ray(mid, mid + Vector3(signf(step) * (R + absf(step)), 0.0, 0.0))
	if not hit.is_empty() and absf((hit.normal as Vector3).x) > 0.8:
		if absf(_vx) > 2.5:
			_sfx("bump", -9.0, 1.4)
		_vx = -_vx * 0.45
		if not _ball:
			_dir = -_dir
		return
	global_position.x += step


func _reset() -> void:
	global_position = _home
	_vx = 0.0
	_vy = 0.0
	_ball = false
	_on_floor = true
	_anchor_x = _home.x


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = _exclude
	return get_world_3d().direct_space_state.intersect_ray(q)


static func _up_normal(n: Vector3) -> Vector3:
	n.z = 0.0
	if n.length() < 0.1:
		return Vector3.UP
	n = n.normalized()
	return -n if n.y < 0.0 else n


func _sfx(sound: String, vol: float, pitch: float) -> void:
	if has_node("/root/SFX"):
		get_node("/root/SFX").play(sound, vol, pitch * randf_range(0.95, 1.05))


# ------------------------------------------------------------------ looks

func _build() -> void:
	var shell := FX.crystal_material(color, 0.8, 1.0)
	shell.emission_enabled = true
	shell.emission = color
	shell.emission_energy_multiplier = 0.45
	var band := _emissive(Color(color.r * 0.5, color.g * 0.6, color.b * 0.7), 0.3)
	var dark := _emissive(Color(0.04, 0.06, 0.09), 0.0)
	# Walking: overlapping shell plates over a row of little legs.
	_walker = Node3D.new()
	add_child(_walker)
	for i in 5:
		var x := -0.24 + i * 0.12
		var h := 0.2 - absf(x) * 0.25
		var plate := _mesh(_sphere(0.15), shell if i % 2 == 0 else band, Vector3(x, 0.12, 0.0), _walker)
		plate.scale = Vector3(0.55, h / 0.15, 1.05)
	_mesh(_sphere(0.07), dark, Vector3(0.3, 0.07, 0.0), _walker)
	for i in 4:
		for zz in [-0.13, 0.13]:
			var leg := CylinderMesh.new()
			leg.top_radius = 0.008
			leg.bottom_radius = 0.008
			leg.height = 0.09
			var l := _mesh(leg, dark, Vector3(-0.16 + i * 0.1, 0.03, zz), _walker)
			l.rotation.x = signf(zz) * 0.8
	# Rolled up: a banded ball.
	_roller = Node3D.new()
	_roller.position.y = R
	add_child(_roller)
	_mesh(_sphere(R), shell, Vector3.ZERO, _roller)
	for i in 3:
		var tor := TorusMesh.new()
		tor.inner_radius = R * 0.92
		tor.outer_radius = R * 1.04
		tor.rings = 12
		tor.ring_segments = 4
		var t := _mesh(tor, band, Vector3.ZERO, _roller)
		t.rotation.z = PI * 0.5 + (i - 1) * 0.6  # bands over the back, turning as it rolls
	_roller.scale = Vector3.ONE * 0.001


func _emissive(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r * 0.3, col.g * 0.3, col.b * 0.3)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.roughness = 0.4
	return m


func _mesh(mesh: Mesh, mat: Material, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func _sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 10
	s.rings = 5
	return s

class_name BossHusk
extends Node3D
## 晶殼巨蟲: a huge crystal-shelled crawler guarding the frost tower's top.
##
## It stalks the slime along the arena floor, rears up (the tell) and charges.
## The charge only stops at the arena wall: the impact cracks its shell open and
## it lies stunned with its glowing core showing. That is the moment to strike:
##   硬化  drop onto it or ram it,   彈性  hit it fast,   同化  (J) next to it.
## Getting out of the charge's way is the slime's job: climb the wall or the
## ceiling (黏性), swing up on the tentacle, or bounce over it (彈性).
## From the second phase each slam shakes crystal shards loose from the ceiling.

signal hp_changed(hp: int, max_hp: int)
signal defeated

enum { DORMANT, STALK, TELL, CHARGE, SLAM, STUN, HURT, DEAD }

const MAX_HP := 3
const LEN := 3.2
const HEIGHT := 1.5
const SHELL := Color(0.45, 0.95, 1.3)
const CORE := Color(1.5, 0.95, 0.4)

var boss_name := "晶 殼 巨 蟲"
var x_min := -10.0
var x_max := 10.0
var ceil_y := 10.0

var hp := MAX_HP
var _player: Player
var _home := Vector3.ZERO
var _state := DORMANT
var _timer := 0.0
var _dir := -1.0
var _vx := 0.0
var _t := 0.0
var _hit_cd := 0.0
var _body: Node3D
var _shell: Node3D
var _core: MeshInstance3D
var _core_mat: StandardMaterial3D
var _eye_mat: StandardMaterial3D
var _shell_mat: StandardMaterial3D
var _legs: Array[Node3D] = []
var _shards: Array[Dictionary] = []   # {node, vel, warn}


func _ready() -> void:
	_home = global_position
	add_to_group("boss")
	add_to_group("absorbable")
	_build()


func set_arena(x0: float, x1: float, top: float) -> void:
	x_min = x0
	x_max = x1
	ceil_y = top


func start_fight() -> void:
	if _state != DORMANT:
		return
	_state = STALK
	_timer = 1.2
	hp = MAX_HP
	hp_changed.emit(hp, MAX_HP)
	_sfx("crumble_warn", 0.0, 0.45)


func reset() -> void:
	_state = DORMANT
	hp = MAX_HP
	global_position = _home
	_vx = 0.0
	_body.visible = true
	_body.rotation = Vector3.ZERO
	_shell.rotation = Vector3.ZERO
	for s in _shards:
		s.node.queue_free()
	_shards.clear()


func is_active() -> bool:
	return _state != DORMANT and _state != DEAD


# 同化 only bites while the shell is open.
func can_absorb() -> bool:
	return _state == STUN


func absorb() -> void:
	if _state == STUN:
		_damage(Vector3.ZERO)


var crystal_color := CORE


func absorb_range() -> float:
	return 3.6


func _phase() -> int:
	return MAX_HP - hp + 1


func _physics_process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Player
		return
	_t += delta
	_hit_cd = maxf(_hit_cd - delta, 0.0)
	_update_shards(delta)
	if _state == DORMANT or _state == DEAD:
		_pose(delta)
		return
	var px := _player.global_position.x
	var fast := 1.0 + 0.25 * (_phase() - 1)
	match _state:
		STALK:
			_dir = signf(px - global_position.x) if absf(px - global_position.x) > 0.3 else _dir
			_vx = move_toward(_vx, _dir * 1.6 * fast, 6.0 * delta)
			_timer -= delta
			if _timer <= 0.0:
				_state = TELL
				_timer = 0.85 / fast
				_vx = 0.0
				_dir = signf(px - global_position.x) if absf(px - global_position.x) > 0.3 else _dir
				_sfx("crumble_warn", -2.0, 0.55)
		TELL:
			_timer -= delta
			if _timer <= 0.0:
				_state = CHARGE
				_sfx("dash", -2.0, 0.55)
		CHARGE:
			_vx = move_toward(_vx, _dir * 11.5 * (0.9 + 0.1 * fast), 30.0 * delta)
			var edge := x_max - LEN * 0.5 if _dir > 0.0 else x_min + LEN * 0.5
			if (_dir > 0.0 and global_position.x >= edge - 0.001) or (_dir < 0.0 and global_position.x <= edge + 0.001):
				global_position.x = edge
				_slam()
		SLAM:
			_timer -= delta
			_vx = 0.0
			if _timer <= 0.0:
				_state = STUN
				_timer = 3.0
		STUN:
			_timer -= delta
			if _timer <= 0.0:
				_recover()
		HURT:
			_vx = move_toward(_vx, 0.0, 20.0 * delta)
			_timer -= delta
			if _timer <= 0.0:
				_recover()
	global_position.x = clampf(global_position.x + _vx * delta, x_min + LEN * 0.5, x_max - LEN * 0.5)
	_contact()
	_pose(delta)


func _slam() -> void:
	_state = SLAM
	_timer = 0.35
	_vx = 0.0
	_sfx("crumble_break", 2.0, 0.5)
	_sfx("hit", 0.0, 0.6)
	_player.set("_shake", maxf(float(_player.get("_shake")), 0.45))
	var wall := global_position + Vector3(_dir * LEN * 0.5, HEIGHT * 0.5, 0.0)
	FX.burst_3d(get_parent(), wall, SHELL, 22, Vector2(3.0, 8.0), Vector3(-_dir, 0.6, 0.0), 70.0, -16.0,
		Vector2(0.3, 0.8), 0.8, true)
	if _phase() >= 2:
		var n := 3 + _phase()
		for i in n:
			var x := randf_range(x_min + 1.0, x_max - 1.0)
			_spawn_shard(x, 0.55 + i * 0.22)


func _recover() -> void:
	_state = STALK
	_timer = randf_range(1.0, 2.0) / (1.0 + 0.3 * (_phase() - 1))
	_sfx("crumble_warn", -4.0, 0.7)


func _damage(pv: Vector3) -> void:
	if _hit_cd > 0.0:
		return
	_hit_cd = 0.6
	hp -= 1
	hp_changed.emit(hp, MAX_HP)
	FX.burst_3d(get_parent(), _core.global_position, CORE, 24, Vector2(2.0, 7.0), Vector3.UP, 120.0, -8.0,
		Vector2(0.3, 0.8), 0.8, true)
	_sfx("hit", 2.0, 0.7)
	_sfx("crumble_break", 0.0, 0.9)
	_player.set("_hitstop", 0.1)
	_player.set("_shake", maxf(float(_player.get("_shake")), 0.35))
	# Bounce the slime off the core.
	var away := _player.global_position - global_position
	_player.velocity = Vector3(signf(away.x) * 5.0 if absf(away.x) > 0.2 else 4.0, 8.0, 0.0)
	_player.set("_stuck", false)
	if hp <= 0:
		_die()
		return
	_state = HURT
	_timer = 0.7
	_vx = signf(global_position.x - _player.global_position.x) * 3.0


func _die() -> void:
	_state = DEAD
	for s in _shards:
		s.node.queue_free()
	_shards.clear()
	remove_from_group("absorbable")
	var tw := create_tween()
	tw.tween_property(_body, "scale", Vector3(1.15, 0.2, 1.15), 1.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	for i in 5:
		tw.parallel().tween_callback(func() -> void:
			FX.burst_3d(get_parent(), global_position + Vector3(randf_range(-1.5, 1.5), randf_range(0.3, 1.5), 0.0),
				SHELL, 16, Vector2(2.0, 6.0), Vector3.UP, 160.0, -12.0, Vector2(0.3, 0.9), 0.9, true)
			_sfx("crumble_break", 0.0, randf_range(0.6, 0.9))).set_delay(i * 0.22)
	tw.tween_callback(func() -> void:
		_body.visible = false
		defeated.emit())


func _contact() -> void:
	if bool(_player.get("_dead")):
		return
	var pc := _player.global_position + Vector3(0.0, Player.BODY_R, 0.0)
	var d := pc - (global_position + Vector3(0.0, HEIGHT * 0.5, 0.0))
	if absf(d.x) > LEN * 0.5 + Player.BODY_R * 0.8 or absf(d.y) > HEIGHT * 0.5 + Player.BODY_R * 0.8:
		return
	var pv := _player.velocity
	var spd := pv.length()
	if _state == STUN:
		var hard := _player.form == Player.Form.HARD and (spd > 2.5 or pv.y < -4.0)
		var elastic := _player.form == Player.Form.ELASTIC and (spd > 6.5 or _player.is_launching())
		if hard or elastic:
			_damage(pv)
		return
	if _state == SLAM or _state == HURT:
		return
	# A hardened slime shrugs off a touch, but nothing stands up to the charge.
	if _player.form == Player.Form.HARD and _state != CHARGE:
		_player.velocity.x = signf(d.x) * 4.0
		return
	_player.take_hit(global_position + Vector3(0.0, HEIGHT * 0.3, 0.0))


# ------------------------------------------------------------------ shards

func _spawn_shard(x: float, delay: float) -> void:
	var m := MeshInstance3D.new()
	m.mesh = FX.crystal_prism(0.22, 1.0, 5, 0.5)
	m.material_override = _shell_mat
	m.rotation.z = PI
	get_parent().add_child(m)
	m.global_position = Vector3(x, ceil_y - 0.6, 0.0)
	_shards.append({"node": m, "vel": 0.0, "warn": delay})
	FX.burst_3d(get_parent(), Vector3(x, ceil_y - 0.2, 0.0), SHELL, 5, Vector2(0.5, 1.5), Vector3.DOWN, 40.0, -4.0,
		Vector2(0.2, 0.4), 0.5, true)


func _update_shards(delta: float) -> void:
	var i := _shards.size() - 1
	while i >= 0:
		var s: Dictionary = _shards[i]
		var m: MeshInstance3D = s.node
		if s.warn > 0.0:
			s.warn -= delta
			m.position.x += sin(_t * 50.0) * 0.01
		else:
			s.vel += 30.0 * delta
			m.global_position.y -= s.vel * delta
			var pc := _player.global_position + Vector3(0.0, Player.BODY_R, 0.0)
			var d := pc - m.global_position
			if absf(d.x) < 0.55 and absf(d.y) < 0.9:
				_player.take_hit(m.global_position)
				_break_shard(i)
			elif m.global_position.y < _home.y + 0.3:
				_break_shard(i)
		i -= 1


func _break_shard(i: int) -> void:
	var m: MeshInstance3D = _shards[i].node
	FX.burst_3d(get_parent(), m.global_position, SHELL, 8, Vector2(1.5, 4.0), Vector3.UP, 70.0, -14.0,
		Vector2(0.2, 0.5), 0.5, true)
	_sfx("crumble_break", -8.0, 1.5)
	m.queue_free()
	_shards.remove_at(i)


# ------------------------------------------------------------------ looks

func _pose(delta: float) -> void:
	_body.scale.x = _dir if _dir != 0.0 else 1.0
	var rear := 0.0
	if _state == TELL:
		rear = -0.32
	elif _state == CHARGE:
		rear = 0.08
	_body.rotation.z = lerpf(_body.rotation.z, rear, 0.2)
	# The shell splits open while stunned; the core glows.
	var open := 1.0 if _state == STUN else 0.0
	_shell.rotation.z = lerpf(_shell.rotation.z, -0.75 * open, minf(delta * 8.0, 1.0))
	_shell.position.y = lerpf(_shell.position.y, 0.35 * open, minf(delta * 8.0, 1.0))
	_core_mat.emission_energy_multiplier = (2.2 + sin(_t * 9.0) * 0.6) if open > 0.0 else 0.4
	var eye := 1.0
	if _state == TELL:
		eye = 3.0 + sin(_t * 40.0) * 0.8
	elif _state == STUN or _state == DORMANT:
		eye = 0.25
	_eye_mat.emission_energy_multiplier = eye
	var leg_rate := 26.0 if _state == CHARGE else (10.0 if _state == STALK else 0.0)
	for i in _legs.size():
		_legs[i].rotation.x = sin(_t * leg_rate + i * 1.3) * 0.45 + signf(_legs[i].position.z) * 0.8
	if _state == SLAM or _state == HURT:
		_body.position.x = sin(_t * 70.0) * 0.06
	else:
		_body.position.x = 0.0


func _build() -> void:
	_body = Node3D.new()
	add_child(_body)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.05, 0.04, 0.08)
	dark.roughness = 0.5
	dark.emission_enabled = true
	dark.emission = Color(0.2, 0.08, 0.35)
	dark.emission_energy_multiplier = 0.4
	dark.rim_enabled = true
	dark.rim = 0.8
	_shell_mat = FX.crystal_material(SHELL, 0.5)
	_eye_mat = StandardMaterial3D.new()
	_eye_mat.albedo_color = Color(0.5, 0.1, 0.2)
	_eye_mat.emission_enabled = true
	_eye_mat.emission = Color(1.7, 0.25, 0.55)
	_core_mat = StandardMaterial3D.new()
	_core_mat.albedo_color = Color(0.6, 0.4, 0.2)
	_core_mat.emission_enabled = true
	_core_mat.emission = CORE
	# Segmented dark body.
	for i in 5:
		var x := -1.2 + i * 0.6
		var seg := MeshInstance3D.new()
		seg.mesh = ShadeEnemy._sphere(0.55 - absf(x) * 0.12)
		seg.material_override = dark
		seg.position = Vector3(x, 0.62, 0.0)
		seg.scale = Vector3(1.0, 0.85, 0.9)
		_body.add_child(seg)
	var head := MeshInstance3D.new()
	head.mesh = ShadeEnemy._sphere(0.5)
	head.material_override = dark
	head.position = Vector3(1.45, 0.7, 0.0)
	_body.add_child(head)
	for zz in [-0.2, 0.2]:
		var e := MeshInstance3D.new()
		e.mesh = ShadeEnemy._sphere(0.1)
		e.material_override = _eye_mat
		e.position = Vector3(1.85, 0.85, zz + 0.1)
		_body.add_child(e)
	for zz in [-0.25, 0.25]:
		var mand := MeshInstance3D.new()
		mand.mesh = ShadeEnemy._cone(0.08, 0.5)
		mand.material_override = _shell_mat
		mand.position = Vector3(2.0, 0.45, zz)
		mand.rotation.z = -1.9
		_body.add_child(mand)
	# Core on its back, under the shell.
	_core = MeshInstance3D.new()
	_core.mesh = ShadeEnemy._sphere(0.42)
	_core.material_override = _core_mat
	_core.position = Vector3(-0.1, 1.05, 0.0)
	_body.add_child(_core)
	# Crystal shell: a row of big prisms hinged at the tail.
	_shell = Node3D.new()
	_shell.position = Vector3(-1.4, 0.0, 0.0)
	_body.add_child(_shell)
	for i in 6:
		var x := 0.25 + i * 0.5
		var p := MeshInstance3D.new()
		p.mesh = FX.crystal_prism(0.26, 0.9 + sin(float(i) / 5.0 * PI) * 0.5, 6, 0.35)
		p.material_override = _shell_mat
		p.position = Vector3(x, 0.95, 0.0)
		p.rotation.z = -0.25 + i * 0.1
		_shell.add_child(p)
	for i in 4:
		for zz in [-0.45, 0.45]:
			var pivot := Node3D.new()
			pivot.position = Vector3(-1.0 + i * 0.65, 0.4, zz)
			_body.add_child(pivot)
			var leg := MeshInstance3D.new()
			var lm := CylinderMesh.new()
			lm.top_radius = 0.06
			lm.bottom_radius = 0.03
			lm.height = 0.6
			leg.mesh = lm
			leg.material_override = dark
			leg.position = Vector3(0.0, -0.22, 0.0)
			pivot.add_child(leg)
			_legs.append(pivot)


func _sfx(sound: String, vol: float, pitch: float) -> void:
	if has_node("/root/SFX"):
		get_node("/root/SFX").play(sound, vol, pitch)

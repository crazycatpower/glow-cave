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
var _eyes: Array[MeshInstance3D] = []
var _shell_mat: Material
var _heart: ShaderMaterial
var _flare: MeshInstance3D
var _head: Node3D
var _jaws: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _shards: Array[Dictionary] = []   # {node, vel, warn}
var _gems: Array[MeshInstance3D] = [] # the crystals on its back, tail to head
var _skins: Array[ShaderMaterial] = []
var _grown := false


func _ready() -> void:
	_home = global_position
	add_to_group("boss")
	add_to_group("absorbable")
	_build()


func set_arena(x0: float, x1: float, top: float) -> void:
	x_min = x0
	x_max = x1
	ceil_y = top


## Its entrance: the crystals on its back shoot up one after another, tail to head.
func unveil() -> void:
	if _grown:
		return
	_grown = true
	_sfx("crystal_refresh", -2.0, 0.4)
	for i in _gems.size():
		var gem := _gems[i]
		var full: Vector3 = gem.get_meta("full")
		var tw := gem.create_tween()
		tw.tween_interval(0.10 + 0.034 * i)
		tw.tween_property(gem, "scale", full * 1.32, 0.13).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(gem, "scale", full, 0.45).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		if i % 4 == 0:
			tw.parallel().tween_callback(func() -> void:
				FX.burst_3d(get_parent(), gem.global_position + Vector3(0.0, 0.4, 0.3), SHELL, 7, Vector2(1.0, 4.0),
					Vector3.UP, 70.0, -3.0, Vector2(0.2, 0.6), 0.9, true)
				_sfx("crystal_refresh", -9.0, 0.7 + 0.03 * i))


func start_fight() -> void:
	if _state != DORMANT:
		return
	unveil()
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
	for m in _skins:
		m.set_shader_parameter("turned", Vector2.ZERO)
	(_shell_mat as ShaderMaterial).set_shader_parameter("charge", 0.0)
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


func eyes() -> Array[MeshInstance3D]:
	return _eyes


## How far it stands over the ground, for whoever frames it.
func tall() -> float:
	return HEIGHT


func _die() -> void:
	_state = DEAD
	for s in _shards:
		s.node.queue_free()
	_shards.clear()
	remove_from_group("absorbable")
	# It turns to crystal from the tail to the head, stands so for a breath, and flies apart.
	var way := signf(_body.scale.x)
	var tail := global_position.x - way * 2.2
	var tw := create_tween()
	tw.tween_method(func(k: float) -> void:
		for m in _skins:
			m.set_shader_parameter("turned", Vector2(tail + way * 5.0 * k, way))
		(_shell_mat as ShaderMaterial).set_shader_parameter("charge", k * 0.75), 0.0, 1.0, 1.15)
	for i in 4:
		tw.parallel().tween_callback(func() -> void:
			FX.burst_3d(get_parent(), Vector3(tail + way * (0.8 + i * 1.0), global_position.y + randf_range(0.5, 1.5), 0.5),
				SHELL, 10, Vector2(1.0, 4.0), Vector3.UP, 160.0, -2.0, Vector2(0.25, 0.7), 1.1, true)
			_sfx("crystal_refresh", -4.0, 0.5 + 0.12 * i)).set_delay(0.12 + i * 0.24)
	tw.tween_interval(0.16)
	tw.tween_callback(func() -> void:
		_shatter()
		_body.visible = false
		_sfx("crumble_break", 2.0, 0.6)
		_sfx("crystal_refresh", 0.0, 0.45)
		defeated.emit())


## All that is left of it goes up as a swarm of slowly turning crystals.
func _shatter() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var lit := Sculpt.facet(Color(0.6, 1.7, 2.3), 0.45, -0.35)
	lit.set_shader_parameter("charge", 0.75)
	var fade := create_tween()
	fade.tween_method(func(k: float) -> void: lit.set_shader_parameter("charge", k), 0.75, 0.32, 1.4)
	for i in 64:
		var tall := rng.randf_range(0.16, 0.62) * (1.0 if i % 5 else 1.5)
		var from := global_position + Vector3(rng.randf_range(-1.7, 1.7), rng.randf_range(0.2, 1.7), rng.randf_range(-0.5, 0.8))
		var bit := Sculpt.part(get_parent() as Node3D, FX.splinter(tall * 0.20, tall, 5 + i % 2), lit)
		bit.global_position = from
		bit.rotation = Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
		bit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var out := (from - global_position - Vector3(0.0, 0.5, 0.0)).normalized()
		var near := from + Vector3(out.x * rng.randf_range(1.0, 3.6), absf(out.y) * rng.randf_range(0.6, 2.4), out.z)
		var tw := bit.create_tween()
		tw.tween_property(bit, "global_position", near, 0.55).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(bit, "rotation", bit.rotation + Vector3(2.0, 3.0, 1.5) * rng.randf_range(-1.0, 1.0), 0.55)
		var rise := rng.randf_range(2.2, 3.8)
		tw.tween_property(bit, "global_position", near + Vector3(rng.randf_range(-0.8, 0.8), rng.randf_range(2.5, 6.0), 0.0), rise) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.parallel().tween_property(bit, "rotation:y", rng.randf_range(-6.0, 6.0), rise)
		tw.parallel().tween_property(bit, "scale", Vector3.ONE * 0.01, rise).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(bit.queue_free)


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
	m.mesh = FX.crystal_prism(0.24, 1.15, 6, 0.6)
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
	# Nose up before the charge, down into it; the turn follows the way it faces.
	var rear := 0.0
	if _state == TELL:
		rear = 0.30
	elif _state == CHARGE:
		rear = -0.05
	_body.rotation.z = lerpf(_body.rotation.z, rear * _body.scale.x, 0.2)
	_body.position.y = absf(sin(_body.rotation.z)) * 1.1
	# The shell splits open while stunned; the core glows.
	var open := 1.0 if _state == STUN else 0.0
	_shell.rotation.z = lerpf(_shell.rotation.z, 0.62 * open, minf(delta * 8.0, 1.0))
	_shell.position.y = lerpf(_shell.position.y, 0.16 * open, minf(delta * 8.0, 1.0))
	_heart.set_shader_parameter("heat", (1.5 + sin(_t * 9.0) * 0.35) if open > 0.0 else 0.4)
	_flare.visible = open > 0.0
	_flare.scale = Vector3.ONE * (1.0 + sin(_t * 9.0) * 0.08)
	var eye := 1.0
	if _state == TELL:
		eye = 3.0 + sin(_t * 40.0) * 0.8
	elif _state == STUN or _state == DORMANT:
		eye = 0.25
	_eye_mat.emission_energy_multiplier = eye
	var leg_rate := 26.0 if _state == CHARGE else (10.0 if _state == STALK else 0.0)
	for i in _legs.size():
		# Neighbours and opposite sides step against each other.
		var swing := _t * leg_rate * 0.6 + (i >> 1) * 1.7 + (i & 1) * PI
		_legs[i].rotation.z = sin(swing) * 0.34
		_legs[i].position.y = 0.52 + maxf(0.0, cos(swing)) * (0.1 if leg_rate > 0.0 else 0.0)
	# It throws its head up and spreads its jaws before the charge, and hangs both when stunned.
	var gape := 0.12 + sin(_t * 1.7) * 0.05
	var nod := sin(_t * 1.3) * 0.04
	if _state == TELL:
		gape = 0.62 + sin(_t * 34.0) * 0.06
		nod = 0.34
	elif _state == CHARGE:
		gape = 0.42
		nod = -0.18
	elif _state == STUN:
		gape = 0.5
		nod = -0.42 + sin(_t * 3.0) * 0.05
	_head.rotation.z = lerpf(_head.rotation.z, nod, minf(delta * 9.0, 1.0))
	for i in _jaws.size():
		var side := -1.0 if i == 0 else 1.0
		_jaws[i].rotation.y = lerpf(_jaws[i].rotation.y, -side * gape, minf(delta * 12.0, 1.0))
	if _state == SLAM or _state == HURT:
		_body.position.x = sin(_t * 70.0) * 0.06
	else:
		_body.position.x = 0.0


func _build() -> void:
	_body = Node3D.new()
	add_child(_body)
	var ice := Vector3(0.32, 0.95, 1.25)
	var hide := Sculpt.hide({"threat": 0.8, "dark": Color("0d1226"), "light": Color("26345a"), "sheen": Color("6a9ccc"),
		"glow_color": ice, "glow": 0.30, "gloss": 0.8, "detail": 1.6})
	var plate := Sculpt.hide({"threat": 0.8, "dark": Color("131b36"), "light": Color("2b3d66"), "sheen": Color("7fb0dc"),
		"glow_color": ice, "glow": 0.26, "gloss": 1.0, "detail": 1.2, "veins": 0.35})
	_skins = [hide, plate]
	_shell_mat = Sculpt.facet(Color(0.7, 1.7, 2.1), 0.8)
	_eye_mat = StandardMaterial3D.new()
	_eye_mat.albedo_color = Color(0.5, 0.1, 0.2)
	_eye_mat.emission_enabled = true
	_eye_mat.emission = Color(1.7, 0.25, 0.55)
	_heart = Sculpt.ember(CORE)

	# A plated grub: every ring tucks under the next, with a hollow in its back for the core.
	var rings := 7.0
	Sculpt.part(_body, Sculpt.sheet(70, 26, func(u: float, v: float) -> Vector3:
		var a := v * TAU
		var f := fposmod(u * rings, 1.0)
		var r := 0.64 * pow(sin(PI * (0.06 + 0.86 * u)), 0.55)
		r *= 0.90 + 0.13 * sqrt(f) - 0.12 * smoothstep(0.88, 1.0, f)
		var up := maxf(sin(a), 0.0)
		var x := -1.62 + 2.95 * u
		var hollow := smoothstep(0.75, 0.3, absf(x + 0.1)) * smoothstep(0.45, 0.95, up)
		return Vector3(x, 0.66 + sin(a) * r * (1.0 - 0.52 * hollow) * (0.86 if sin(a) < 0.0 else 1.0), cos(a) * r * 1.02),
		func(u: float, v: float) -> Color:
			var f := fposmod(u * rings, 1.0)
			return Color(smoothstep(0.14, 0.0, f) * (0.35 + 0.65 * absf(cos(v * TAU))), smoothstep(0.62, 0.9, f) * 0.7, 0.0), true), hide)

	_core = Sculpt.part(_body, Sculpt.stone(Vector3(0.92, 0.8, 0.86), 5, 0.95, 0.1), _heart, Vector3(-0.1, 0.92, 0.0))
	_flare = Sculpt.halo(_body, Vector3(-0.1, 1.1, 0.45), 3.4, Color(1.1, 0.55, 0.16, 0.30))
	_flare.hide()

	# Head: a blunt wedge under a crystal horn, jaws like sickles.
	_head = Node3D.new()
	_head.position = Vector3(1.22, 0.72, 0.0)
	_body.add_child(_head)
	Sculpt.part(_head, Sculpt.stone(Vector3(1.0, 0.78, 0.92), 12, 0.78, 0.09), plate, Vector3(0.16, 0.0, 0.0), Vector3(0, 0, -0.12))
	Sculpt.part(_head, Sculpt.stone(Vector3(0.62, 0.26, 0.98), 21, 0.6, 0.08), plate, Vector3(0.28, 0.24, 0.0), Vector3(0, 0, -0.3))
	Sculpt.part(_head, FX.crystal_prism(0.13, 0.86, 6, 0.7), _shell_mat, Vector3(0.34, 0.28, 0.0), Vector3(0, 0.3, -0.82))
	for zz: float in [-1.0, 1.0]:
		Sculpt.part(_head, FX.crystal_prism(0.075, 0.46, 5, 0.7), _shell_mat, Vector3(0.14, 0.3, zz * 0.26), Vector3(zz * 0.4, 0, -0.45))
		for k in 3:
			var eye := Sculpt.part(_head, ShadeEnemy._sphere([0.085, 0.06, 0.045][k] as float), _eye_mat,
				Vector3(0.44 - k * 0.15, 0.06 + k * 0.035, zz * (0.36 + k * 0.05)))
			eye.scale = Vector3(1.25, 0.72, 0.7)
			_eyes.append(eye)
		var jaw := Node3D.new()
		jaw.position = Vector3(0.38, -0.2, zz * 0.26)
		_head.add_child(jaw)
		_jaws.append(jaw)
		Sculpt.part(jaw, Sculpt.tube([Vector3.ZERO, Vector3(0.26, 0.02, zz * 0.16), Vector3(0.54, -0.04, zz * 0.12),
			Vector3(0.74, -0.12, -zz * 0.1)], [0.13, 0.12, 0.075, 0.012], 7, 9, 0.06), plate)
		Sculpt.part(jaw, Sculpt.tube([Vector3(0.34, 0.0, zz * 0.12), Vector3(0.42, -0.02, -zz * 0.04)], [0.05, 0.008], 3, 6, 0.04), plate)
		Sculpt.part(_head, Sculpt.tube([Vector3(0.42, 0.2, zz * 0.2), Vector3(0.75, 0.52, zz * 0.3), Vector3(1.15, 0.5, zz * 0.42)],
			[0.025, 0.018, 0.005], 4, 5, 0.08), hide)

	# Back shell, hinged at the tail: overlapping plates that crystals have grown through.
	_shell = Node3D.new()
	_shell.position = Vector3(-1.4, 0.0, 0.0)
	_body.add_child(_shell)
	var plates := 5.0
	Sculpt.part(_shell, Sculpt.sheet(60, 24, func(u: float, v: float) -> Vector3:
		var a := lerpf(0.06, 0.94, v) * PI
		var f := fposmod(u * plates, 1.0)
		var r := 0.80 * pow(sin(PI * (0.10 + 0.80 * u)), 0.5) + 0.06 * sqrt(f) - 0.05 * smoothstep(0.9, 1.0, f)
		var keel := 0.06 * pow(maxf(sin(a), 0.0), 14.0)
		var edge := 0.04 * sin(a * 9.0) * pow(absf(cos(a)), 3.0)
		return Vector3(-0.12 + 2.72 * u, 0.6 + sin(a) * (r + keel) + edge, cos(a) * r * 1.02),
		func(u: float, v: float) -> Color:
			var f := fposmod(u * plates, 1.0)
			var brim := smoothstep(0.90, 1.0, absf(v * 2.0 - 1.0))
			return Color(maxf(smoothstep(0.10, 0.0, f) * 0.8, brim * 0.6), smoothstep(0.66, 0.92, f), 0.0)), plate)
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	for i in 6:
		var u := (i + 0.6) / 6.4
		var arch := sin(PI * (0.12 + 0.76 * u))
		for row: int in [0, -1, 1, -2, 2]:
			if absi(row) == 2 and i % 2 == 0:
				continue
			var a := PI * 0.5 + row * 0.42 + rng.randf_range(-0.07, 0.07)
			var r := 0.80 * pow(sin(PI * (0.10 + 0.80 * u)), 0.5)
			var tall := (0.42 + 0.62 * arch) * ([1.0, 0.66, 0.4][absi(row)] as float) * rng.randf_range(0.86, 1.14)
			var at := Vector3(-0.12 + 2.72 * u + rng.randf_range(-0.07, 0.07) - absi(row) * 0.1, 0.56 + sin(a) * r, cos(a) * r)
			var lean := Vector3(rng.randf_range(-0.55, -0.25), sin(a), cos(a) * 0.95).normalized()
			var gem := Sculpt.part(_shell, FX.crystal_prism(tall * 0.2, tall, 6, 0.55), _shell_mat, at)
			gem.basis = Basis(Quaternion(Vector3.UP, lean)) * Basis(Vector3.UP, rng.randf() * TAU)
			gem.set_meta("full", gem.scale)
			gem.scale *= 0.22  # asleep, they are only stubs
			_gems.append(gem)

	# Four pairs of jointed legs.
	for i in 4:
		for zz: float in [-1.0, 1.0]:
			var pivot := Node3D.new()
			pivot.position = Vector3(-1.05 + i * 0.66, 0.52, zz * 0.42)
			_body.add_child(pivot)
			var fore := lerpf(-0.22, 0.24, i / 3.0)
			Sculpt.part(pivot, Sculpt.tube([Vector3(0, 0.05, 0), Vector3(fore * 0.6, 0.18, zz * 0.24), Vector3(fore * 0.95, 0.16, zz * 0.36)],
				[0.14, 0.12, 0.085], i + 3, 8, 0.07), plate)
			Sculpt.part(pivot, Sculpt.tube([Vector3(fore * 0.9, 0.19, zz * 0.36), Vector3(fore * 1.25, -0.12, zz * 0.46),
				Vector3(fore * 1.1, -0.53, zz * 0.42)], [0.095, 0.07, 0.012], i + 9, 8, 0.07), hide)
			_legs.append(pivot)


func _sfx(sound: String, vol: float, pitch: float) -> void:
	if has_node("/root/SFX"):
		get_node("/root/SFX").play(sound, vol, pitch)

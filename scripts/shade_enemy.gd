class_name ShadeEnemy
extends Node3D
## 影獸: creatures of the dark that pop the slime on touch. Each trait has its answer:
##   硬化  stone armour: they can't hurt a hardened slime. Ramming a crawler or
##         dropping on it crushes it; a bat that dives into stone shatters.
##   彈性  a fast bounce or launch into one knocks it out, and the slime rebounds.
##   同化  (J) close by swallows one whole, whatever the form (it is 'absorbable').
##   黏性  has no defence of its own: keep clear, harden, or 同化.
##
##   CRAWLER 影爬蟲 (map 'e')  patrols a stretch of floor; when the slime is near and
##                            level with it, it rears up (the tell) and lunges.
##   BAT     影蝠   (map 'v')  hangs from a ceiling; when the slime passes below it
##                            flares its wings (the tell), dives at where the slime
##                            was, then flaps back home.
## Defeated ones come back when the slime respawns, or a while later out of sight.

enum Kind { CRAWLER, BAT }
enum { IDLE, TELL, ATTACK, RECOVER, STUN, DEAD }

const HIT_R := 0.42
const ACTIVE_RANGE := 30.0
const RESPAWN := 45.0
const EYE := Color(1.7, 0.25, 0.55)

var kind: int = Kind.CRAWLER
## Floor stretch a crawler keeps to (world x).
var x_min := -INF
var x_max := INF
## What 同化 gives the slime's glow.
var crystal_color := Color(0.75, 0.35, 1.3)

var _player: Player
var _home := Vector3.ZERO
var _state := IDLE
var _timer := 0.0
var _vel := Vector3.ZERO
var _dir := 1.0
var _t := 0.0
var _target := Vector3.ZERO
var _cooldown := 0.0
var _body: Node3D
var _eye_mat: StandardMaterial3D
var _wings: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _exclude: Array[RID] = []


func _ready() -> void:
	_home = global_position
	_t = randf() * 10.0
	_dir = 1.0 if randf() < 0.5 else -1.0
	add_to_group("absorbable")
	add_to_group("shade_enemy")
	_body = Node3D.new()
	add_child(_body)
	if kind == Kind.CRAWLER:
		_build_crawler()
	else:
		_build_bat()


func can_absorb() -> bool:
	return _state != DEAD


## 同化: swallowed whole.
func absorb() -> void:
	_defeat(Vector3.ZERO, false)


func _center() -> Vector3:
	return global_position + (Vector3(0.0, 0.3, 0.0) if kind == Kind.CRAWLER else Vector3.ZERO)


func _physics_process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Player
		if _player == null:
			return
		_exclude = [_player.get_rid()]
		_player.fell.connect(_reset)
	_t += delta
	if _state == DEAD:
		_timer -= delta
		if _timer <= 0.0 and _player.global_position.distance_to(_home) > 14.0:
			_reset()
		return
	if _player.global_position.distance_squared_to(global_position) > ACTIVE_RANGE * ACTIVE_RANGE:
		return
	_cooldown = maxf(_cooldown - delta, 0.0)
	if kind == Kind.CRAWLER:
		_crawler(delta)
	else:
		_bat(delta)
	_contact()
	var eye := 1.0
	if _state == TELL:
		eye = 2.6 + sin(_t * 40.0) * 0.6
	elif _state == STUN:
		eye = 0.3
	_eye_mat.emission_energy_multiplier = eye


func _player_center() -> Vector3:
	return _player.global_position + Vector3(0.0, Player.BODY_R, 0.0)


# ------------------------------------------------------------------ combat

func _contact() -> void:
	if _player.get("_dead") == true:
		return
	var d := _player_center() - _center()
	d.z = 0.0
	if d.length() > HIT_R + Player.BODY_R * 0.9:
		return
	var pv := _player.velocity
	var spd := pv.length()
	match _player.form:
		Player.Form.HARD:
			if kind == Kind.BAT or spd > 2.5 or pv.y < -4.0:
				_defeat(pv, true)
			elif _state != STUN:
				_stun(-signf(d.x) if absf(d.x) > 0.01 else -_dir)
		Player.Form.ELASTIC:
			if spd > 6.5 or _player.is_launching():
				_defeat(pv, true)
				# The slime rebounds off the blow.
				var away := d.normalized() if d.length() > 0.05 else Vector3.UP
				_player.velocity = away * maxf(spd * 0.75, 6.0) + Vector3(0.0, 2.0, 0.0)
			else:
				_player.take_hit(global_position)
		_:
			_player.take_hit(global_position)


func _stun(away_dir: float) -> void:
	_state = STUN
	_timer = 1.4
	_vel = Vector3(away_dir * 4.0, 0.0, 0.0)
	_sfx("bump", -5.0, 0.8)


func _defeat(pv: Vector3, smashed: bool) -> void:
	_state = DEAD
	_timer = RESPAWN
	_body.visible = false
	var at := _center()
	var dark := Color(0.35, 0.12, 0.6, 0.9)
	FX.burst_3d(get_parent(), at, dark, 18, Vector2(2.0, 6.0), (pv.normalized() if pv.length() > 0.5 else Vector3.UP),
		150.0, -10.0, Vector2(0.4, 0.9), 0.6, false)
	FX.burst_3d(get_parent(), at, Color(1.2, 0.5, 1.6, 0.9), 10, Vector2(1.0, 3.0), Vector3.UP, 180.0, -2.0,
		Vector2(0.2, 0.4), 0.9, true)
	if smashed:
		_sfx("crumble_break", -3.0, 1.35)
		_sfx("hit", -4.0, 0.9)
		_player.set("_hitstop", 0.06)
		_player.set("_shake", maxf(float(_player.get("_shake")), 0.18))


func _reset() -> void:
	_state = IDLE
	_cooldown = 1.0
	_vel = Vector3.ZERO
	global_position = _home
	_body.visible = true
	_body.rotation = Vector3.ZERO


func _sfx(sound: String, vol: float, pitch: float) -> void:
	if has_node("/root/SFX"):
		get_node("/root/SFX").play(sound, vol, pitch * randf_range(0.95, 1.05))


# ------------------------------------------------------------------ crawler

func _crawler(delta: float) -> void:
	var pc := _player_center()
	var dx := pc.x - global_position.x
	var level := absf(pc.y - _center().y) < 1.6
	match _state:
		IDLE:
			_vel.x = _dir * 1.1
			if global_position.x > x_max - 0.6:
				_dir = -1.0
			elif global_position.x < x_min + 0.6:
				_dir = 1.0
			if _cooldown <= 0.0 and absf(dx) < 5.5 and level:
				_state = TELL
				_timer = 0.55
				_dir = signf(dx) if dx != 0.0 else _dir
				_vel = Vector3.ZERO
				_sfx("crumble_warn", -8.0, 1.8)
		TELL:
			_timer -= delta
			if _timer <= 0.0:
				_state = ATTACK
				_timer = 0.38
				_vel.x = _dir * 8.5
				_sfx("slash", -6.0, 0.7)
		ATTACK:
			_timer -= delta
			if _timer <= 0.0:
				_state = RECOVER
				_timer = 1.1
		RECOVER:
			_vel.x = move_toward(_vel.x, 0.0, 30.0 * delta)
			_timer -= delta
			if _timer <= 0.0:
				_state = IDLE
				_cooldown = 0.6
		STUN:
			_vel.x = move_toward(_vel.x, 0.0, 6.0 * delta)
			_timer -= delta
			if _timer <= 0.0:
				_state = IDLE
				_cooldown = 0.8
	var nx := clampf(global_position.x + _vel.x * delta, x_min + 0.4, x_max - 0.4)
	global_position.x = nx
	# Pose: scuttle, rear up for the tell, flat out in the lunge, flipped when stunned.
	_body.scale.x = _dir
	var rear := 0.0
	if _state == TELL:
		rear = -0.45 * _dir
	elif _state == ATTACK:
		rear = 0.15 * _dir
	_body.rotation.z = lerpf(_body.rotation.z, rear if _state != STUN else PI * 0.9, 0.25)
	_body.position.y = absf(sin(_t * 16.0)) * 0.03 if _state == IDLE else 0.0
	for i in _legs.size():
		_legs[i].rotation.x = sin(_t * (22.0 if _state == ATTACK else 12.0) + i * 1.7) * 0.5 + signf(_legs[i].position.z) * 0.9


# ------------------------------------------------------------------ bat

func _bat(delta: float) -> void:
	var pc := _player_center()
	var flap := 0.0
	match _state:
		IDLE:
			global_position = global_position.lerp(_home + Vector3(sin(_t * 0.8) * 0.15, 0.0, 0.0), minf(delta * 4.0, 1.0))
			flap = 0.0
			var dx := pc.x - _home.x
			var dy := pc.y - _home.y
			if _cooldown <= 0.0 and absf(dx) < 6.0 and dy < -1.5 and dy > -10.0 and _sees(pc):
				_state = TELL
				_timer = 0.45
				_target = pc + _player.velocity * 0.25
				_sfx("crumble_warn", -7.0, 2.2)
		TELL:
			_timer -= delta
			flap = 1.0
			global_position.y = _home.y - (0.45 - _timer) * 0.6
			if _timer <= 0.0:
				_state = ATTACK
				_timer = 1.2
				_vel = (_target - global_position).normalized() * 9.0
				_sfx("dash", -9.0, 1.5)
		ATTACK:
			_timer -= delta
			flap = 0.2
			var step := _vel * delta
			var hit := _ray(global_position, global_position + step + step.normalized() * HIT_R)
			if not hit.is_empty() or _timer <= 0.0 or global_position.distance_to(_target) < 0.3:
				_state = RECOVER
			else:
				global_position += step
		RECOVER, STUN:
			flap = 1.0
			var to_home := _home - global_position
			if to_home.length() < 0.2:
				_state = IDLE
				_cooldown = 1.5
			else:
				global_position += to_home.normalized() * minf(3.5 * delta, to_home.length())
	# Wings: folded when hanging, beating when flying.
	var beat := sin(_t * 18.0) * 0.7 * flap
	var fold := 1.0 - flap
	for i in _wings.size():
		var s := 1.0 if i == 0 else -1.0
		_wings[i].rotation.z = s * (beat + fold * 1.25)
	_body.rotation.z = PI if _state == IDLE else 0.0


func _sees(p: Vector3) -> bool:
	return _ray(global_position, p).is_empty()


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = _exclude
	return get_world_3d().direct_space_state.intersect_ray(q)


# ------------------------------------------------------------------ looks

func _shade_mat(params := {}) -> ShaderMaterial:
	var base := {"dark": Color("0a0716"), "light": Color("33225a"), "sheen": Color("8d6fd8"),
		"glow_color": Vector3(0.75, 0.28, 1.25), "glow": 0.6, "gloss": 0.5, "detail": 3.6}
	base.merge(params, true)
	base["threat"] = 1.0
	return Sculpt.hide(base)


func _glow_mat(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r * 0.3, col.g * 0.3, col.b * 0.3)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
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
	s.radial_segments = 12
	s.rings = 6
	return s


static func _cone(r: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = 0.0
	c.bottom_radius = r
	c.height = h
	c.radial_segments = 6
	c.rings = 1
	return c


func _build_crawler() -> void:
	var shade := _shade_mat()
	_eye_mat = _glow_mat(EYE, 1.0)
	# A low plated back over a soft belly.
	Sculpt.part(_body, Sculpt.sheet(40, 18, func(u: float, v: float) -> Vector3:
		var a := v * TAU
		var f := fposmod(u * 5.0, 1.0)
		var r := 0.30 * pow(sin(PI * (0.06 + 0.86 * u)), 0.6) * (0.90 + 0.15 * sqrt(f) - 0.14 * smoothstep(0.88, 1.0, f))
		return Vector3(-0.50 + 0.94 * u, 0.28 + sin(a) * r * (0.95 if sin(a) > 0.0 else 0.6), cos(a) * r),
		func(u: float, _v: float) -> Color:
			var f := fposmod(u * 5.0, 1.0)
			return Color(smoothstep(0.14, 0.0, f) * 0.8, smoothstep(0.65, 0.9, f), 0.0), true), shade)
	Sculpt.part(_body, Sculpt.stone(Vector3(0.42, 0.32, 0.38), 6, 0.85, 0.08), shade, Vector3(0.44, 0.28, 0.0))
	for zz: float in [-1.0, 1.0]:
		for k in 2:
			var eye := _mesh(_sphere(0.052 - k * 0.018), _eye_mat, Vector3(0.56 - k * 0.10, 0.33 + k * 0.05, zz * 0.13), _body)
			eye.scale = Vector3(1.2, 0.75, 0.9)
		Sculpt.part(_body, Sculpt.tube([Vector3(0.56, 0.2, zz * 0.09), Vector3(0.72, 0.17, zz * 0.13), Vector3(0.80, 0.12, zz * 0.02)],
			[0.035, 0.028, 0.005], 3, 6, 0.04), shade)
	# Hooked spines along the back.
	var spike := Sculpt.facet(Color(0.95, 0.35, 1.7), 0.36)
	for i in 5:
		var x := -0.34 + i * 0.16
		var tall := 0.36 - absf(x + 0.02) * 0.35
		var sp := _mesh(FX.crystal_prism(0.055, tall, 5, 0.8), spike, Vector3(x, 0.48 - absf(x) * 0.1, 0.0), _body)
		sp.rotation.z = 0.45 - x * 0.3
	for i in 3:
		for zz: float in [-1.0, 1.0]:
			var pivot := Node3D.new()
			pivot.position = Vector3(-0.22 + i * 0.22, 0.2, zz * 0.2)
			_body.add_child(pivot)
			Sculpt.part(pivot, Sculpt.tube([Vector3.ZERO, Vector3(0.0, 0.02, zz * 0.03), Vector3(0.02, -0.14, zz * 0.05), Vector3(0.0, -0.28, 0.0)],
				[0.045, 0.045, 0.028, 0.006], i + 2, 6, 0.05), shade)
			_legs.append(pivot)


func _build_bat() -> void:
	var shade := _shade_mat()
	var membrane := _shade_mat({"dark": Color("120a26"), "light": Color("41226e"), "veins": 0.8, "glow": 0.35, "detail": 3.0, "gloss": 0.2, "inside": 1.0})
	_eye_mat = _glow_mat(EYE, 1.0)
	Sculpt.part(_body, Sculpt.stone(Vector3(0.40, 0.52, 0.38), 8, 0.95, 0.09), shade)
	Sculpt.part(_body, Sculpt.stone(Vector3(0.36, 0.30, 0.34), 4, 0.95, 0.06), shade, Vector3(0, 0.2, 0.06))
	for s: float in [1.0, -1.0]:
		var eye := _mesh(_sphere(0.05), _eye_mat, Vector3(s * 0.085, 0.22, 0.215), _body)
		eye.scale = Vector3(1.25, 0.7, 0.5)
		eye.rotation.z = s * 0.45
		Sculpt.part(_body, Sculpt.tube([Vector3(s * 0.09, 0.28, 0.02), Vector3(s * 0.17, 0.42, 0.0), Vector3(s * 0.15, 0.56, -0.02)],
			[0.065, 0.05, 0.006], 3, 7, 0.04), shade)
		var pivot := Node3D.new()
		pivot.position = Vector3(s * 0.12, 0.08, 0.0)
		_body.add_child(pivot)
		# Three long fingers with skin hung between them, scalloped along the back.
		var tips: Array[Vector2] = [Vector2(0.88, 0.16), Vector2(0.74, -0.32), Vector2(0.42, -0.46), Vector2(0.04, -0.30)]
		Sculpt.part(pivot, Sculpt.sheet(10, 30, func(u: float, v: float) -> Vector3:
			var f := v * 3.0
			var j := mini(int(f), 2)
			var k := f - j
			var reach := tips[j].lerp(tips[j + 1], k) * (1.0 - 0.20 * sin(k * PI))
			var wrist := Vector2(0.30, 0.20)
			var p := (wrist * sin(u * PI) * 0.35 + reach * u)
			return Vector3(p.x * s, p.y, sin(k * PI) * 0.05 * u - u * u * 0.05),
			func(u: float, v: float) -> Color:
				var k := absf(fposmod(v * 3.0 + 0.5, 1.0) - 0.5)
				return Color(0.0, smoothstep(0.12, 0.0, k) * 0.8, 0.0)), membrane)
		Sculpt.part(pivot, Sculpt.tube([Vector3.ZERO, Vector3(s * 0.30, 0.20, 0.0), Vector3(s * 0.88, 0.16, -0.05)], [0.05, 0.032, 0.006], 5, 6, 0.06), shade)
		for j in [1, 2]:
			var tip := tips[j]
			Sculpt.part(pivot, Sculpt.tube([Vector3(s * 0.28, 0.18, 0.0), Vector3(s * lerpf(0.28, tip.x, 0.55) + s * 0.03, lerpf(0.18, tip.y, 0.5), 0.0),
				Vector3(s * tip.x, tip.y, -0.05)], [0.022, 0.018, 0.004], j, 5, 0.06), shade)
		_wings.append(pivot)

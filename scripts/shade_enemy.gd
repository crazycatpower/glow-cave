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

func _shade_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.04, 0.025, 0.07)
	m.roughness = 0.6
	m.emission_enabled = true
	m.emission = Color(0.25, 0.08, 0.4)
	m.emission_energy_multiplier = 0.35
	m.rim_enabled = true
	m.rim = 0.9
	m.rim_tint = 0.2
	return m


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
	var spike := _glow_mat(Color(0.55, 0.15, 0.9), 0.8)
	_eye_mat = _glow_mat(EYE, 1.0)
	var torso := _mesh(_sphere(0.3), shade, Vector3(0.0, 0.28, 0.0), _body)
	torso.scale = Vector3(1.6, 0.85, 1.0)
	_mesh(_sphere(0.2), shade, Vector3(0.42, 0.3, 0.0), _body)
	for zz in [-0.09, 0.09]:
		_mesh(_sphere(0.05), _eye_mat, Vector3(0.56, 0.36, zz + 0.04), _body)
	# Jagged spines along the back.
	for i in 5:
		var x := -0.36 + i * 0.17
		var sp := _mesh(_cone(0.07, 0.3 - absf(x) * 0.2), spike, Vector3(x, 0.52, 0.0), _body)
		sp.rotation.z = -0.35 - x * 0.4
	for i in 3:
		for zz in [-0.22, 0.22]:
			var pivot := Node3D.new()
			pivot.position = Vector3(-0.22 + i * 0.22, 0.2, zz)
			_body.add_child(pivot)
			var leg := CylinderMesh.new()
			leg.top_radius = 0.02
			leg.bottom_radius = 0.012
			leg.height = 0.32
			_mesh(leg, shade, Vector3(0.0, -0.12, 0.0), pivot)
			_legs.append(pivot)


func _build_bat() -> void:
	var shade := _shade_mat()
	var membrane := _shade_mat()
	membrane.emission = Color(0.45, 0.12, 0.6)
	membrane.emission_energy_multiplier = 0.5
	membrane.cull_mode = BaseMaterial3D.CULL_DISABLED
	_eye_mat = _glow_mat(EYE, 1.0)
	var torso := _mesh(_sphere(0.22), shade, Vector3.ZERO, _body)
	torso.scale = Vector3(0.9, 1.15, 0.8)
	for zz in [-0.07, 0.07]:
		_mesh(_sphere(0.045), _eye_mat, Vector3(zz, 0.08, 0.18), _body)
		var ear := _mesh(_cone(0.06, 0.18), shade, Vector3(zz * 1.6, 0.27, 0.0), _body)
		ear.rotation.z = -signf(zz) * 0.3
	for s in [1.0, -1.0]:
		var pivot := Node3D.new()
		pivot.position = Vector3(s * 0.15, 0.05, 0.0)
		_body.add_child(pivot)
		# Wing: a stretched, flattened prism with a ragged trailing edge.
		var pm := PrismMesh.new()
		pm.size = Vector3(0.75, 0.42, 0.02)
		pm.left_to_right = 0.0 if s > 0.0 else 1.0
		var w := _mesh(pm, membrane, Vector3(s * 0.38, -0.08, 0.0), pivot)
		w.rotation.z = PI
		for k in 3:
			var claw := _mesh(_cone(0.035, 0.12), shade, Vector3(s * (0.2 + k * 0.22), -0.27 - k * 0.02, 0.0), pivot)
			claw.rotation.z = PI
		_wings.append(pivot)

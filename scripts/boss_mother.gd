class_name BossMother
extends Node3D
## 影母: the shadow that broods before the Leyline Heart, final boss of stage 8.
##
## It floats high in the arena, out of reach, and cycles through:
##   VOLLEY  spits slow shadow orbs at the slime (more each phase),
##   SUMMON  (phase 2+) shakes two shade bats loose from its body,
##   SLAM    trembles (the tell), then plunges to the floor; a shock ring runs
##           along the floor both ways (be on a wall or the ceiling, or in the air).
## After a slam it lies spent on the floor, its shadow thin: strike then with
##   硬化 (drop on it or ram it), 彈性 (a fast hit) or 同化 (J beside it).
## Light is the slime's shield: with crystal light soaked up (同化 on the arena's
## glow crystals) a shadow orb that touches it just burns away.

signal hp_changed(hp: int, max_hp: int)
signal defeated

enum { DORMANT, HOVER, VOLLEY, SUMMON, TELL, PLUNGE, SPENT, RISE, DEAD }

const MAX_HP := 4
const R := 1.35
const DARK := Color(0.35, 0.12, 0.6)
const EYE := Color(1.8, 0.3, 0.6)

var boss_name := "影 母"
var x_min := -10.0
var x_max := 10.0
var ceil_y := 10.0
var floor_y := 0.0
var crystal_color := Color(1.2, 0.5, 1.6)

var hp := MAX_HP
var _player: Player
var _home := Vector3.ZERO
var _state := DORMANT
var _timer := 0.0
var _t := 0.0
var _hit_cd := 0.0
var _vel := Vector3.ZERO
var _cycle := 0
var _shots_left := 0
var _body: Node3D
var _core_mat: StandardMaterial3D
var _eye_mat: StandardMaterial3D
var _tendrils: Array[Node3D] = []
var _orbs: Array[Dictionary] = []     # {node, vel}
var _waves: Array[Dictionary] = []    # {node, x, dir}
var _minions: Array[ShadeEnemy] = []
var _orb_mat: StandardMaterial3D


func _ready() -> void:
	_home = global_position
	floor_y = global_position.y
	add_to_group("boss")
	add_to_group("absorbable")
	_build()
	_body.position.y = 0.0


func set_arena(x0: float, x1: float, top: float) -> void:
	x_min = x0
	x_max = x1
	ceil_y = top


func _hover_y() -> float:
	return minf(floor_y + 7.0, ceil_y - R - 1.0)


func start_fight() -> void:
	if _state != DORMANT:
		return
	hp = MAX_HP
	hp_changed.emit(hp, MAX_HP)
	_state = RISE
	_timer = 1.2
	_sfx("crumble_warn", 0.0, 0.4)


func reset() -> void:
	_state = DORMANT
	hp = MAX_HP
	_cycle = 0
	global_position = _home
	_body.visible = true
	_body.scale = Vector3.ONE
	_clear_attacks()


func is_active() -> bool:
	return _state != DORMANT and _state != DEAD


func can_absorb() -> bool:
	return _state == SPENT


func absorb_range() -> float:
	return 3.4


func absorb() -> void:
	if _state == SPENT:
		_damage()


func _phase() -> int:
	return MAX_HP - hp + 1


func _physics_process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Player
		return
	_t += delta
	_hit_cd = maxf(_hit_cd - delta, 0.0)
	_update_orbs(delta)
	_update_waves(delta)
	if _state == DORMANT or _state == DEAD:
		_pose()
		return
	var px := clampf(_player.global_position.x, x_min + R + 1.0, x_max - R - 1.0)
	match _state:
		RISE:
			global_position.y = move_toward(global_position.y, _hover_y(), 6.0 * delta)
			_timer -= delta
			if _timer <= 0.0 and absf(global_position.y - _hover_y()) < 0.1:
				_next_attack()
		HOVER:
			_drift(px, delta)
			_timer -= delta
			if _timer <= 0.0:
				_next_attack()
		VOLLEY:
			_drift(px, delta)
			_timer -= delta
			if _timer <= 0.0:
				if _shots_left > 0:
					_shoot()
					_shots_left -= 1
					_timer = 0.42 - 0.06 * _phase()
				else:
					_state = HOVER
					_timer = 0.9
		SUMMON:
			_timer -= delta
			if _timer <= 0.0:
				_spawn_minions()
				_state = HOVER
				_timer = 1.4
		TELL:
			_drift(px, delta * 0.4)
			_timer -= delta
			_body.position.x = sin(_t * 60.0) * 0.08
			if _timer <= 0.0:
				_body.position.x = 0.0
				_state = PLUNGE
				_vel = Vector3.ZERO
				_sfx("dash", 0.0, 0.5)
		PLUNGE:
			_vel.y -= 40.0 * delta
			global_position.y += _vel.y * delta
			if global_position.y <= floor_y:
				global_position.y = floor_y
				_land()
		SPENT:
			_timer -= delta
			if _timer <= 0.0:
				_state = RISE
				_timer = 0.6
				_sfx("crumble_warn", -3.0, 0.6)
	_contact()
	_pose()


func _drift(px: float, delta: float) -> void:
	var target := Vector3(px + sin(_t * 0.7) * 2.5, _hover_y() + sin(_t * 1.3) * 0.5, 0.0)
	global_position = global_position.lerp(target, minf(delta * 1.2, 1.0))


func _next_attack() -> void:
	_cycle += 1
	# volley, (summon), slam - then round again.
	var ph := _phase()
	var plan := ["volley", "slam"] if ph == 1 else ["volley", "summon", "slam"]
	var what: String = plan[_cycle % plan.size()]
	match what:
		"volley":
			_state = VOLLEY
			_timer = 0.5
			_shots_left = 3 + ph
		"summon":
			_state = SUMMON
			_timer = 0.8
			_sfx("crumble_warn", -2.0, 1.4)
		"slam":
			_state = TELL
			_timer = 1.0 - 0.1 * ph
			_sfx("crumble_warn", 0.0, 0.5)


func _land() -> void:
	_state = SPENT
	_timer = 3.2
	_sfx("crumble_break", 3.0, 0.45)
	_sfx("hit", 0.0, 0.5)
	_player.set("_shake", maxf(float(_player.get("_shake")), 0.5))
	FX.burst_3d(get_parent(), global_position + Vector3(0.0, 0.3, 0.0), DARK, 26, Vector2(3.0, 9.0), Vector3.UP,
		80.0, -14.0, Vector2(0.4, 1.0), 0.8, false)
	for dir in [-1.0, 1.0]:
		_spawn_wave(dir)


func _damage() -> void:
	if _hit_cd > 0.0:
		return
	_hit_cd = 0.8
	hp -= 1
	hp_changed.emit(hp, MAX_HP)
	FX.burst_3d(get_parent(), global_position + Vector3(0.0, R, 0.0), crystal_color, 30, Vector2(2.0, 8.0),
		Vector3.UP, 150.0, -6.0, Vector2(0.4, 0.9), 0.9, true)
	_sfx("hit", 3.0, 0.6)
	_sfx("crumble_break", 0.0, 0.8)
	_player.set("_hitstop", 0.12)
	_player.set("_shake", maxf(float(_player.get("_shake")), 0.4))
	var away := _player.global_position - global_position
	_player.velocity = Vector3(signf(away.x) * 6.0 if absf(away.x) > 0.2 else 5.0, 8.5, 0.0)
	_player.set("_stuck", false)
	if hp <= 0:
		_die()
		return
	_state = RISE
	_timer = 1.0


func _die() -> void:
	_state = DEAD
	_clear_attacks()
	remove_from_group("absorbable")
	var tw := create_tween()
	for i in 6:
		tw.tween_callback(func() -> void:
			FX.burst_3d(get_parent(), global_position + Vector3(randf_range(-1.2, 1.2), randf_range(0.4, 2.2), 0.0),
				crystal_color, 18, Vector2(2.0, 7.0), Vector3.UP, 180.0, -4.0, Vector2(0.3, 0.9), 1.0, true)
			_sfx("crumble_break", 0.0, randf_range(0.5, 0.8))).set_delay(0.25)
	tw.tween_property(_body, "scale", Vector3.ONE * 0.05, 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		_body.visible = false
		defeated.emit())


func _contact() -> void:
	if bool(_player.get("_dead")):
		return
	var pc := _player.global_position + Vector3(0.0, Player.BODY_R, 0.0)
	var d := pc - (global_position + Vector3(0.0, R, 0.0))
	d.z = 0.0
	if d.length() > R + Player.BODY_R * 0.85:
		return
	if _state == SPENT:
		var pv := _player.velocity
		var spd := pv.length()
		var hard := _player.form == Player.Form.HARD and (spd > 2.5 or pv.y < -4.0)
		var elastic := _player.form == Player.Form.ELASTIC and (spd > 6.5 or _player.is_launching())
		if hard or elastic:
			_damage()
		return
	if _state == RISE and _hit_cd > 0.0:
		return
	_player.take_hit(global_position + Vector3(0.0, R, 0.0))


# ------------------------------------------------------------------ attacks

func _shoot() -> void:
	var from := global_position + Vector3(0.0, R, 0.0)
	var to := _player.global_position + Vector3(0.0, Player.BODY_R, 0.0) + _player.velocity * 0.3
	var dir := (to - from).normalized()
	dir = dir.rotated(Vector3.BACK, randf_range(-0.15, 0.15))
	var m := MeshInstance3D.new()
	m.mesh = ShadeEnemy._sphere(0.3)
	m.material_override = _orb_mat
	get_parent().add_child(m)
	m.global_position = from + dir * (R + 0.2)
	_orbs.append({"node": m, "vel": dir * (5.0 + _phase() * 0.6), "life": 6.0})
	_sfx("sling_release", -4.0, 0.5)


func _update_orbs(delta: float) -> void:
	var i := _orbs.size() - 1
	while i >= 0:
		var o: Dictionary = _orbs[i]
		var m: MeshInstance3D = o.node
		var step: Vector3 = o.vel * delta
		o.life -= delta
		var hit := _ray(m.global_position, m.global_position + step + step.normalized() * 0.3)
		m.global_position += step
		m.scale = Vector3.ONE * (1.0 + sin(_t * 12.0 + i) * 0.12)
		var pc := _player.global_position + Vector3(0.0, Player.BODY_R, 0.0)
		if pc.distance_to(m.global_position) < 0.3 + Player.BODY_R * 0.85 and not bool(_player.get("_dead")):
			var glow: float = _player.get("_glow_boost")
			if glow > 0.25:
				# Soaked-up light burns the shadow away.
				_player.set("_glow_boost", maxf(glow - 0.3, 0.0))
				FX.burst_3d(get_parent(), m.global_position, Color(1.4, 1.3, 0.9), 12, Vector2(1.5, 4.0),
					Vector3.UP, 180.0, 0.0, Vector2(0.2, 0.5), 0.5, true)
				_sfx("crystal_refresh", -6.0, 1.4)
			else:
				_player.take_hit(m.global_position)
			_pop_orb(i)
		elif not hit.is_empty() or o.life <= 0.0:
			_pop_orb(i)
		i -= 1


func _pop_orb(i: int) -> void:
	var m: MeshInstance3D = _orbs[i].node
	FX.burst_3d(get_parent(), m.global_position, DARK, 8, Vector2(1.0, 3.0), Vector3.UP, 180.0, -4.0,
		Vector2(0.2, 0.5), 0.5, false)
	m.queue_free()
	_orbs.remove_at(i)


func _spawn_wave(dir: float) -> void:
	var m := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.05
	cm.bottom_radius = 0.45
	cm.height = 0.9
	m.mesh = cm
	m.material_override = _orb_mat
	get_parent().add_child(m)
	m.global_position = Vector3(global_position.x + dir * R, floor_y + 0.45, 0.0)
	_waves.append({"node": m, "dir": dir})


func _update_waves(delta: float) -> void:
	var i := _waves.size() - 1
	while i >= 0:
		var w: Dictionary = _waves[i]
		var m: MeshInstance3D = w.node
		m.global_position.x += w.dir * 9.0 * delta
		m.scale.y = 1.0 + sin(_t * 20.0) * 0.2
		var pp := _player.global_position
		# Only a slime down on the floor gets caught by the ring.
		if absf(pp.x - m.global_position.x) < 0.6 and pp.y < floor_y + 0.9 and not bool(_player.get("_dead")):
			_player.take_hit(m.global_position)
		if m.global_position.x < x_min or m.global_position.x > x_max:
			m.queue_free()
			_waves.remove_at(i)
		i -= 1


func _spawn_minions() -> void:
	for dir in [-1.0, 1.0]:
		var b := ShadeEnemy.new()
		b.kind = ShadeEnemy.Kind.BAT
		get_parent().add_child(b)
		b.global_position = Vector3(clampf(global_position.x + dir * 4.0, x_min + 1.5, x_max - 1.5), ceil_y - 0.6, 0.0)
		_minions.append(b)
	FX.burst_3d(get_parent(), global_position + Vector3(0.0, R, 0.0), DARK, 20, Vector2(2.0, 6.0), Vector3.UP,
		180.0, -2.0, Vector2(0.4, 0.9), 0.7, false)


func _clear_attacks() -> void:
	for o in _orbs:
		o.node.queue_free()
	_orbs.clear()
	for w in _waves:
		w.node.queue_free()
	_waves.clear()
	for b in _minions:
		if is_instance_valid(b):
			b.queue_free()
	_minions.clear()


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [_player.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)


# ------------------------------------------------------------------ looks

func _pose() -> void:
	var spent := _state == SPENT
	_body.scale = _body.scale.lerp(Vector3(1.25, 0.6, 1.1) if spent else Vector3.ONE, 0.15) if _state != DEAD else _body.scale
	_core_mat.emission_energy_multiplier = (2.4 + sin(_t * 8.0) * 0.6) if spent else 0.8 + sin(_t * 2.0) * 0.2
	var eye := 1.0
	if _state == TELL:
		eye = 3.2 + sin(_t * 40.0) * 0.8
	elif spent or _state == DORMANT:
		eye = 0.2
	_eye_mat.emission_energy_multiplier = eye
	for i in _tendrils.size():
		var tnd := _tendrils[i]
		tnd.rotation.z = float(tnd.get_meta("base")) + sin(_t * 2.2 + i * 1.1) * (0.12 if spent else 0.35)


func _build() -> void:
	_body = Node3D.new()
	add_child(_body)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.03, 0.02, 0.06)
	dark.roughness = 0.6
	dark.emission_enabled = true
	dark.emission = DARK
	dark.emission_energy_multiplier = 0.45
	dark.rim_enabled = true
	dark.rim = 1.0
	dark.rim_tint = 0.3
	_eye_mat = StandardMaterial3D.new()
	_eye_mat.albedo_color = Color(0.5, 0.1, 0.2)
	_eye_mat.emission_enabled = true
	_eye_mat.emission = EYE
	_core_mat = StandardMaterial3D.new()
	_core_mat.albedo_color = Color(0.4, 0.2, 0.5)
	_core_mat.emission_enabled = true
	_core_mat.emission = crystal_color
	_orb_mat = StandardMaterial3D.new()
	_orb_mat.albedo_color = Color(0.05, 0.02, 0.08)
	_orb_mat.emission_enabled = true
	_orb_mat.emission = Color(0.7, 0.2, 1.1)
	_orb_mat.emission_energy_multiplier = 1.2
	_orb_mat.rim_enabled = true
	_orb_mat.rim = 1.0
	var mass := MeshInstance3D.new()
	mass.mesh = ShadeEnemy._sphere(R)
	mass.material_override = dark
	mass.position = Vector3(0.0, R, 0.0)
	_body.add_child(mass)
	var core := MeshInstance3D.new()
	core.mesh = ShadeEnemy._sphere(0.45)
	core.material_override = _core_mat
	core.position = Vector3(0.0, R, R * 0.75)
	_body.add_child(core)
	for i in 3:
		var e := MeshInstance3D.new()
		e.mesh = ShadeEnemy._sphere(0.13 if i == 1 else 0.09)
		e.material_override = _eye_mat
		e.position = Vector3((i - 1) * 0.42, R + 0.55 + (0.12 if i == 1 else 0.0), R * 0.8)
		_body.add_child(e)
	# Hanging tendrils.
	for i in 7:
		var a := lerpf(-1.1, 1.1, float(i) / 6.0)
		var pivot := Node3D.new()
		pivot.position = Vector3(sin(a) * R * 0.85, R - cos(a) * R * 0.7, 0.0)
		pivot.rotation.z = a * 0.5
		pivot.set_meta("base", a * 0.5)
		_body.add_child(pivot)
		var tm := CylinderMesh.new()
		tm.top_radius = 0.16
		tm.bottom_radius = 0.02
		tm.height = 1.6 + float(i % 3) * 0.4
		var mi := MeshInstance3D.new()
		mi.mesh = tm
		mi.material_override = dark
		mi.position = Vector3(0.0, -tm.height * 0.5, 0.0)
		pivot.add_child(mi)
		_tendrils.append(pivot)


func _sfx(sound: String, vol: float, pitch: float) -> void:
	if has_node("/root/SFX"):
		get_node("/root/SFX").play(sound, vol, pitch)

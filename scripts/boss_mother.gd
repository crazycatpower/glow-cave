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
var _eye_mat: StandardMaterial3D
var _tendrils: Array[Node3D] = []
var _orbs: Array[Dictionary] = []     # {node, vel}
var _waves: Array[Dictionary] = []    # {node, x, dir}
var _minions: Array[ShadeEnemy] = []
var _orb_mat: ShaderMaterial
var _wave_mat: ShaderMaterial
var _heart: ShaderMaterial
var _flare: MeshInstance3D
var _eyes: Array[MeshInstance3D] = []
var _claws: Array[Node3D] = []
var _veil: MeshInstance3D
var _veil_mat: ShaderMaterial
var _spread := 0.0
var _lift := 0.0
var _torn := 0.0
var _awake := false  # shown to the slime, before the fight begins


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
	# Midway up, clear of a slime on the floor and of one on the ceiling.
	return minf(floor_y + 7.0, (floor_y + ceil_y) * 0.5 - R + 0.4)


func start_fight() -> void:
	if _state != DORMANT:
		return
	hp = MAX_HP
	hp_changed.emit(hp, MAX_HP)
	_state = RISE
	_timer = 1.2
	_sfx("crumble_warn", 0.0, 0.4)


## Her entrance: the veil opens while the view is still on her.
func unveil() -> void:
	_awake = true
	_sfx("sling_stretch", -2.0, 0.35)


func reset() -> void:
	_awake = false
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
	_torn = 1.0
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


func eyes() -> Array[MeshInstance3D]:
	return _eyes


## How far it stands over the ground, for whoever frames it.
func tall() -> float:
	return 5.0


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
	m.mesh = _orb_mesh()
	m.material_override = _orb_mat
	get_parent().add_child(m)
	Sculpt.halo(m, Vector3(0.0, 0.0, -0.1), 1.5, Color(0.75, 0.22, 1.2, 0.5))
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
	m.mesh = _wave_mesh(dir)
	m.material_override = _wave_mat
	get_parent().add_child(m)
	Sculpt.halo(m, Vector3(0.0, -0.25, 0.2), 2.4, Color(0.7, 0.2, 1.15, 0.45))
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

## Her veil: folded while she sleeps, wide open while she hunts, thrown up before she falls,
## let go when she is spent.
func _wear_veil() -> void:
	var open := 0.86 + 0.08 * sin(_t * 1.1)
	var up := 0.0
	var pace := 0.035
	match _state:
		DORMANT:
			open = 1.0 if _awake else 0.0
			up = 0.75 if _awake else 0.0
			pace = 0.045
		RISE: open = 0.7
		VOLLEY, SUMMON: open = 1.0
		TELL:
			open = 1.0
			up = 1.0
			pace = 0.07
		PLUNGE:
			open = 0.30
			up = 1.6
			pace = 0.25
		SPENT:
			open = 0.05
			up = -1.1
			pace = 0.10
		DEAD: open = 1.0
	_spread = lerpf(_spread, open, pace)
	_lift = lerpf(_lift, up, pace)
	_torn = lerpf(_torn, 1.5 if _state == DEAD else 0.0, 0.016 if _state == DEAD else 0.03)
	_veil_mat.set_shader_parameter("spread", _spread)
	_veil_mat.set_shader_parameter("lift", _lift)
	_veil_mat.set_shader_parameter("hurt", _torn)
	_veil_mat.set_shader_parameter("show", clampf(_spread * 4.0, 0.0, 1.0) * clampf(_body.scale.x, 0.0, 1.0) * float(_body.visible))


func _pose() -> void:
	_wear_veil()
	var spent := _state == SPENT
	_body.scale = _body.scale.lerp(Vector3(1.22, 0.66, 1.1) if spent else Vector3.ONE, 0.15) if _state != DEAD else _body.scale
	_heart.set_shader_parameter("heat", (1.35 + sin(_t * 8.0) * 0.3) if spent else 0.5 + sin(_t * 2.0) * 0.12)
	_flare.visible = spent
	_flare.scale = Vector3.ONE * (1.0 + sin(_t * 8.0) * 0.08)
	var eye := 1.0
	var lid := 1.0
	if _state == TELL:
		eye = 3.2 + sin(_t * 40.0) * 0.8
		lid = 1.35
	elif spent or _state == DORMANT:
		eye = 0.2
		lid = 0.22
	elif fmod(_t, 4.3) < 0.14:
		lid = 0.1  # a slow blink
	_eye_mat.emission_energy_multiplier = eye
	for e in _eyes:
		e.scale.y = lerpf(e.scale.y, float(e.get_meta("open")) * lid, 0.25)
	# Bone claws shut over the heart; spent, they fall open.
	var grip := 0.95 if spent else (-0.10 if _state == TELL else sin(_t * 1.6) * 0.05)
	for c in _claws:
		c.rotation.y = lerpf(c.rotation.y, float(c.get_meta("side")) * grip, 0.14)
	for i in _tendrils.size():
		var tnd := _tendrils[i]
		tnd.rotation.z = float(tnd.get_meta("base")) + sin(_t * 1.5 + i * 1.1) * (0.08 if spent else 0.2)


static func _orb_mesh() -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = 0.3
	s.height = 0.6
	s.radial_segments = 28
	s.rings = 14
	return s


## A breaking crest of shadow: hooked blades leaning the way it runs.
static func _wave_mesh(dir: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	for i in 6:
		var u := i / 5.0
		var tall := [0.45, 0.78, 1.05, 0.9, 0.62, 0.4][i] as float
		var x := dir * lerpf(-0.55, 0.38, u)
		var z := [0.3, -0.25, 0.1, 0.32, -0.2, 0.15][i] as float
		var blade := Sculpt.tube([Vector3(x - dir * 0.12, -0.5, z), Vector3(x, -0.45 + tall * 0.5, z),
			Vector3(x + dir * 0.14, -0.45 + tall * 0.88, z), Vector3(x + dir * (0.24 + tall * 0.18), -0.45 + tall * 0.86, z)],
			[0.17, 0.13, 0.07, 0.008], i + 2, 8, 0.07)
		st.append_from(blade, 0, Transform3D())
	return st.commit()


func _build() -> void:
	_body = Node3D.new()
	add_child(_body)
	var violet := Vector3(0.85, 0.3, 1.35)
	var veil := Sculpt.hide({"threat": 0.45, "dark": Color("0b0718"), "light": Color("38246a"), "sheen": Color("9a78e6"),
		"glow_color": violet, "glow": 0.55, "veins": 0.5, "gloss": 0.35, "detail": 1.1, "hem": 1.0})
	var flesh := Sculpt.hide({"threat": 0.45, "dark": Color("0b0718"), "light": Color("33225c"), "sheen": Color("9a78e6"),
		"glow_color": violet, "glow": 0.5, "gloss": 0.5, "detail": 2.0, "sway": 0.75})
	var bone := Sculpt.hide({"dark": Color("2b2547"), "light": Color("7d74a6"), "sheen": Color("d9ccff"),
		"glow_color": violet, "glow": 0.8, "gloss": 0.7, "detail": 2.4})
	_eye_mat = StandardMaterial3D.new()
	_eye_mat.albedo_color = Color(0.5, 0.1, 0.2)
	_eye_mat.emission_enabled = true
	_eye_mat.emission = EYE
	_heart = Sculpt.ember(crystal_color, 0.7)
	_orb_mat = ShaderMaterial.new()
	_orb_mat.shader = preload("res://shaders/shadow_orb.gdshader")
	_wave_mat = Sculpt.hide({"dark": Color("12082a"), "light": Color("4a2a86"), "sheen": Color("c79aff"),
		"glow_color": violet, "glow": 0.7, "veins": 0.8, "gloss": 0.6, "detail": 2.2})

	_veil_mat = ShaderMaterial.new()
	_veil_mat.shader = preload("res://shaders/shadow_veil.gdshader")
	var silk := QuadMesh.new()
	silk.size = Vector2(17.0, 11.0)
	_veil = Sculpt.part(self, silk, _veil_mat, Vector3(0.0, 1.9, -1.7))
	_veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Sculpt.halo(_body, Vector3(0.0, R, -1.2), 7.0, Color(0.32, 0.12, 0.62, 0.42))
	# A hooded shroud, folded from the crown down and torn to rags at the hem.
	var shape: Array[Vector2] = [Vector2(0.02, 2.86), Vector2(0.46, 2.74), Vector2(0.84, 2.36), Vector2(1.02, 1.94),
		Vector2(1.16, 1.42), Vector2(1.30, 0.86), Vector2(1.36, 0.34), Vector2(1.18, -0.12), Vector2(0.98, -0.62)]
	for layer in 2:
		var shrink := 1.0 - layer * 0.17
		Sculpt.part(_body, Sculpt.sheet(56, 72, func(u: float, v: float) -> Vector3:
			var k := u * (shape.size() - 1)
			var i := mini(int(k), shape.size() - 2)
			var p := shape[i].cubic_interpolate(shape[i + 1], shape[maxi(i - 1, 0)], shape[mini(i + 2, shape.size() - 1)], k - i)
			var a := -v * TAU  # so its outside faces out
			var fold := (0.085 * sin(a * 9.0 + u * 2.6 + layer) + 0.05 * sin(a * 5.0 - u * 3.4)) * smoothstep(0.10, 0.75, u)
			var r := p.x * (1.0 + fold) * shrink
			# The chest is hollow: the heart sits in it.
			var chest := Vector2(cos(a) * p.x, p.y - 1.22).length()
			var dent := smoothstep(0.62, 0.25, chest) * 0.5 if sin(a) > 0.0 else 0.0
			return Vector3(cos(a) * r, p.y - layer * 0.12, sin(a) * r * 0.94 - dent),
			func(u: float, v: float) -> Color:
				var fold := sin(-v * TAU * 9.0 + u * 2.6 + layer)
				return Color(0.0, smoothstep(0.7, 1.0, fold) * 0.4 * smoothstep(0.15, 0.6, u), smoothstep(0.62, 1.0, u)), true), veil)

	# The heart, clasped by four pairs of bone claws.
	Sculpt.part(_body, Sculpt.stone(Vector3(0.86, 0.96, 0.78), 9, 0.95, 0.12), _heart, Vector3(0.0, 1.22, R * 0.62))
	_flare = Sculpt.halo(_body, Vector3(0.0, 1.22, R + 0.25), 3.6, Color(0.7, 0.26, 1.1, 0.26))
	_flare.hide()
	for i in 4:
		for side: float in [-1.0, 1.0]:
			var claw := Node3D.new()
			var y := 1.70 - i * 0.31
			var wide := [0.62, 0.74, 0.72, 0.58][i] as float
			claw.position = Vector3(side * wide, y, R * 0.60)
			claw.set_meta("side", side)
			_body.add_child(claw)
			Sculpt.part(claw, Sculpt.tube([Vector3(side * 0.12, 0.06, -0.12), Vector3(side * 0.02, 0.05, 0.24), Vector3(-side * wide * 0.5, 0.0, 0.42),
				Vector3(-side * (wide - 0.07), -0.10, 0.36)], [0.09, 0.075, 0.05, 0.010], i * 2 + 1, 8, 0.05), bone)
			_claws.append(claw)

	# A bone mask with three slit eyes.
	Sculpt.part(_body, Sculpt.sheet(18, 22, func(u: float, v: float) -> Vector3:
		var a := v * 2.0 - 1.0
		var half := 0.60 * pow(sin(PI * (0.10 + 0.74 * u)), 0.8)
		var y := 2.72 - 0.86 * u - 0.07 * a * a
		var brow := 0.07 * exp(-pow((u - 0.34) * 9.0, 2.0)) * (0.4 + absf(a))
		return Vector3(half * a, y, 0.74 + 0.22 * sin(PI * u * 0.9) - 0.46 * a * a * half + brow),
		func(u: float, v: float) -> Color:
			return Color(0.0, smoothstep(0.8, 1.0, absf(v * 2.0 - 1.0)), 0.0)), bone)
	for i in 3:
		var a := i - 1
		var at := Vector3(a * 0.30, 2.30 + (0.13 if a == 0 else 0.0), 0.965 - absf(a) * 0.055)
		var tilt := Vector3(0, a * 0.35, a * 0.42)
		var socket := Sculpt.part(_body, ShadeEnemy._sphere(0.17), Sculpt.hide({"dark": Color("050309"), "light": Color("0a0614"),
			"sheen": Color("3a2a5c"), "gloss": 0.0}), at, tilt)
		socket.scale = Vector3(0.72, 1.12, 0.3) if a == 0 else Vector3(1.12, 0.66, 0.3)
		var eye := Sculpt.part(_body, ShadeEnemy._sphere(0.105), _eye_mat, at + Vector3(a * 0.01, 0, 0.045), tilt)
		eye.scale = Vector3(0.58, 1.2, 0.4) if a == 0 else Vector3(1.25, 0.55, 0.4)
		eye.set_meta("open", eye.scale.y)
		_eyes.append(eye)

	# A crown of thorny antlers.
	for i in 3:
		for side: float in [-1.0, 1.0]:
			var out := side * (0.26 + i * 0.24)
			var tall := [0.98, 0.74, 0.46][i] as float
			var root := Vector3(out, 2.70 - i * 0.17, 0.1 - i * 0.1)
			var tip := root + Vector3(side * (0.12 + i * 0.30), tall, -0.1)
			var knee := root + Vector3(side * (0.24 + i * 0.26), tall * 0.42, -0.02)
			Sculpt.part(_body, Sculpt.tube([root - Vector3(side * 0.05, 0.14, 0), knee, tip], [0.10, 0.07, 0.008], i + 5, 8, 0.07), bone)
			if i < 2:
				Sculpt.part(_body, Sculpt.tube([knee, knee + Vector3(side * 0.24, 0.12, 0.05), knee + Vector3(side * 0.32, 0.36, 0.08)],
					[0.05, 0.035, 0.006], i + 8, 7, 0.06), bone)

	# Whipping tentacles under the hem.
	for i in 9:
		var a := lerpf(-1.15, 1.15, i / 8.0)
		var pivot := Node3D.new()
		pivot.position = Vector3(sin(a) * R * 0.72, 0.42, 0.35 if i % 2 == 0 else -0.35)
		pivot.rotation.z = a * 0.55
		pivot.set_meta("base", a * 0.55)
		_body.add_child(pivot)
		var len := 1.55 + (i * 5 % 4) * 0.22
		var bend := (0.3 if i % 2 == 0 else -0.3) + a * 0.12
		Sculpt.part(pivot, Sculpt.tube([Vector3.ZERO, Vector3(bend * 0.5, -len * 0.33, 0), Vector3(-bend * 0.35, -len * 0.68, 0),
			Vector3(bend * 0.8, -len, 0)], [0.19, 0.14, 0.075, 0.010], i + 1, 9, 0.07), flesh)
		_tendrils.append(pivot)


func _sfx(sound: String, vol: float, pitch: float) -> void:
	if has_node("/root/SFX"):
		get_node("/root/SFX").play(sound, vol, pitch)

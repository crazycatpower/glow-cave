class_name Critter
extends Node3D
## Small harmless cave animals that notice the slime. Fauna places them from the map.
##
##   SNAIL    光蝸牛   creeps along a floor; tucks into its shell when the slime comes close
##   MOTHS    夜蛾群   flutter around one spot; scatter when the slime comes close
##   FISH     光魚     school in a pool; dart away from the slime
##   BEETLE   晶甲蟲   scurry about; creep closer when the slime holds still, bolt
##                     and hide when it rushes at them
##   DRIFTER  浮游孢靈 float in the air; drift after the slime, but never far from home
##
## They live just behind the play line (z < 0), so the slime passes in front of them.

enum Kind { SNAIL, MOTHS, FISH, BEETLE, DRIFTER }

const ACTIVE_RANGE := 30.0

var kind: int = Kind.SNAIL
var color := Color(0.4, 1.2, 1.1)
## Floor run (SNAIL, BEETLE) or pool (FISH) the animal keeps to, in world x / y.
var x_min := 0.0
var x_max := 0.0
var y_min := 0.0
var y_max := 0.0

var _player: Node3D
var _t := 0.0
var _home := Vector3.ZERO
var _dir := 1.0
var _hide := 0.0
var _calm_t := 0.0
var _timer := 0.0
var _state := 0
var _target_x := 0.0
var _scatter := 0.0
var _vel := Vector3.ZERO
var _body: Node3D
var _soft: Array[Node3D] = []        # parts that tuck away (snail foot and eyes)
var _glow: StandardMaterial3D
var _members: Array[Node3D] = []     # moths / fish
var _member_data: Array[Dictionary] = []


func _ready() -> void:
	_home = global_position
	_t = randf() * 50.0
	_target_x = global_position.x
	_body = Node3D.new()
	add_child(_body)
	match kind:
		Kind.SNAIL:
			_build_snail()
			scale = Vector3.ONE * 1.5
		Kind.MOTHS:
			_build_swarm(5, true)
		Kind.FISH:
			_build_swarm(clampi(int((x_max - x_min) / 3.0), 1, 4), false)
		Kind.BEETLE:
			_build_beetle()
			scale = Vector3.ONE * 1.5
		Kind.DRIFTER:
			_build_drifter()


func _process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
		if _player == null:
			return
	var ppos := _player.global_position + Vector3(0.0, 0.5, 0.0)
	if ppos.distance_squared_to(_home) > ACTIVE_RANGE * ACTIVE_RANGE:
		return
	_t += delta
	match kind:
		Kind.SNAIL:
			_snail(delta, ppos)
		Kind.MOTHS:
			_moths(delta, ppos)
		Kind.FISH:
			_fish(delta, ppos)
		Kind.BEETLE:
			_beetle(delta, ppos)
		Kind.DRIFTER:
			_drifter(delta, ppos)


func _player_speed() -> float:
	return (_player as CharacterBody3D).velocity.length() if _player is CharacterBody3D else 0.0


# ------------------------------------------------------------------ behaviour

func _snail(delta: float, ppos: Vector3) -> void:
	var near := ppos.distance_to(global_position) < 2.8
	if near:
		_calm_t = 0.0
	else:
		_calm_t += delta
	# Tucks in at once, and only comes out after the slime has kept away a while.
	var want := 1.0 if near or (_hide > 0.5 and _calm_t < 1.8) else 0.0
	_hide = move_toward(_hide, want, delta * 4.0)
	for p in _soft:
		p.scale = Vector3.ONE * maxf(1.0 - _hide, 0.01)
	_glow.emission_energy_multiplier = lerpf(1.1, 0.25, _hide)
	if _hide < 0.05:
		global_position.x += _dir * 0.22 * delta
		if global_position.x > x_max - 0.3 or global_position.x < x_min + 0.3:
			_dir = -_dir
			global_position.x = clampf(global_position.x, x_min + 0.3, x_max - 0.3)
	_body.scale.x = _dir
	_body.position.y = sin(_t * 2.0) * 0.008 * (1.0 - _hide)


func _moths(delta: float, ppos: Vector3) -> void:
	if ppos.distance_to(_home) < 3.5:
		if _scatter < 0.5:
			for d in _member_data:
				var away := (d.pos as Vector3) - ppos
				away.z = 0.0
				d.flee = (away.normalized() + Vector3(randf_range(-0.6, 0.6), randf_range(0.4, 1.2), randf_range(-0.5, 0.2))).normalized()
		_scatter = 1.0
	else:
		_scatter = move_toward(_scatter, 0.0, delta * 0.35)
	for i in _members.size():
		var m := _members[i]
		var d := _member_data[i]
		var ph: float = d.ph
		var orbit := Vector3(sin(_t * 0.7 + ph) * 1.4, sin(_t * 1.13 + ph * 2.0) * 0.6, cos(_t * 0.53 + ph) * 0.7 - 0.9)
		var target := _home + orbit + (d.flee as Vector3) * 4.5 * smoothstep(0.0, 0.4, _scatter)
		var k := 1.0 - exp(-(7.0 if _scatter > 0.6 else 2.5) * delta)
		d.pos = (d.pos as Vector3).lerp(target, k)
		m.global_position = d.pos
		var flap := sin(_t * (34.0 if _scatter > 0.3 else 22.0) + ph * 5.0) * 0.9
		(m.get_child(0) as Node3D).rotation.y = flap
		(m.get_child(1) as Node3D).rotation.y = -flap


func _fish(delta: float, ppos: Vector3) -> void:
	for i in _members.size():
		var f := _members[i]
		var d := _member_data[i]
		var pos: Vector3 = d.pos
		var vx: float = d.vx
		var to_p := pos - ppos
		if to_p.length() < 3.0:
			d.panic = 1.2
			vx = 3.6 * (1.0 if to_p.x >= 0.0 else -1.0)
		d.panic = maxf(float(d.panic) - delta, 0.0)
		if float(d.panic) <= 0.0:
			vx = move_toward(vx, signf(vx) * 0.8, delta * 2.0)
		pos.x += vx * delta
		pos.y = clampf(float(d.y0) + sin(_t * 0.9 + float(d.ph)) * 0.25, y_min + 0.25, y_max - 0.25)
		if pos.x > x_max - 0.4 or pos.x < x_min + 0.4:
			vx = -vx
			pos.x = clampf(pos.x, x_min + 0.4, x_max - 0.4)
		d.pos = pos
		d.vx = vx
		f.global_position = pos
		f.scale.x = signf(vx) if vx != 0.0 else 1.0
		(f.get_child(1) as Node3D).rotation.y = sin(_t * (18.0 if float(d.panic) > 0.0 else 7.0) + float(d.ph)) * 0.5


func _beetle(delta: float, ppos: Vector3) -> void:
	var dx := ppos.x - global_position.x
	var dist := Vector2(dx, ppos.y - global_position.y).length()
	var pspeed := _player_speed()
	_timer -= delta
	if dist < 4.0 and pspeed > 3.0 and _state != 3:
		_state = 3  # bolt away from the slime, then hide flat
		_target_x = x_min + 0.3 if dx > 0.0 else x_max - 0.3
		_timer = 2.5
	match _state:
		0:  # idle
			if dist < 6.0 and pspeed < 0.6 and absf(dx) > 1.5:
				_state = 2
			elif _timer <= 0.0:
				_state = 1
				_target_x = randf_range(x_min + 0.3, x_max - 0.3)
				_timer = 3.0
		1:  # scurry
			if _step_to(_target_x, 2.2, delta) or _timer <= 0.0:
				_state = 0
				_timer = randf_range(1.0, 3.0)
		2:  # curious: creep up to the still slime
			if pspeed > 0.6 or dist > 7.0:
				_state = 0
			else:
				_step_to(ppos.x - signf(dx) * 1.4, 0.6, delta)
		3:  # flee and hide
			_step_to(_target_x, 4.2, delta)
			if _timer <= 0.0:
				_state = 0
				_timer = 1.0
	var hide_want := 1.0 if _state == 3 and absf(global_position.x - _target_x) < 0.2 else 0.0
	_hide = move_toward(_hide, hide_want, delta * 5.0)
	_body.scale = Vector3(_dir, lerpf(1.0, 0.45, _hide), 1.0)
	_glow.emission_energy_multiplier = lerpf(0.9, 0.2, _hide)


## Walks toward x along the floor run; true once there.
func _step_to(x: float, speed: float, delta: float) -> bool:
	x = clampf(x, x_min + 0.3, x_max - 0.3)
	var d := x - global_position.x
	if absf(d) < 0.05:
		return true
	_dir = signf(d)
	global_position.x = move_toward(global_position.x, x, speed * delta)
	_body.position.y = absf(sin(_t * 26.0)) * 0.02
	return false


func _drifter(delta: float, ppos: Vector3) -> void:
	var target := _home + Vector3(sin(_t * 0.4) * 0.8, sin(_t * 0.7) * 0.4, 0.0)
	if ppos.distance_to(_home) < 9.0:
		var follow := ppos + Vector3(-1.2 * signf(ppos.x - _home.x + 0.01), 2.3, -1.4)
		var off := follow - _home
		target = _home + off.limit_length(8.0) + Vector3(0.0, sin(_t * 1.3) * 0.25, 0.0)
	var want := (target - global_position).limit_length(1.6)
	_vel = _vel.lerp(want, 1.0 - exp(-1.5 * delta))
	global_position += _vel * delta
	_body.scale = Vector3(1.0 + sin(_t * 2.4) * 0.08, 1.0 - sin(_t * 2.4) * 0.1, 1.0 + sin(_t * 2.4) * 0.08)
	for i in _members.size():
		_members[i].rotation.z = sin(_t * 1.8 + i * 1.3) * 0.25 - _vel.x * 0.15


# ------------------------------------------------------------------ looks

func _emissive(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r * 0.3, col.g * 0.3, col.b * 0.3)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.roughness = 0.4
	return m


func _mesh(mesh: Mesh, mat: Material, pos := Vector3.ZERO, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent else _body).add_child(mi)
	return mi


static func _sphere(r: float, h := -1.0) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = h if h > 0.0 else r * 2.0
	s.radial_segments = 10
	s.rings = 5
	return s


func _build_snail() -> void:
	_glow = _emissive(color, 1.1)
	var flesh := _emissive(Color(color.r * 0.5, color.g * 0.6, color.b * 0.6), 0.25)
	var shell := _mesh(_sphere(0.15, 0.26), _glow, Vector3(-0.02, 0.15, 0.0))
	shell.rotation.z = 0.35
	var foot := Node3D.new()
	_body.add_child(foot)
	var cap := CapsuleMesh.new()
	cap.radius = 0.055
	cap.height = 0.42
	var foot_mi := _mesh(cap, flesh, Vector3(0.04, 0.05, 0.0), foot)
	foot_mi.rotation.z = PI * 0.5
	for zz in [-0.03, 0.03]:
		var stalk := CylinderMesh.new()
		stalk.top_radius = 0.008
		stalk.bottom_radius = 0.014
		stalk.height = 0.14
		var st := _mesh(stalk, flesh, Vector3(0.2, 0.14, zz), foot)
		st.rotation.z = -0.4
		_mesh(_sphere(0.018), _emissive(Color(1.2, 1.4, 1.0), 1.5), Vector3(0.23, 0.21, zz), foot)
	_soft.append(foot)


func _build_beetle() -> void:
	_glow = FX.crystal_material(color, 0.9, 1.0)
	_glow.emission_enabled = true
	_glow.emission = color
	_glow.emission_energy_multiplier = 0.9
	var shell := _mesh(_sphere(0.14, 0.14), _glow, Vector3(0.0, 0.07, 0.0))
	shell.scale = Vector3(1.25, 1.0, 0.9)
	var dark := _emissive(Color(0.05, 0.08, 0.12), 0.0)
	_mesh(_sphere(0.06), dark, Vector3(0.17, 0.05, 0.0))
	for zz in [-0.05, 0.05]:
		var ant := CylinderMesh.new()
		ant.top_radius = 0.004
		ant.bottom_radius = 0.008
		ant.height = 0.16
		var a := _mesh(ant, dark, Vector3(0.24, 0.11, zz))
		a.rotation.z = -0.9
	for i in 3:
		for zz in [-0.09, 0.09]:
			var leg := CylinderMesh.new()
			leg.top_radius = 0.006
			leg.bottom_radius = 0.006
			leg.height = 0.11
			var l := _mesh(leg, dark, Vector3(-0.08 + i * 0.08, 0.03, zz))
			l.rotation.x = signf(zz) * 0.9


func _build_drifter() -> void:
	var bell_mat := _emissive(color, 1.2)
	bell_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bell_mat.albedo_color.a = 0.65
	bell_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var bell := SphereMesh.new()
	bell.radius = 0.28
	bell.height = 0.28
	bell.is_hemisphere = true
	bell.radial_segments = 14
	bell.rings = 5
	_mesh(bell, bell_mat)
	_mesh(_sphere(0.08), _emissive(Color(color.r * 1.3, color.g * 1.3, color.b * 1.3), 2.0), Vector3(0.0, 0.06, 0.0))
	var strand_mat := _emissive(color, 0.6)
	strand_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in 5:
		var pivot := Node3D.new()
		pivot.position = Vector3(cos(i * 1.26) * 0.16, 0.0, sin(i * 1.26) * 0.12)
		_body.add_child(pivot)
		var q := QuadMesh.new()
		q.size = Vector2(0.025, randf_range(0.5, 0.9))
		_mesh(q, strand_mat, Vector3(0.0, -q.size.y * 0.5, 0.0), pivot)
		_members.append(pivot)


## Moths (wings flap about their body) or fish (a body and a tail fin).
func _build_swarm(n: int, moths: bool) -> void:
	var col_mat := _emissive(color, 0.9 if moths else 1.0)
	col_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if moths:
		col_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		col_mat.albedo_color.a = 0.8
	for i in n:
		var m := Node3D.new()
		add_child(m)
		var d := {"ph": randf() * TAU, "pos": global_position, "flee": Vector3.ZERO}
		if moths:
			for side in [-1.0, 1.0]:
				var wing := Node3D.new()
				m.add_child(wing)
				var q := QuadMesh.new()
				q.size = Vector2(0.13, 0.1)
				_mesh(q, col_mat, Vector3(side * 0.065, 0.0, 0.0), wing)
			_mesh(_sphere(0.022, 0.08), col_mat, Vector3.ZERO, m)
		else:
			var body := _sphere(0.09)
			var b := _mesh(body, col_mat, Vector3.ZERO, m)
			b.scale = Vector3(1.8, 0.8, 0.6)
			var tail := Node3D.new()
			tail.position = Vector3(-0.15, 0.0, 0.0)
			m.add_child(tail)
			var q := QuadMesh.new()
			q.size = Vector2(0.14, 0.12)
			_mesh(q, col_mat, Vector3(-0.06, 0.0, 0.0), tail)
			# Swap so child 1 is the tail (child 0 the body).
			m.move_child(tail, 1)
			d.pos = Vector3(randf_range(x_min + 0.5, x_max - 0.5), randf_range(y_min + 0.3, y_max - 0.3), randf_range(-1.6, 1.6))
			d.y0 = (d.pos as Vector3).y
			d.vx = 0.8 * (1.0 if randf() < 0.5 else -1.0)
			d.panic = 0.0
		m.global_position = d.pos
		_members.append(m)
		_member_data.append(d)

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
var _glow: ShaderMaterial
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
	_glow.set_shader_parameter("glow", lerpf(0.85, 0.15, _hide))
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
		f.scale.x = float(d.big) * (signf(vx) if vx != 0.0 else 1.0)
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
	_glow.set_shader_parameter("glow", lerpf(0.85, 0.15, _hide))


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

func _emissive(col: Color, energy: float) -> ShaderMaterial:
	return Sculpt.lit(Color(col.r, col.g, col.b) * 0.55, energy * 0.55, 0.22, 0.6)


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


## Its own colour at full strength, however bright the palette entry is.
func _hue(value := 1.0, sat := 1.0) -> Color:
	var m := maxf(color.r, maxf(color.g, color.b))
	var col := Color(color.r / m, color.g / m, color.b / m)
	return Color.from_hsv(col.h, clampf(col.s * sat, 0.0, 1.0), value)


func _shell_material(detail: float) -> ShaderMaterial:
	return Sculpt.material({"stone_dark": _hue(0.16, 0.9), "stone_light": _hue(0.62, 0.7), "glow_color": _hue(),
		"glow": 0.85, "veins": 0.8, "moss": 0.0, "detail": detail})


func _flesh() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = _hue(0.42, 0.55)
	m.emission_enabled = true
	m.emission = _hue(0.14)
	m.rim_enabled = true
	m.rim = 0.7
	m.roughness = 0.35
	return m


func _build_snail() -> void:
	_glow = _shell_material(7.0)
	# The shell coils outward from its middle and opens over the foot.
	var pts: Array[Vector3] = []
	var radii: Array[float] = []
	for i in 23:
		var k := i / 22.0
		var a := -1.5 - k * TAU * 2.1
		var r := 0.012 + 0.125 * pow(k, 1.35)
		pts.append(Vector3(cos(a) * r, sin(a) * r, 0.055 * (1.0 - k)))
		radii.append(0.02 + 0.062 * pow(k, 1.2))
	var shell := _mesh(Sculpt.tube(pts, radii, 3, 10, 0.022), _glow, Vector3(-0.03, 0.19, 0.0))
	shell.rotation = Vector3(0.0, 0.25, 0.25)
	var flesh := _flesh()
	var foot := Node3D.new()
	_body.add_child(foot)
	var body: Array[Vector3] = [Vector3(-0.27, 0.01, 0), Vector3(-0.12, 0.035, 0), Vector3(0.06, 0.045, 0),
		Vector3(0.18, 0.075, 0), Vector3(0.245, 0.135, 0), Vector3(0.262, 0.17, 0)]
	var thick: Array[float] = [0.006, 0.04, 0.055, 0.05, 0.043, 0.012]
	_mesh(Sculpt.tube(body, thick, 1, 8, 0.03), flesh, Vector3.ZERO, foot)
	for zz: float in [-0.028, 0.028]:
		var stalk: Array[Vector3] = [Vector3(0.235, 0.15, zz * 0.6), Vector3(0.265, 0.2, zz), Vector3(0.285, 0.25, zz * 1.5)]
		var r: Array[float] = [0.012, 0.008, 0.006]
		_mesh(Sculpt.tube(stalk, r, 1, 5, 0.03), flesh, Vector3.ZERO, foot)
		_mesh(_sphere(0.014), _emissive(Color(0.9, 1.0, 0.8), 0.8), Vector3(0.287, 0.257, zz * 1.5), foot)
	_soft.append(foot)


func _build_beetle() -> void:
	_glow = _shell_material(6.0)
	for side: float in [-1.0, 1.0]:  # two wing cases with a seam between them
		var wing_case := _mesh(Sculpt.stone(Vector3(0.36, 0.2, 0.15), 4, 1.0, 0.0), _glow, Vector3(-0.03, 0.1, side * 0.058))
		wing_case.rotation = Vector3(side * 0.28, side * 0.1, 0.06)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color("16242f")
	dark.roughness = 0.35
	dark.rim_enabled = true
	_mesh(Sculpt.stone(Vector3(0.14, 0.14, 0.2), 6, 1.0, 0.0), dark, Vector3(0.14, 0.085, 0.0))
	_mesh(Sculpt.stone(Vector3(0.1, 0.09, 0.12), 7, 1.0, 0.0), dark, Vector3(0.22, 0.07, 0.0))
	for zz: float in [-1.0, 1.0]:
		_mesh(_sphere(0.013), _emissive(_hue(), 0.8), Vector3(0.255, 0.09, zz * 0.04))
		var horn: Array[Vector3] = [Vector3(0.25, 0.1, zz * 0.02), Vector3(0.32, 0.16, zz * 0.05), Vector3(0.39, 0.16, zz * 0.09)]
		var r: Array[float] = [0.008, 0.006, 0.004]
		_mesh(Sculpt.tube(horn, r, 1, 5, 0.04), dark)
		for i in 3:
			var x := -0.12 + i * 0.11
			var leg: Array[Vector3] = [Vector3(x, 0.07, zz * 0.07), Vector3(x + (i - 1) * 0.04, 0.09, zz * 0.15),
				Vector3(x + (i - 1) * 0.09, 0.0, zz * 0.2)]
			var lr: Array[float] = [0.014, 0.01, 0.005]
			_mesh(Sculpt.tube(leg, lr, 1, 5, 0.05), dark)


func _build_drifter() -> void:
	var bell: Array[Vector2] = [Vector2(0.235, -0.035)]
	for k in 15:  # a round dome, drawn in a little at the hem
		var a := k / 14.0 * PI * 0.5
		bell.append(Vector2(maxf(0.30 * cos(a) - 0.02 * exp(-k * 0.8), 0.002), 0.27 * sin(a)))
	var skin := ShaderMaterial.new()
	skin.shader = preload("res://shaders/jelly.gdshader")
	var tone := _hue(0.95)
	skin.set_shader_parameter("tint", Vector3(tone.r, tone.g, tone.b))
	_mesh(Sculpt.lathe(bell, 40, [], 0.045, 16), skin)
	var heart: Array[Vector2] = [Vector2(0.002, -0.02), Vector2(0.09, 0.03), Vector2(0.1, 0.09), Vector2(0.05, 0.16), Vector2(0.002, 0.18)]
	_mesh(Sculpt.lathe(heart, 20, [], 0.2, 4), _emissive(_hue(0.9, 0.8), 0.55)).scale = Vector3.ONE * 0.8
	for i in 6:
		var pivot := Node3D.new()
		var a := i * TAU / 6.0
		pivot.position = Vector3(cos(a) * 0.19, 0.0, sin(a) * 0.14)
		_body.add_child(pivot)
		var long := randf_range(0.5, 0.95)
		var pts: Array[Vector3] = []
		for k in 6:
			pts.append(Vector3(sin(k * 1.4 + i) * 0.035, -long * k / 5.0, cos(k * 1.1 + i) * 0.03))
		var r: Array[float] = [0.016, 0.011, 0.007, 0.002]
		_mesh(Sculpt.tube(pts, r, i, 5, 0.09), _emissive(_hue(0.8), 0.35), Vector3.ZERO, pivot)
		_members.append(pivot)


## Moths (wings flap about their body) or fish (a body and a tail fin).
func _build_swarm(n: int, moths: bool) -> void:
	var gauze := Sculpt.gauze()
	var skin := _flesh()
	var near := Color(_hue(0.45), 0.9)
	var far := Color(_hue(0.95, 0.7), 0.62)
	for i in n:
		var m := Node3D.new()
		add_child(m)
		var d := {"ph": randf() * TAU, "pos": global_position, "flee": Vector3.ZERO}
		if moths:
			for side: float in [-1.0, 1.0]:
				var wing := Node3D.new()
				m.add_child(wing)
				var fore: Array[Vector2] = [Vector2(side * 0.01, 0.02), Vector2(side * 0.07, 0.085), Vector2(side * 0.15, 0.11), Vector2(side * 0.145, 0.05), Vector2(side * 0.09, 0.005), Vector2(side * 0.01, -0.01)]
				var hind: Array[Vector2] = [Vector2(side * 0.01, 0.0), Vector2(side * 0.09, -0.005), Vector2(side * 0.105, -0.055), Vector2(side * 0.06, -0.09), Vector2(side * 0.01, -0.03)]
				_mesh(Sculpt.fan(Vector2.ZERO, fore, near, far), gauze, Vector3.ZERO, wing)
				_mesh(Sculpt.fan(Vector2.ZERO, hind, near, Color(far, 0.45)), gauze, Vector3(0, 0, -0.004), wing)
			var torso: Array[Vector2] = [Vector2(0.002, -0.06), Vector2(0.011, -0.03), Vector2(0.015, 0.015), Vector2(0.011, 0.045), Vector2(0.002, 0.058)]
			_mesh(Sculpt.lathe(torso, 7), skin, Vector3.ZERO, m)
			m.rotation.z = randf_range(-0.5, 0.5)
		else:
			# Child 0 is the body, child 1 the tail: a slim fish with long trailing fins.
			var spine: Array[Vector3] = [Vector3(-0.24, 0.004, 0), Vector3(-0.12, 0.006, 0), Vector3(0.02, 0.012, 0), Vector3(0.12, 0.006, 0), Vector3(0.20, -0.006, 0)]
			var girth: Array[float] = [0.012, 0.040, 0.066, 0.056, 0.010]
			var b := _mesh(Sculpt.tube(spine, girth, 1, 11, 0.025), _emissive(_hue(0.85), 0.45), Vector3.ZERO, m)
			b.scale.z = 0.55
			var tail := Node3D.new()
			tail.position = Vector3(-0.22, 0.004, 0.0)
			m.add_child(tail)
			var fork: Array[Vector2] = [Vector2(0.02, 0.012), Vector2(-0.07, 0.055), Vector2(-0.17, 0.115), Vector2(-0.25, 0.13), Vector2(-0.16, 0.05), Vector2(-0.10, 0.0), Vector2(-0.15, -0.05), Vector2(-0.22, -0.115), Vector2(-0.15, -0.10), Vector2(-0.06, -0.05), Vector2(0.02, -0.010)]
			_mesh(Sculpt.fan(Vector2(0.03, 0.0), fork, near, Color(far, 0.25)), gauze, Vector3.ZERO, tail)
			var fin: Array[Vector2] = [Vector2(0.08, 0.05), Vector2(0.02, 0.115), Vector2(-0.07, 0.14), Vector2(-0.15, 0.115), Vector2(-0.10, 0.07), Vector2(-0.10, 0.03)]
			_mesh(Sculpt.fan(Vector2(0.0, 0.03), fin, near, Color(far, 0.25)), gauze, Vector3.ZERO, m)
			var under: Array[Vector2] = [Vector2(0.03, -0.045), Vector2(-0.03, -0.12), Vector2(-0.12, -0.105), Vector2(-0.07, -0.03)]
			_mesh(Sculpt.fan(Vector2(0.0, -0.02), under, near, Color(far, 0.2)), gauze, Vector3.ZERO, m)
			var eye := SphereMesh.new()
			eye.radius = 0.013
			eye.height = 0.026
			eye.radial_segments = 8
			eye.rings = 4
			var dark := StandardMaterial3D.new()
			dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			dark.albedo_color = Color(0.01, 0.03, 0.04)
			_mesh(eye, dark, Vector3(0.135, 0.014, 0.026), m)
			m.scale = Vector3.ONE * randf_range(0.8, 1.35)
			d.big = m.scale.x
			d.pos = Vector3(randf_range(x_min + 0.5, x_max - 0.5), randf_range(y_min + 0.3, y_max - 0.3), randf_range(-1.6, 1.6))
			d.y0 = (d.pos as Vector3).y
			d.vx = 0.8 * (1.0 if randf() < 0.5 else -1.0)
			d.panic = 0.0
		m.global_position = d.pos
		_members.append(m)
		_member_data.append(d)

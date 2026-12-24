@tool
class_name WaterPool
extends Node3D
## Natural feathered 3D subterranean cave lake: Voronoi caustic surface waves,
## animated underwater sunbeam curtain, rising bioluminescent micro-bubbles, and 3D splashes.
## The surface is a row of springs: what falls in, climbs out or walks along the bottom sends
## real waves to the banks and back. They sleep as soon as the water is still.

const WATER_SHADER := preload("res://shaders/water_3d.gdshader")
const CURTAIN_SHADER := preload("res://shaders/underwater_curtain.gdshader")
const MOTE_SHADER := preload("res://shaders/soft_mote.gdshader")

@export var size := Vector3(18.5, 4.4, 4.6)
@export var lilies := false

var _mat: ShaderMaterial
var _curtain: ShaderMaterial
var _sig: Array = []
var _h := PackedFloat32Array()  # height of the surface along x, and how fast it moves
var _v := PackedFloat32Array()
var _img: Image
var _tex: ImageTexture
var _awake := 0.0               # seconds the springs still run
var _left := 0.0
var _guest: Node3D              # the slime
var _wet := false
var _was := Vector3.ZERO
var _late: Array[Vector3] = []  # drops still in the air: x, seconds, push

const STEP := 1.0 / 60.0
const PER_M := 5.0              # springs to a metre


func _ready() -> void:
	_rebuild()


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		if [size] != _sig:
			_rebuild()
		return
	_watch(delta)
	for i in range(_late.size() - 1, -1, -1):
		_late[i].y -= delta
		if _late[i].y <= 0.0:
			push(_late[i].x, _late[i].z, 0.18)
			_late.remove_at(i)
	if _awake <= 0.0:
		return
	_awake -= delta
	_left = minf(_left + delta, STEP * 4.0)
	while _left >= STEP:
		_left -= STEP
		_run()
	if _awake <= 0.0:
		_h.fill(0.0)
		_v.fill(0.0)
	_show()


## The slime going in, coming out, and moving about just under the surface.
var _last_splash := -10000
var _last_x := 0.0


func _watch(delta: float) -> void:
	if not is_instance_valid(_guest):
		_guest = get_tree().get_first_node_in_group("player") as Node3D
		if _guest == null:
			return
		_was = _guest.global_position
	var p := _guest.global_position
	var move := (p - _was) / maxf(delta, 0.001)
	_was = p
	if absf(p.x - global_position.x) > size.x * 0.5 + 1.0 or absf(p.y - global_position.y) > size.y * 0.5 + 3.0:
		_wet = false
		return
	var top := global_position.y + size.y * 0.5
	var under := contains_x(p.x) and p.y < top + 0.1 and p.y > top - size.y - 0.5
	if move.length() > 60.0:  # put somewhere else, not swum there
		_wet = under
		return
	if under != _wet:
		_wet = under
		var hard := clampf(absf(move.y) / 9.0, 0.22, 1.25)
		if under:
			splash(p.x, hard)
		elif move.y > 0.5:
			push(p.x, 2.2 * hard, 0.7)
			_spray(p.x, hard * 0.55)
	elif under:
		var near := exp(-maxf(top - p.y - 0.6, 0.0) * 0.55)
		var shove := (absf(move.x) * 0.030 + maxf(move.y, 0.0) * 0.05) * near
		if shove > 0.02:
			push(p.x + signf(move.x) * 0.55, shove, 0.5)
			push(p.x - signf(move.x) * 0.45, -shove * 0.8, 0.5)


## Sets the surface at `x` moving: up for a positive `force`, over about `wide` metres.
func push(x: float, force: float, wide: float) -> void:
	var n := _h.size()
	if n == 0:
		return
	var at := (x - global_position.x + size.x * 0.5) * PER_M
	var reach := wide * PER_M
	for i in range(maxi(0, int(at - reach * 2.5)), mini(n, int(at + reach * 2.5) + 2)):
		var d := (i - at) / reach
		_v[i] += force * exp(-d * d)
	_awake = maxf(_awake, 5.0)


func _run() -> void:
	var n := _h.size()
	for i in n:
		var l := _h[maxi(i - 1, 0)]
		var r := _h[mini(i + 1, n - 1)]
		_v[i] += ((l + r - 2.0 * _h[i]) * 620.0 - _h[i] * 9.0) * STEP
		_v[i] *= 0.985
	for i in n:
		_h[i] = clampf(_h[i] + _v[i] * STEP, -0.55, 0.55)


func _show() -> void:
	_img.set_data(_h.size(), 1, false, Image.FORMAT_RF, _h.to_byte_array())
	_tex.update(_img)


func _rebuild() -> void:
	_sig = [size]
	for c in get_children():
		c.queue_free()

	_mat = ShaderMaterial.new()
	_mat.shader = WATER_SHADER

	# Extend slightly into surrounding rock banks on X (+0.35m) so no corner gap ever appears.
	var n := clampi(int(size.x * PER_M) + 1, 8, 400)
	_h.resize(n)
	_h.fill(0.0)
	_v.resize(n)
	_v.fill(0.0)
	_img = Image.create(n, 1, false, Image.FORMAT_RF)
	_tex = ImageTexture.create_from_image(_img)
	var z_depth := minf(size.z, 4.6)
	var plane := PlaneMesh.new()
	plane.size = Vector2(size.x + 0.35, z_depth)
	plane.subdivide_width = clampi(int(size.x * 4.0), 32, 160)
	plane.subdivide_depth = 12

	var surface := MeshInstance3D.new()
	surface.mesh = plane
	surface.material_override = _mat
	surface.position = Vector3(0.0, size.y * 0.5, -0.15)
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(surface)

	# Animated underwater caustic sunbeam curtain (replaces flat static gradient).
	var curtain_quad := QuadMesh.new()
	curtain_quad.size = Vector2(size.x + 0.2, size.y)
	curtain_quad.subdivide_width = clampi(int(size.x * 4.0), 24, 160)
	curtain_quad.subdivide_depth = 8
	var c_mat := ShaderMaterial.new()
	c_mat.shader = CURTAIN_SHADER
	_curtain = c_mat
	for m: ShaderMaterial in [_mat, c_mat]:
		m.set_shader_parameter("swell", _tex)
		m.set_shader_parameter("span", Vector2(global_position.x - size.x * 0.5, size.x))
	var cm := MeshInstance3D.new()
	cm.mesh = curtain_quad
	cm.material_override = c_mat
	cm.position = Vector3(0.0, 0.0, 0.35)
	cm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cm)

	if lilies:
		_plant_lilies()

	# Gentle rising underwater luminescence bubbles inside the lake.
	if not Engine.is_editor_hint():
		var bub := CPUParticles3D.new()
		var bquad := QuadMesh.new()
		bquad.size = Vector2(0.18, 0.18)
		bub.mesh = bquad
		var bmat := ShaderMaterial.new()
		bmat.shader = MOTE_SHADER
		bmat.set_shader_parameter("tint", Color(0.45, 1.25, 1.35, 0.72))
		bmat.set_shader_parameter("core_sharpness", 5.5)
		bmat.set_shader_parameter("halo_strength", 0.65)
		bub.material_override = bmat
		bub.amount = clampi(int(size.x * 1.4), 12, 36)
		bub.lifetime = 3.6
		bub.preprocess = 3.6
		bub.position = Vector3(0.0, -size.y * 0.25, 0.2)
		bub.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		bub.emission_box_extents = Vector3(size.x * 0.44, size.y * 0.22, 1.2)
		bub.direction = Vector3.UP
		bub.spread = 18.0
		bub.gravity = Vector3(0.0, 0.38, 0.0)
		bub.initial_velocity_min = 0.12
		bub.initial_velocity_max = 0.35
		bub.scale_amount_min = 0.4
		bub.scale_amount_max = 1.05
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.25, 0.85, 1.0])
		ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0)])
		bub.color_ramp = ramp
		add_child(bub)

	# Upward turquoise glow light from the bioluminescent lake onto surrounding rock banks.
	var pool_light := OmniLight3D.new()
	pool_light.light_color = Color(0.25, 0.92, 0.95)
	pool_light.light_energy = 3.2
	pool_light.omni_range = 15.0
	pool_light.omni_attenuation = 1.25
	pool_light.position = Vector3(0.0, size.y * 0.5 + 1.2, 1.0)
	add_child(pool_light)


## Water lilies, all of a pool in one mesh; the shader lets them ride on the waves.
func _plant_lilies() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(global_position.x * 31.0 + global_position.y * 7.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := size.y * 0.5 + 0.06
	var x := -size.x * 0.5 + rng.randf_range(0.7, 1.6)
	var drawn := 0
	while x < size.x * 0.5 - 0.6:
		# A family: a large leaf, smaller ones about it, now and then a flower between them.
		var z := rng.randf_range(-1.7, -0.7) if rng.randf() < 0.7 else rng.randf_range(0.9, 1.5)
		var many := rng.randi_range(1, 3)
		for i in many:
			var at := Vector3(clampf(x + rng.randf_range(-0.75, 0.75) * i, -size.x * 0.5 + 0.5, size.x * 0.5 - 0.5), top, clampf(z + rng.randf_range(-0.4, 0.4) * i, -1.9, 1.6))
			_lily_leaf(st, at, rng.randf_range(0.55, 0.85) * (1.0 if i == 0 else 0.62), rng)
		if rng.randf() < 0.45:
			_lily_flower(st, Vector3(x + rng.randf_range(-0.3, 0.3), top + 0.05, z + 0.12), rng.randf_range(0.34, 0.50), rng)
		drawn += 1
		x += rng.randf_range(1.6, 4.4)
	if drawn == 0:
		return
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/lily.gdshader")
	mat.set_shader_parameter("swell", _tex)
	mat.set_shader_parameter("span", Vector2(global_position.x - size.x * 0.5, size.x))
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)


func _lily_leaf(st: SurfaceTool, at: Vector3, radius: float, rng: RandomNumberGenerator) -> void:
	var own := rng.randf()
	var notch := rng.randf_range(0.0, TAU)
	var lean := Vector3(rng.randf_range(-0.10, 0.10), 0.0, rng.randf_range(0.16, 0.34))  # shows a little of its face
	const SPOKES := 16
	const RINGS: Array[float] = [0.0, 0.55, 0.88, 1.0]
	const LIFT: Array[float] = [0.0, 0.004, 0.035, 0.105]
	var spot := func(i: int, k: int) -> Vector3:
		var a := notch + 0.16 + (TAU - 0.32) * i / SPOKES
		var r: float = RINGS[k] * radius * (1.0 + 0.05 * sin(a * 5.0 + own * 9.0))
		return at + Vector3(cos(a) * r, LIFT[k] * radius * 2.0 + cos(a) * r * lean.x - sin(a) * r * lean.z, sin(a) * r)
	for i in SPOKES:
		for k in 3:
			var a: Vector3 = spot.call(i, k)
			var b: Vector3 = spot.call(i + 1, k)
			var c: Vector3 = spot.call(i + 1, k + 1)
			var d: Vector3 = spot.call(i, k + 1)
			for v: Array in [[a, k, i], [b, k, i + 1], [c, k + 1, i + 1], [a, k, i], [c, k + 1, i + 1], [d, k + 1, i]]:
				var turn: float = notch + 0.16 + (TAU - 0.32) * v[2] / SPOKES
				var steep: float = 0.75 * pow(RINGS[v[1]], 4.0)
				var n := Vector3(-cos(turn) * steep - lean.x, 1.0, -sin(turn) * steep + lean.z).normalized()
				st.set_color(Color(RINGS[v[1]], 0.5, own))
				st.set_normal(n)
				st.set_uv(Vector2(turn, 1.0))
				st.add_vertex(v[0])
	# Its stem, slack, down to the bed.
	var foot := at + Vector3(rng.randf_range(-0.7, 0.7), -size.y + 0.05, rng.randf_range(-0.2, 0.2))
	var bow := rng.randf_range(-0.35, 0.35)
	var last := Vector3.ZERO
	for i in 13:
		var u := i / 12.0
		var p := foot.lerp(at, u) + Vector3(bow * sin(u * PI) + 0.10 * sin(u * 7.0 + own * 6.0) * (1.0 - u) * u * 4.0, 0.0, 0.0)
		if i > 0:
			var v := (i - 1) / 12.0
			var w := 0.022
			for q: Array in [[last, -w, v], [last, w, v], [p, w, u], [last, -w, v], [p, w, u], [p, -w, u]]:
				st.set_color(Color(0.0, 0.0, own))
				st.set_normal(Vector3(q[1] * 20.0, 0.2, 1.0).normalized())
				st.set_uv(Vector2(0.0, q[2]))
				st.add_vertex(q[0] + Vector3(q[1], 0.0, 0.0))
		last = p


func _lily_flower(st: SurfaceTool, at: Vector3, tall: float, rng: RandomNumberGenerator) -> void:
	var own := rng.randf()
	for ring in 3:  # the outer petals lie open, the inner ones stand
		var count: int = [9, 8, 6][ring]
		var open: float = [1.18, 0.78, 0.36][ring]
		var length: float = tall * ([1.0, 1.0, 0.85][ring] as float)
		for i in count:
			var a := TAU * (i + ring * 0.5) / count + own
			var out := Vector3(cos(a), 0.0, sin(a))
			var side := Vector3(-sin(a), 0.0, cos(a))
			var way := func(u: float) -> Vector3:  # curves up toward its point
				var o := open * (1.0 - 0.35 * u)
				return at + (out * sin(o) + Vector3.UP * cos(o)) * length * u
			var n := (out * -cos(open) + Vector3.UP * sin(open)).normalized()
			for k in 4:
				var u0 := k / 4.0
				var u1 := (k + 1) / 4.0
				var w0 := sin(pow(u0, 0.75) * PI) * length * 0.17
				var w1 := sin(pow(u1, 0.75) * PI) * length * 0.17
				var p0: Vector3 = way.call(u0)
				var p1: Vector3 = way.call(u1)
				for v: Array in [[p0, -w0, u0], [p0, w0, u0], [p1, w1, u1], [p0, -w0, u0], [p1, w1, u1], [p1, -w1, u1]]:
					st.set_color(Color(v[2], 1.0, own))
					st.set_normal((n + side * signf(v[1]) * 0.35).normalized())
					st.set_uv(Vector2(0.0, 1.0))
					st.add_vertex(v[0] + side * v[1])


func contains_x(global_x: float) -> bool:
	return absf(global_x - global_position.x) <= size.x * 0.5


## A drop, a pebble, something small.
func ripple(global_x: float) -> void:
	push(global_x, -1.1, 0.22)


## Something the size of the slime falls in.
func splash(global_x: float, strength := 1.0) -> void:
	# One fall is one splash, whoever reports it.
	var now := Time.get_ticks_msec()
	if strength > 0.5:
		if now - _last_splash < 700 and absf(global_x - _last_x) < 2.5:
			return
		_last_splash = now
		_last_x = global_x
	if has_node("/root/SFX"):
		get_node("/root/SFX").play("splash", -1.5 + linear_to_db(clampf(strength, 0.2, 1.0)), randf_range(0.92, 1.08))
	push(global_x, -5.2 * strength, 0.55)
	push(global_x - 1.0, 2.3 * strength, 0.4)
	push(global_x + 1.0, 2.3 * strength, 0.4)
	_spray(global_x, strength)
	# What was thrown up comes down again, a little later and further out.
	for i in int(7.0 * strength):
		_late.append(Vector3(global_x + randf_range(-2.6, 2.6) * strength, randf_range(0.45, 1.1), -randf_range(0.5, 1.2)))
	var under := Vector3(global_x, global_position.y + size.y * 0.5 - 0.6, 0.3)
	FX.burst_3d(get_parent(), under, Color(0.55, 1.2, 1.25, 0.55), int(16 * strength),
		Vector2(0.4, 2.6), Vector3.DOWN, 65.0, 3.4, Vector2(0.5, 1.15), 0.34, true)
	LightWave.send(get_parent(), under, 0.55 * minf(strength, 1.0), 9.0, 1.1)


## A crown: a ring of drops thrown up and outward, and a fine mist in the middle.
func _spray(global_x: float, strength: float) -> void:
	var at := Vector3(global_x, global_position.y + size.y * 0.5, 0.25)
	for side: float in [-1.0, 1.0]:
		FX.burst_3d(get_parent(), at + Vector3(side * 0.4, 0.0, 0.0), Color(0.45, 1.05, 1.15, 0.85), int(13 * strength) + 2,
			Vector2(3.0, 8.6) * sqrt(strength), Vector3(side * 0.62, 1.0, 0.0).normalized(), 15.0, -17.0, Vector2(0.7, 1.7), 0.55, true)
	FX.burst_3d(get_parent(), at, Color(0.5, 1.1, 1.2, 0.5), int(9 * strength) + 1,
		Vector2(2.0, 7.5) * sqrt(strength), Vector3.UP, 20.0, -15.0, Vector2(0.6, 1.4), 0.8, true)

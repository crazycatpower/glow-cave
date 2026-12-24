class_name SlimeVisual
extends Node3D
## 3D jelly slime driven by a real soft body.
##
## The simulation is the 2D position-based-dynamics ring from the 2D version
## (32 points, shape matching + volume + adhesion + terrain projection), run in
## the gameplay plane (z = 0) in "sim pixels" (1 m = 32 px, y down) so every
## tuned constant carries over unchanged. Terrain contact uses 3D raycasts.
## slime_3d.gdshader inflates the simulated outline into a 3D body, so the mesh
## changes shape only from what it actually touches, oozing viscously back.

const SLIME_SHADER := preload("res://shaders/slime_3d.gdshader")
const GROUND_POOL_SHADER := preload("res://shaders/ground_pool.gdshader")

const PX := 32.0                 # sim units per metre
const N := 32
const R := 19.2                  # rest half-size (sim px) -> 1.20 m (60% of one 2.0 m rock block)
const CENTER := Vector2(0, -18.0)  # hitbox centre relative to the feet (sim px, y down)
const SUBSTEPS := 4
# Position-based dynamics: each value is the share of a constraint's error
# corrected per substep.
const S_SHAPE := 0.022       # pull back toward rounded-square rest shape (gooey ooze)
const S_AREA := 0.5          # keep the volume (squashed jelly bulges sideways)
const S_EDGE := 0.25         # skin stretch resistance
const S_ANCHOR := 0.01       # follow the hitbox
const S_ADHESION := 0.35     # pull separating points back to the surface they touched
const ADHESION_BREAK := 11.5  # separation at which a contact tears off into a goo string
const DEFORM_DAMP := 38.0    # viscosity: deformation oozes back instead of springing (1/s)
const VISCOSITY := 0.25      # neighbouring points drag each other along (per substep)
const DAMP := 1.0            # overall air drag (1/s)
const FRICTION := 0.12       # sliding friction on contact (per substep)
const CONTACT_SKIN := 0.35   # points rest this far outside surfaces
const REST_SPEED := 90.0     # separation slower than this counts as resting contact
const MAX_KICK := 1050.0     # largest velocity change fed in per frame
const MAX_STRETCH := 1.8     # no point strays further than this many radii from the centre
const MAX_DRIFT := 19.0      # jelly centroid is kept this close to the hitbox
const STRAND_MAX := 38.0     # goo strings snap beyond this length
const STRAND_LIFE := 0.55

const R_M := R / PX
const DEPTH := 0.55          # half thickness toward the camera (m)

const HARD_FALL := 6.8
const ALARM_START := 7.5
const ALARM_FULL := 13.0
const DAZE_SPEED := 18.75

const GOO := Color(0.28, 0.92, 0.42, 0.85)

# Inputs from the 3D controller (metres, m/s, +Y up).
var vel := Vector3.ZERO
var facing := 1
var on_floor := true
var wall_slide := false
var dashing := false
var ledge := 0.0
var gravity := 87.5
var gravity_dir := Vector2(0.0, 1.0)  # sim space (y down): toward the surface it clings to
## World XY slingshot pull vector (pointing back from launch direction, length 0..1).
var sling_pull := Vector2.ZERO
## 0..1 manual flatten amount when the player holds Down on a floor.
var squish := 0.0
# Form tuning (0 normal, 1 elastic, 2 hard): multipliers on the soft-body constants.
var _shape_mult := 1.0
var _damp_mult := 1.0
var _adh_mult := 1.0
var _form_tween: Tween

# Soft body (sim px, relative to the body origin, y down).
var _o := PackedVector2Array()
var _u := PackedVector2Array()
var _q := PackedVector2Array()  # rest offsets from the centroid (circle of radius R)
var _sim_ok := false
var _last_vel := Vector2.ZERO
var _last_gp := Vector2.ZERO
var _rest_area_signed := 0.0
var _rest_edge := 0.0
var _vol := 1.0
var _centroid := CENTER
var _aspect := Vector2.ONE
var _body_rid := RID()
var _stuck := PackedByteArray()
var _stick_p := PackedVector2Array()
var _stick_n := PackedVector2Array()
var _contact := PackedInt32Array()
var _strands: Array[Vector4] = []  # anchor x, y (world sim px), point index, age
var _ring := PackedVector2Array()  # shader copy, metres, y up
# Pseudopod: the tentacle is the jelly outline itself pulled out toward [member arm_tip].
var arm_on := false
var arm_tip := Vector3.ZERO  # world
var contact_normal := Vector2.ZERO
var arm_wiggle := 0.0  # 0..1 sideways wave while it shoots out
var arm_sag := 0.0     # metres of droop when the rope is slack
var _arm_amt := 0.0
var arm_sucker := true   # round sucker on the end (off when the rope continues around a corner)
var arm_thin := 1.0      # <1 while the goo is stretched taut
var _arm_wave := 1.0     # 0..1 travelling bulge (gulp/contraction), 1 = finished
var _arm_wave_amp := 0.0
var _arm_pulse := 0.0    # sucker swell right after it grips

# Acting / expressions.
var _t := 0.0
var _crawl_phase := 0.0
var _sway := 0.0        # lateral jelly shear-wobble on start/stop (underdamped spring)
var _sway_v := 0.0
var _sway_last_vt := 0.0
var _hop := 0.0  # air bounce: squeeze now, spring open a moment later
var _blink := 0.0
var _next_blink := 2.5
var _wince := 0.0
var _daze := 0.0
var _daze_age := 0.0
var _alarm := 0.0
var _teeter := 0.0
var _idle := 0.0
var _happy := false
var _happy_burst := 0.0
var _ground_hit_valid := false
var _ground_hit_pos := Vector3.ZERO
var _sleepy := false
var _look := 0.0
var _air_top := 0.0
var _was_floor := true

# 3D nodes.
var _body_mesh: MeshInstance3D
var _body_mat: ShaderMaterial
var _core_mesh: MeshInstance3D
var _ground_pool: MeshInstance3D
var _ground_pool_mat: ShaderMaterial
var _core_mat: StandardMaterial3D
var _bubble_nodes: Array[MeshInstance3D] = []
var _bubble_data: Array[Vector4] = []  # x, y, z, radius (relative to the centroid)
var _strand_mesh: ImmediateMesh
var _strand_node: MeshInstance3D

var _face_rig: Node3D
var _eye_l: MeshInstance3D
var _eye_r: MeshInstance3D
var _pupil_l: MeshInstance3D
var _pupil_r: MeshInstance3D
var _glint_l: MeshInstance3D
var _glint_r: MeshInstance3D
var _sclera_mat: StandardMaterial3D
var _pupil_mat: StandardMaterial3D
var _wince_l: Node3D
var _wince_r: Node3D
var _happy_l: MeshInstance3D
var _happy_r: MeshInstance3D

var _face_c := Vector3(0.0, 0.375, 0.0)
var _face_aspect := Vector2.ONE
var _look_2d := Vector2(0.45, 0.0)
## Something worth staring at; its eyes follow it whenever it is not busy.
var wonder: Node3D
## Smoothly tracked surface normal angle in radians (0 = flat floor, ±PI/2 = wall, PI = ceiling).
var _surface_angle := 0.0
var _target_surface_normal := Vector2.UP


func _ready() -> void:
	_set_rest_size(1.0)
	_ring.resize(N)
	_air_top = global_position.y
	var body := get_parent() as CollisionObject3D
	if body:
		_body_rid = body.get_rid()
	_build()


# ---------------------------------------------------------------- API

func _set_rest_size(size_k: float) -> void:
	_vol = size_k
	_q.resize(N)
	# Rounded-square (superellipse) rest silhouette, ~0.9 block wide & tall.
	for i in N:
		var a := TAU * float(i) / float(N)
		var ca := cos(a)
		var sa := sin(a)
		var sx := signf(ca) * pow(absf(ca), 0.58)
		var sy := signf(sa) * pow(absf(sa), 0.58)
		_q[i] = Vector2(sx, sy) * R * size_k
	_rest_area_signed = _area(_q)
	var perim := 0.0
	for i in N:
		perim += _q[i].distance_to(_q[(i + 1) % N])
	_rest_edge = perim / float(N)


func set_surface_normal(n_xy: Vector2) -> void:
	if n_xy.length_squared() > 0.001:
		_target_surface_normal = n_xy.normalized()
	else:
		_target_surface_normal = Vector2.UP


func set_state(v: Vector3, f: int, fl: bool, ws: bool, d: bool, ledge_side: float, g: float) -> void:
	vel = v
	facing = f
	on_floor = fl
	wall_slide = ws
	dashing = d
	ledge = ledge_side
	gravity = g


## Which way the jelly sags: down in the air, into the wall / ceiling it clings to.
func set_gravity_dir(d: Vector3) -> void:
	var g2 := Vector2(d.x, -d.y)
	if g2.length() > 0.01:
		gravity_dir = gravity_dir.lerp(g2.normalized(), 0.35).normalized()


## Small designer impulse on top of the physics: >1 stretches tall, <1 widens.
func squash(amount: float) -> void:
	if not _sim_ok:
		return
	for i in N:
		var n := _q[i] / R
		_u[i] += Vector2(-n.x, n.y) * (amount - 1.0) * 170.0


func kick_lean(_amount: float) -> void:
	pass


## Joyful ^ ^ smile + squish (e.g. when collecting a spirit echo).
func celebrate(duration := 0.58) -> void:
	_happy_burst = maxf(_happy_burst, duration)
	squash(1.22)


## Air bounce: no somersault (it's goo, not a ball) - the jelly squeezes flat,
## then springs open tall a moment later.
func roll() -> void:
	squash(0.55)
	_hop = 0.09


## Directional elastic snap impulse when releasing the slingshot!
func sling_snap(launch_dir_xy: Vector2, power: float) -> void:
	if not _sim_ok:
		return
	var dir_sim := Vector2(launch_dir_xy.x, -launch_dir_xy.y).normalized()
	var perp := Vector2(-dir_sim.y, dir_sim.x)
	var k := 140.0 + 240.0 * power
	for i in N:
		var a := _q[i].dot(dir_sim) / R
		var b := _q[i].dot(perp) / R
		_u[i] += dir_sim * a * k - perp * b * k * 0.45
	_idle = 0.0


## Head hit a ceiling while rising at [param speed] m/s (the shape is physical; this is the face).
func bump(speed: float) -> void:
	_wince = maxf(_wince, 0.28)
	if speed >= DAZE_SPEED:
		if _daze <= 0.0:
			_daze_age = 0.0
		_daze = maxf(_daze, 0.8 + 0.6 * clampf((speed - DAZE_SPEED) / 9.5, 0.0, 1.0))
	_idle = 0.0


func reset_reactions() -> void:
	_air_top = global_position.y
	_alarm = 0.0
	_daze = 0.0
	_wince = 0.0
	_happy_burst = 0.0
	_idle = 0.0
	_sway = 0.0
	_sway_v = 0.0
	_sway_last_vt = 0.0
	_sim_ok = false


# ---------------------------------------------------------------- update

func _process(delta: float) -> void:
	var dt := minf(delta, 1.0 / 30.0)
	_t += dt
	if on_floor and sling_pull.length() < 0.05:
		var crawl_spd := clampf(vel.length() / 4.2, 0.0, 1.3)
		if crawl_spd > 0.08:
			_crawl_phase += dt * (4.5 + crawl_spd * 8.5)
	# Underdamped lateral jelly wobble triggered ONLY when braking / stopping (never on start).
	var g_dir := gravity_dir.normalized()
	var t_dir := Vector2(g_dir.y, -g_dir.x)
	var v_sim := Vector2(vel.x, -vel.y)
	var vt := v_sim.dot(t_dir)
	var dvt := vt - _sway_last_vt
	var braking := absf(vt) < absf(_sway_last_vt) - 0.02
	_sway_last_vt = vt
	if on_floor and braking and sling_pull.length() < 0.05:
		_sway_v -= clampf(dvt * 2.5, -18.0, 18.0)
	_sway_v += (-_sway * 64.0 - _sway_v * 4.4) * dt
	_sway = clampf(_sway + _sway_v * dt, -0.65, 0.65)
	_update_acting(dt)
	if _sim_ok:
		_update_visuals(dt)


## The soft body steps in lockstep with the physics body that drives it.
func _physics_process(delta: float) -> void:
	_simulate(delta)


func _update_acting(dt: float) -> void:
	var gy := global_position.y
	if on_floor:
		if not _was_floor and _air_top - gy > HARD_FALL:
			_wince = maxf(_wince, 0.25)
		_air_top = gy
	else:
		_air_top = gy if wall_slide else maxf(_air_top, gy)
	_was_floor = on_floor
	var falling := _air_top - gy if (not on_floor and vel.y < 0.0) else 0.0
	_alarm = lerpf(_alarm, smoothstep(ALARM_START, ALARM_FULL, falling), 1.0 - exp(-10.0 * dt))

	var still := on_floor and absf(vel.x) < 0.15 and not dashing
	_teeter = move_toward(_teeter, ledge * float(facing) if still else 0.0, dt * 4.0)
	_idle = _idle + dt if (still and ledge == 0.0 and _daze <= 0.0) else 0.0
	var phase := fmod(_idle, 14.0)
	_happy_burst = maxf(_happy_burst - dt, 0.0)
	_happy = (_happy_burst > 0.0) or (_idle > 2.0 and phase >= 3.0 and phase < 5.0)
	_sleepy = _idle > 10.0 and phase >= 10.0 and phase < 13.6
	var look_target := sin((phase - 6.0) * 2.4) if (_idle > 2.0 and phase >= 6.0 and phase < 8.6) else 0.0
	_look = lerpf(_look, look_target, 1.0 - exp(-8.0 * dt))

	if _hop > 0.0:
		_hop -= dt
		if _hop <= 0.0:
			squash(1.45)
	_wince = maxf(_wince - dt, 0.0)
	if _daze > 0.0:
		_daze = maxf(_daze - dt, 0.0)
		_daze_age += dt

	_next_blink -= dt
	if _next_blink <= 0.0:
		_blink = 0.13
		_next_blink = randf_range(2.0, 4.5)
	_blink = maxf(_blink - dt, 0.0)

	for i in _bubble_data.size():
		var b := _bubble_data[i]
		b.y += dt * (0.16 + b.w * 1.6)
		if b.y > R_M * 0.5:
			b = Vector4(randf_range(-0.2, 0.2), -R_M * 0.45, randf_range(-0.16, 0.16), randf_range(0.03, 0.06))
		_bubble_data[i] = b


# ---------------------------------------------------------------- soft body

func _goal(i: int) -> Vector2:
	var q := _q[i]
	var breath := sin(_t * 2.8) * (0.03 if on_floor else 0.0)
	var sx := 1.0 + breath
	var sy := 1.0 - breath
	if _sleepy:
		# Dozing: melts into a soft puddle, slow deep breaths.
		var doze := 0.5 + 0.5 * sin(_t * 1.3)
		sx *= 1.16 + 0.04 * doze
		sy *= 0.8 - 0.04 * doze
	var rot := 0.0
	if _daze > 0.0:
		# Dizzy: the whole jelly wobbles round and round instead of stars over its head.
		var k := clampf(_daze, 0.0, 1.0)
		sx *= 1.0 + 0.09 * k * sin(_daze_age * 9.0)
		sy *= 1.0 - 0.09 * k * sin(_daze_age * 9.0)
		rot += 0.2 * k * sin(_daze_age * 6.5)
	if absf(_teeter) > 0.05:
		# On a ledge edge: nervous quiver, leaning back from the drop.
		rot -= _teeter * (0.1 + 0.05 * sin(_t * 23.0))
		sx *= 1.0 + 0.025 * absf(_teeter) * sin(_t * 31.0)
	q = Vector2(q.x * sx, q.y * sy)
	if _happy:
		rot += sin((fmod(_idle, 14.0) - 3.0) * TAU * 0.8) * 0.18
	if rot != 0.0:
		q = q.rotated(rot * facing)
	var pull_mag := sling_pull.length()
	if pull_mag > 0.02:
		var sp := Vector2(sling_pull.x, -sling_pull.y)
		var pdir := sp / pull_mag
		var pperp := Vector2(-pdir.y, pdir.x)
		var along := q.dot(pdir)
		var across := q.dot(pperp)
		# Stronger elastic deformation: stretch taut along pull / compress flat & wide when charging!
		var p := minf(pull_mag, 1.25)
		along *= (1.0 + p * 0.78)
		across /= (1.0 + p * 0.48)
		if along > 0.0:
			across *= (1.0 - 0.26 * minf(p, 1.0) * clampf(along / R, 0.0, 1.0))
		q = pdir * along + pperp * across
	elif on_floor:
		var g_dir := gravity_dir.normalized()
		var t_dir := Vector2(g_dir.y, -g_dir.x)
		var along := q.dot(t_dir)
		var depth := q.dot(g_dir)  # + = toward surface, - = top dome
		var modified := false
		# Inchworm / peristaltic crawling animation along any surface (floor, slope, wall, ceiling)!
		var crawl_k := clampf(vel.length() / 4.2, 0.0, 1.0)
		if crawl_k > 0.08:
			var stride := sin(_crawl_phase)
			along *= 1.0 + 0.22 * crawl_k * stride
			depth *= 1.0 - 0.18 * crawl_k * stride
			var v_sim := Vector2(vel.x, -vel.y)
			var dir_sign := 1.0 if v_sim.dot(t_dir) >= 0.0 else -1.0
			var back_frac := clampf(-depth / R, 0.0, 1.0)
			var ripple := sin(_crawl_phase - dir_sign * (along / R) * 2.2) * 0.14 * crawl_k * back_frac
			depth -= ripple * R
			along += dir_sign * 0.10 * crawl_k * back_frac * R
			modified = true
		# Manual hold-Down pancake squish: press flat & wide against the floor while conserving volume.
		if squish > 0.01:
			along *= lerpf(1.0, 1.68, squish)
			depth *= lerpf(1.0, 0.36, squish)
			modified = true
		if modified:
			q = t_dir * along + g_dir * depth
	return q


func _reset_sim() -> void:
	_o.resize(N)
	_u.resize(N)
	_stuck.resize(N)
	_stick_p.resize(N)
	_stick_n.resize(N)
	_contact.resize(N)
	for i in N:
		_o[i] = CENTER + _q[i] + Vector2(0, R + CENTER.y - 0.5)
		_u[i] = Vector2.ZERO
		_stuck[i] = 0
		_contact[i] = 0
	_strands.clear()
	_last_vel = _v2(vel)
	_centroid = _centroid_of(_o)
	_face_c = _m3(_centroid)
	_sim_ok = true


static func _v2(v: Vector3) -> Vector2:
	return Vector2(v.x, -v.y) * PX


static func _m3(p: Vector2) -> Vector3:
	return Vector3(p.x / PX, -p.y / PX, 0.0)


func _simulate(dt: float) -> void:
	var gp := _v2(global_position)
	if not _sim_ok or _o.size() != N or gp.distance_to(_last_gp) > 120.0:
		_reset_sim()
	_last_gp = gp

	# In the body's frame the jelly feels gravity minus the body's own
	# acceleration: nothing in free fall (round), gravity at rest (sags),
	# a shove on landings, jumps, dashes and wall / ceiling hits. Uniform on
	# purpose: shape changes come only from contacts.
	var v_now := _v2(vel)
	var accel_dv := v_now - _last_vel
	if on_floor:
		var g_dir := gravity_dir.normalized()
		var t_dir := Vector2(g_dir.y, -g_dir.x)
		var dv_n := g_dir * accel_dv.dot(g_dir)
		var dv_t := t_dir * accel_dv.dot(t_dir)
		var is_braking := absf(v_now.dot(t_dir)) < absf(_last_vel.dot(t_dir))
		accel_dv = dv_n + dv_t * (0.95 if is_braking else 0.25)
	var dv := (gravity_dir * gravity * PX * dt - accel_dv).limit_length(MAX_KICK)
	_last_vel = v_now
	var h := dt / SUBSTEPS
	var ext := dv / SUBSTEPS

	var has_body := _body_rid.is_valid() and is_inside_tree()
	var space := get_world_3d().direct_space_state if has_body else null
	var ray_from := gp + CENTER * (1.0 - squish * 0.45)
	var ray_from3 := _m3(ray_from)
	var q := PhysicsRayQueryParameters3D.new()
	q.exclude = [_body_rid]
	q.hit_back_faces = false
	var prev := PackedVector2Array()
	prev.resize(N)
	var tmp := PackedVector2Array()
	tmp.resize(N)
	var grads := PackedVector2Array()
	grads.resize(N)
	var damp := exp(-DAMP * h)
	var ddamp := exp(-DEFORM_DAMP * _damp_mult * h)
	for step in SUBSTEPS:
		# Predict. Points resting on a surface don't keep sinking into it.
		for i in N:
			prev[i] = _o[i]
			var v := (_u[i] + ext) * damp
			if _contact[i] > 0:
				var wn := (v_now + v).dot(_stick_n[i])
				if wn < 0.0:
					v -= _stick_n[i] * wn
			_u[i] = v
			_o[i] += v * h

		# Shape: ease toward the round goal around the current centroid.
		var c := _centroid_of(_o)
		for i in N:
			_o[i] += (c + _goal(i) - _o[i]) * minf(S_SHAPE * _shape_mult, 0.6)

		# Skin: neighbouring points keep their spacing.
		for i in N:
			var j := (i + 1) % N
			var d := _o[j] - _o[i]
			var l := d.length()
			if l > 0.0001:
				var corr := d / l * (l - _rest_edge) * 0.5 * S_EDGE
				_o[i] += corr
				_o[j] -= corr

		# Volume: area constraint along its gradient.
		var area := _area(_o)
		var gsum := 0.0
		for i in N:
			var pn := _o[(i + 1) % N]
			var pp := _o[(i + N - 1) % N]
			var g := Vector2(pn.y - pp.y, pp.x - pn.x) * 0.5
			grads[i] = g
			gsum += g.length_squared()
		if gsum > 0.0001:
			var lam := -(area - _rest_area_signed) / gsum * S_AREA
			for i in N:
				_o[i] += grads[i] * lam

		# Follow the hitbox (soft), pulled back while loading the slingshot.
		c = _centroid_of(_o)
		var pull_mag := sling_pull.length()
		var anchor_target := CENTER
		if pull_mag > 0.02:
			var sp := Vector2(sling_pull.x, -sling_pull.y)
			var tremble := Vector2(sin(_t * 58.0), cos(_t * 67.0)) * maxf(pull_mag - 0.55, 0.0) * 2.2
			anchor_target += sp * 15.5 + tremble
		elif squish > 0.01:
			anchor_target += gravity_dir.normalized() * (squish * 8.5)
		var anchor_k := S_ANCHOR if pull_mag > 0.02 else 0.022
		var shift := (anchor_target - c) * anchor_k
		var drift := c - anchor_target
		var max_d := MAX_DRIFT if pull_mag > 0.02 else MAX_DRIFT * 0.85
		if drift.length() > max_d:
			shift -= (drift - drift.normalized() * max_d) * 0.5
		var lim := R * (MAX_STRETCH + pull_mag * 0.65 + squish * 0.72)
		for i in N:
			_o[i] += shift
			# Goo stretches, but never into a long comet.
			var d := _o[i] - c - shift
			if d.length() > lim:
				_o[i] -= d.normalized() * (d.length() - lim) * 0.5

		# Adhesion: hold on to the surface last touched until torn off.
		for i in N:
			if _stuck[i] == 1:
				# Same rest offset as the collision projection, so they never tug-of-war.
				var sep := (gp + _o[i] - _stick_p[i]).dot(_stick_n[i]) - CONTACT_SKIN
				if sep > ADHESION_BREAK:
					_stuck[i] = 0
					_spawn_strand(gp + _o[i] - _stick_n[i] * sep, i)
				elif sep > 0.0:
					_o[i] -= _stick_n[i] * sep * S_ADHESION * _adh_mult

		# Terrain: project points back onto the surface.
		if has_body:
			for i in N:
				if _contact[i] > 0:
					_contact[i] -= 1
				# Probe slightly past the point: within the skin counts as touching
				# (contact kept, no correction); only real penetration is pushed out.
				var target := gp + _o[i]
				var dir := (target - ray_from).normalized()
				q.from = ray_from3
				q.to = _m3(target + dir * CONTACT_SKIN * 2.5)
				var hit := space.intersect_ray(q)
				var nrm := Vector2.ZERO
				if not hit.is_empty():
					var n3: Vector3 = hit.normal
					nrm = Vector2(n3.x, -n3.y)
				if nrm.length_squared() < 0.25:
					if _contact[i] == 0:
						_stuck[i] = 0
					continue
				nrm = nrm.normalized()
				var hp := _v2(hit.position)
				if (hp - ray_from).length_squared() < (target - ray_from).length_squared() \
						or (target - hp).dot(nrm) < CONTACT_SKIN * 0.5:
					_o[i] = hp + nrm * CONTACT_SKIN - gp
				_contact[i] = 8
				_stuck[i] = 1
				_stick_p[i] = hp
				_stick_n[i] = nrm

			# Prevent sharp corners / impacts from poking a concave hole into the jelly ring.
			var c_post := _centroid_of(_o)
			var min_r := R * _vol * 0.38
			for i in N:
				var rel_p := _o[i] - c_post
				var rl := rel_p.length()
				if rl < min_r:
					var out_d := rel_p / rl if rl > 0.001 else (_q[i] / maxf(_q[i].length(), 0.001))
					_o[i] = c_post + out_d * min_r
			for _pass in 2:
				for i in N:
					var pa := _o[(i + N - 1) % N]
					var pb := _o[(i + 1) % N]
					var mid := (pa + pb) * 0.5
					var seg := pb - pa
					if seg.length_squared() < 0.0001:
						tmp[i] = _o[i]  # squeezed together: no direction to push in, stay where it is
						continue
					# In sim-px (y down), ring runs clockwise: outward normal is (+seg.y, -seg.x).
					var out_n := Vector2(seg.y, -seg.x).normalized()
					var indent := (_o[i] - mid).dot(out_n)
					if indent < 0.0:
						tmp[i] = _o[i] - out_n * (indent * 0.62)
					else:
						tmp[i] = _o[i]
				for i in N:
					_o[i] = tmp[i]

		# Velocities from the corrected positions, then viscosity.
		var vc := Vector2.ZERO
		for i in N:
			_u[i] = (_o[i] - prev[i]) / h
			vc += _u[i]
		vc /= N
		for i in N:
			tmp[i] = vc + (_u[i] - vc) * ddamp
		for i in N:
			var v := tmp[i] + ((tmp[(i + N - 1) % N] + tmp[(i + 1) % N]) * 0.5 - tmp[i]) * VISCOSITY
			if _contact[i] > 0:
				var n2 := _stick_n[i]
				var t2 := Vector2(-n2.y, n2.x)
				v -= t2 * (v_now + v).dot(t2) * FRICTION
				# Resting contact: the projection's push-out is not a real bounce.
				var wn := (v_now + v).dot(n2)
				if wn < REST_SPEED:
					v -= n2 * wn
			_u[i] = v

	if has_body and space != null:
		var gq := PhysicsRayQueryParameters3D.create(
			global_position + Vector3(_centroid.x / PX, 0.20, 0.0),
			global_position + Vector3(_centroid.x / PX, -8.5, 0.0))
		gq.exclude = [_body_rid]
		var ghit := space.intersect_ray(gq)
		_ground_hit_valid = not ghit.is_empty()
		if _ground_hit_valid:
			_ground_hit_pos = ghit.position

	_centroid = _centroid_of(_o)
	if not _centroid.is_finite() or _centroid.length() > R * 12.0:
		_reset_sim()  # never let one bad step cost the player the slime
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in _o:
		lo = lo.min(p)
		hi = hi.max(p)
	var ext_size := hi - lo
	_aspect = Vector2(clampf(ext_size.x / (2.0 * R), 0.55, 1.8), clampf(ext_size.y / (2.0 * R), 0.55, 1.8))

	# Age goo strings; they thin out and snap, leaving a falling droplet.
	for k in range(_strands.size() - 1, -1, -1):
		var st := _strands[k]
		st.w += dt
		_strands[k] = st
		var tip := gp + _o[int(st.z)]
		if st.w > STRAND_LIFE or tip.distance_to(Vector2(st.x, st.y)) > STRAND_MAX:
			_strands.remove_at(k)
			if has_body:
				var mid := Vector2(st.x, st.y).lerp(tip, 0.5)
				FX.burst_3d(get_parent().get_parent(), Vector3(mid.x / PX, -mid.y / PX, 0.1), GOO,
					2, Vector2(0.3, 1.2), Vector3.DOWN, 30.0, -22.0, Vector2(0.45, 0.7), 0.45, true)


static func _centroid_of(pts: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for p in pts:
		c += p
	return c / pts.size()


static func _area(pts: PackedVector2Array) -> float:
	var s := 0.0
	var n := pts.size()
	for i in n:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		s += a.x * b.y - b.x * a.y
	return s * 0.5


func _spawn_strand(world_anchor: Vector2, index: int) -> void:
	# Only a few at a time, and not right next to an existing one.
	if _strands.size() >= 4:
		return
	for st in _strands:
		if absi(int(st.z) - index) < 3:
			return
	_strands.append(Vector4(world_anchor.x, world_anchor.y, index, 0.0))


# ---------------------------------------------------------------- 3D presentation

func _build() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 128  # dense enough for a long pseudopod to stay smooth
	sphere.rings = 32

	_body_mat = ShaderMaterial.new()
	_body_mat.shader = SLIME_SHADER
	_body_mat.set_shader_parameter("radius", R_M)
	_body_mat.set_shader_parameter("depth", DEPTH)
	_body_mesh = MeshInstance3D.new()
	_body_mesh.mesh = sphere
	_body_mesh.material_override = _body_mat
	# The shader moves vertices far from the unit sphere; keep it from being culled.
	_body_mesh.custom_aabb = AABB(Vector3(-10.0, -10.0, -2.0), Vector3(20.0, 20.0, 4.0))  # room for the pseudopod
	add_child(_body_mesh)

	# Soft glowing core and a few rising bubbles inside the jelly.
	var core_sphere := SphereMesh.new()
	core_sphere.radius = R_M * 0.42
	core_sphere.height = R_M * 0.84
	core_sphere.radial_segments = 20
	core_sphere.rings = 12
	var core_mat := StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.albedo_color = Color(0.22, 0.78, 0.38, 0.18)
	core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	core_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_core_mesh = MeshInstance3D.new()
	_core_mesh.mesh = core_sphere
	_core_mesh.material_override = core_mat
	_core_mat = core_mat
	_core_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_core_mesh)

	# 2b. Soft glowing ground contact pool (projects onto floor below during jumps).
	var disc := PlaneMesh.new()
	disc.size = Vector2(1.55, 1.55)
	_ground_pool_mat = ShaderMaterial.new()
	_ground_pool_mat.shader = GROUND_POOL_SHADER
	_ground_pool = MeshInstance3D.new()
	_ground_pool.mesh = disc
	_ground_pool.material_override = _ground_pool_mat
	_ground_pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ground_pool.top_level = true
	add_child(_ground_pool)

	var b_sphere := SphereMesh.new()
	b_sphere.radius = 1.0
	b_sphere.height = 2.0
	b_sphere.radial_segments = 10
	b_sphere.rings = 6
	var b_mat := StandardMaterial3D.new()
	b_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	b_mat.albedo_color = Color(0.65, 1.25, 0.88, 0.28)
	b_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	b_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	for i in 4:
		var m := MeshInstance3D.new()
		m.mesh = b_sphere
		m.material_override = b_mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
		_bubble_nodes.append(m)
		_bubble_data.append(Vector4(randf_range(-0.27, 0.27), randf_range(-0.27, 0.27), randf_range(-0.20, 0.20), randf_range(0.038, 0.075)))

	# Goo strings, drawn in world space.
	_strand_mesh = ImmediateMesh.new()
	var s_mat := StandardMaterial3D.new()
	s_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	s_mat.vertex_color_use_as_albedo = true
	s_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	s_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_strand_node = MeshInstance3D.new()
	_strand_node.mesh = _strand_mesh
	_strand_node.material_override = s_mat
	_strand_node.top_level = true
	_strand_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_strand_node)

	_build_face()


func _build_face() -> void:
	_face_rig = Node3D.new()
	add_child(_face_rig)

	# devourer-slime style large rounded white sclera + crisp dark slate pupil (no mouth).
	_sclera_mat = StandardMaterial3D.new()
	_sclera_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sclera_mat.albedo_color = Color(0.94, 0.98, 1.0)

	_pupil_mat = StandardMaterial3D.new()
	_pupil_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_pupil_mat.albedo_color = Color(0.04, 0.06, 0.11)

	var unit_pill := CapsuleMesh.new()
	unit_pill.radius = 0.5
	unit_pill.height = 1.0
	unit_pill.radial_segments = 14
	unit_pill.rings = 6

	_eye_l = _mesh(unit_pill, _sclera_mat, Vector3(-0.14, 0.05, 0.0))
	_eye_r = _mesh(unit_pill, _sclera_mat, Vector3(0.14, 0.05, 0.0))
	_pupil_l = _mesh(unit_pill, _pupil_mat, Vector3(-0.14, 0.05, 0.03))
	_pupil_r = _mesh(unit_pill, _pupil_mat, Vector3(0.14, 0.05, 0.03))

	var glint_mat := StandardMaterial3D.new()
	glint_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glint_mat.albedo_color = Color(1.0, 1.0, 1.0)
	var glint_sph := SphereMesh.new()
	glint_sph.radius = 0.5
	glint_sph.height = 1.0
	glint_sph.radial_segments = 8
	glint_sph.rings = 4
	_glint_l = _mesh(glint_sph, glint_mat, Vector3.ZERO)
	_glint_r = _mesh(glint_sph, glint_mat, Vector3.ZERO)

	_wince_l = _make_wince_eye(_pupil_mat, 1.0)
	_wince_l.position = Vector3(-0.13, 0.05, 0.0)
	_face_rig.add_child(_wince_l)
	_wince_r = _make_wince_eye(_pupil_mat, -1.0)
	_wince_r.position = Vector3(0.13, 0.05, 0.0)
	_face_rig.add_child(_wince_r)

	var arch := _make_happy_arch()
	_happy_l = _mesh(arch, _pupil_mat, Vector3(-0.17, 0.05, 0.0))
	_happy_r = _mesh(arch, _pupil_mat, Vector3(0.17, 0.05, 0.0))


func _mesh(mesh: Mesh, mat: Material, pos: Vector3, parent: Node3D = null) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent else _face_rig).add_child(m)
	return m


func _make_happy_arch() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 10
	var rx := 0.088
	var ry := 0.062
	var thick := 0.022
	for i in segs:
		var a0 := lerpf(0.18, PI - 0.18, float(i) / float(segs))
		var a1 := lerpf(0.18, PI - 0.18, float(i + 1) / float(segs))
		var p0 := Vector3(cos(a0) * rx, sin(a0) * ry - ry * 0.45, 0.022)
		var p1 := Vector3(cos(a1) * rx, sin(a1) * ry - ry * 0.45, 0.022)
		var n0 := Vector3(cos(a0), sin(a0), 0.0).normalized() * thick
		var n1 := Vector3(cos(a1), sin(a1), 0.0).normalized() * thick
		st.set_normal(Vector3.BACK)
		st.add_vertex(p0 - n0); st.add_vertex(p1 + n1); st.add_vertex(p0 + n0)
		st.add_vertex(p0 - n0); st.add_vertex(p1 - n1); st.add_vertex(p1 + n1)
	st.generate_normals()
	return st.commit()


func _make_wince_eye(mat: Material, dir: float) -> Node3D:
	var root := Node3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.022
	cap.height = 0.145
	for s in [-1.0, 1.0]:
		var m := MeshInstance3D.new()
		m.mesh = cap
		m.material_override = mat
		m.position = Vector3(0.0, s * 0.034, 0.0)
		m.rotation.z = dir * s * 0.95
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(m)
	return root


## Drives the pseudopod. [param tip_world]: where the jelly reaches (anchor, corner or flying tip).
func set_arm(active: bool, tip_world: Vector3, wiggle: float = 0.0, sag: float = 0.0,
		sucker := true, thin := 1.0) -> void:
	arm_on = active
	if active:
		arm_tip = tip_world
		arm_wiggle = wiggle
		arm_sag = sag
		arm_sucker = sucker
		arm_thin = thin


## A bulge of goo travels down the arm. [param inward]: tip -> body (contracting / gulping).
func arm_ripple(amp := 0.6, inward := true) -> void:
	_arm_wave = 0.0
	_arm_wave_amp = amp * (1.0 if inward else -1.0)


## The sucker swells for a moment (it just gripped something).
func arm_grip_pulse() -> void:
	_arm_pulse = 1.0


const NS := 64      # shader ring: the 32-point sim ring upsampled, so the arm can bend and ripple
const ARM_W := 10   # shader ring points on each side of the tip that become the arm
var _arm_u := PackedFloat32Array()  # along-arm spot of points j = 0 (tip) .. W-1
var _ring64 := PackedVector2Array()


func _upsample_ring() -> PackedVector2Array:
	if _ring64.size() != NS:
		_ring64.resize(NS)
	for i in N:
		var p0 := _ring[(i + N - 1) % N]
		var p1 := _ring[i]
		var p2 := _ring[(i + 1) % N]
		var p3 := _ring[(i + 2) % N]
		_ring64[i * 2] = p1
		_ring64[i * 2 + 1] = (p1 + p2) * 0.5625 - (p0 + p3) * 0.0625  # Catmull-Rom midpoint
	return _ring64


## The shader ring with a pseudopod pulled out of it: the ring points facing the tip are
## dragged into a tapering arm with a round sucker end, and the rest of the body gives up
## a little volume. Only the drawn shape changes; the soft-body sim and the eyes use [_ring].
func _arm_ring(c3: Vector2, dt: float) -> PackedVector2Array:
	var ring := _upsample_ring()
	var r := R_M * _vol
	var tip := Vector2(arm_tip.x - global_position.x, arm_tip.y - global_position.y)
	var to := tip - c3
	var L := to.length()
	var want := smoothstep(r * 0.55, r * 1.5, L) if arm_on else 0.0
	_arm_amt = want if want > _arm_amt else move_toward(_arm_amt, want, dt * 9.0)
	_arm_wave = minf(_arm_wave + dt / clampf(L / 14.0, 0.18, 0.45), 1.0)
	_arm_pulse = move_toward(_arm_pulse, 0.0, dt * 4.0)
	_body_mat.set_shader_parameter("arm_amt", _arm_amt)
	if _arm_amt <= 0.001 or L < 0.01:
		return ring
	if _arm_u.size() != ARM_W:
		_arm_u.resize(ARM_W)
		_arm_u[0] = 1.0
		_arm_u[1] = 0.975
		for j in range(2, ARM_W):
			_arm_u[j] = 0.92 * pow(1.0 - float(j - 2) / float(ARM_W - 2), 1.15)
	var dir := to / L
	var side := Vector2(-dir.y, dir.x)
	var k := 0
	var best := -2.0
	for i in NS:
		var dd := (ring[i] - c3).normalized().dot(dir)
		if dd > best:
			best = dd
			k = i
	var out := ring.duplicate()
	var shrink := 1.0 - 0.1 * _arm_amt
	for i in NS:
		out[i] = c3 + (ring[i] - c3) * shrink
	var base := c3 + dir * _ring_radius_along(c3, dir) * 0.45
	var sgn := 1.0 if (out[(k + ARM_W) % NS] - c3).dot(side) >= 0.0 else -1.0
	var thin := clampf(arm_thin, 0.45, 1.3)
	var base_hw := r * 0.42 * lerpf(1.0, thin, 0.5)
	var tip_hw := r * 0.13 * thin
	var breathe := 1.0 + 0.06 * sin(_t * 7.0)
	var wave_u := 1.0 - _arm_wave if _arm_wave_amp >= 0.0 else _arm_wave
	var wave_k := absf(_arm_wave_amp) * sin(_arm_wave * PI)
	for j in range(-(ARM_W - 1), ARM_W):
		var aj := absi(j)
		var u: float = _arm_u[aj]
		var p := base.lerp(tip, u)
		p += side * sin(u * 9.0 - _t * 22.0) * 0.2 * arm_wiggle * sin(u * PI)
		p.y -= arm_sag * 4.0 * u * (1.0 - u)
		var hw := (tip_hw + (base_hw - tip_hw) * pow(1.0 - u, 2.0)) * breathe
		hw *= 1.0 + wave_k * exp(-pow((u - wave_u) / 0.11, 2.0))
		if aj == 1 and arm_sucker:
			hw = tip_hw * (1.9 + 0.9 * _arm_pulse)  # round sucker at the end
		var target := p
		if j != 0:
			target += side * hw * sgn * signf(j)
		elif arm_sucker:
			target += dir * tip_hw * 0.6 * _arm_pulse  # sucker presses flat onto the rock
		if aj <= 2 and arm_sucker and contact_normal.length_squared() > 0.5 and L > r * 1.5:
			# Spread the lip along the actual surface, even on oblique grabs.
			var tangent := contact_normal.orthogonal()
			if tangent.dot(side) < 0.0:
				tangent = -tangent
			if aj == 0:
				target = tip - contact_normal * 0.09
			elif aj == 1:
				target = tip + tangent * sgn * signf(j) * r * (0.51 + 0.18 * _arm_pulse)
			else:
				target = tip + contact_normal * 0.15 - dir * 0.09 + tangent * sgn * signf(j) * r * 0.22
		var idx := (k + j + NS) % NS
		out[idx] = out[idx].lerp(target, _arm_amt)
	_body_mat.set_shader_parameter("arm_len", L)
	_body_mat.set_shader_parameter("arm_hw0", base_hw)
	_body_mat.set_shader_parameter("arm_hw1", tip_hw * 1.4)
	return out


## Exact radial distance from centroid [param c3] to the simulated jelly outline [_ring]
## along unit direction [param dir_world] (body-local metres, +Y up).
func _ring_radius_along(c3: Vector2, dir_world: Vector2) -> float:
	var best := R_M * _vol
	var found := false
	for i in N:
		var a := _ring[i] - c3
		var b := _ring[(i + 1) % N] - c3
		var ab := b - a
		var denom := dir_world.x * ab.y - dir_world.y * ab.x
		if absf(denom) < 1e-6:
			continue
		var u := (a.x * dir_world.y - a.y * dir_world.x) / denom
		if u < -0.001 or u > 1.001:
			continue
		var t := (a.x * ab.y - a.y * ab.x) / denom
		if t > 0.001 and (not found or t < best):
			best = t
			found = true
	return maxf(best, 0.08)


## Clamps an eye's local XY offset safely inside the simulated jelly outline and returns
## its exact 3D position sitting flush on the curved front jelly dome.
func _place_on_jelly(c3: Vector2, pos_local: Vector2, half_w: float, half_h: float, surf_ang: float) -> Vector3:
	var dist := pos_local.length()
	var u_local := pos_local / dist if dist > 0.0005 else Vector2.UP
	var bound_r := _ring_radius_along(c3, u_local.rotated(surf_ang))
	var margin := sqrt(pow(u_local.x * half_w, 2.0) + pow(u_local.y * half_h, 2.0)) + 0.045
	var max_dist := maxf(bound_r - margin, 0.0)
	if dist > max_dist:
		dist = max_dist
		pos_local = u_local * dist
	var rho := clampf(dist / maxf(bound_r, 0.05), 0.0, 0.88)
	var d_local := DEPTH * _vol * (0.72 + 0.28 * clampf(bound_r / (R_M * _vol), 0.45, 1.5))
	var z := d_local * pow(sqrt(maxf(1.0 - rho * rho, 0.06)), 0.76) + 0.014
	return Vector3(pos_local.x, pos_local.y, z)


func _mouse_look_vector() -> Vector2:
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp else null
	if cam:
		var mpos := vp.get_mouse_position()
		if vp.get_visible_rect().has_point(mpos):
			var orig := cam.project_ray_origin(mpos)
			var rdir := cam.project_ray_normal(mpos)
			if absf(rdir.z) > 0.0001:
				var t := -orig.z / rdir.z
				if t > 0.0:
					var hit := orig + rdir * t
					var eye_world := global_position + _face_c
					var diff := Vector2(hit.x - eye_world.x, hit.y - eye_world.y)
					var mag := diff.length()
					if mag > 0.001:
						# Smooth deadzone ramp (responsive within 2.0m around the slime).
						return (diff / mag) * minf(1.0, mag / 2.0)
					return Vector2.ZERO
	return Vector2(float(facing) * 0.45 + _look * 0.55, clampf(vel.y / 24.0, -0.65, 0.55) if not on_floor else 0.0)


func _update_visuals(dt: float) -> void:
	# Smoothly rotate slime gravity & face orientation first so ring shear & face align cleanly.
	var target_ang := atan2(-_target_surface_normal.x, _target_surface_normal.y)
	_surface_angle = lerp_angle(_surface_angle, target_ang, 1.0 - exp(-14.0 * dt))
	gravity_dir = Vector2(sin(_surface_angle), cos(_surface_angle))
	var t_world := Vector2(cos(_surface_angle), sin(_surface_angle))
	var n_world := Vector2(-sin(_surface_angle), cos(_surface_angle))

	# Feed the simulated outline to the shader (metres, y up, body-local),
	# applying soft horizontal stop-wobble (_sway) with smooth easing so it never feels stiff.
	var c3 := Vector2(_centroid.x, -_centroid.y) / PX
	var sway_shift_c := Vector2.ZERO
	var s_abs := absf(_sway)
	var s_soft := s_abs * s_abs / (s_abs + 0.18)  # smooth C1 curve through zero (no sharp V-snap)
	var r_cur := R_M * _vol
	if s_abs > 0.003:
		sway_shift_c = t_world * (_sway * r_cur * 0.28) + n_world * (s_soft * r_cur * 0.08)
	for i in N:
		var p := Vector2(_o[i].x, -_o[i].y) / PX
		if s_abs > 0.003:
			var rel := p - c3
			var rt := rel.dot(t_world)
			var rn := rel.dot(n_world)
			# Softly squeeze horizontally & lift slightly as an elastic jelly block.
			var bot := -r_cur * 0.92
			var h_curve := sin(clampf((rn - bot) / (2.0 * r_cur), 0.0, 1.0) * PI)
			rn = bot + (rn - bot) * (1.0 + s_soft * 0.20)
			rt *= 1.0 - s_soft * (0.18 + 0.08 * h_curve)
			p = c3 + t_world * (rt + _sway * r_cur * 0.28) + n_world * rn
		_ring[i] = p
	var c3_vis := c3 + sway_shift_c
	# Final concave-only smoothing + radial floor on shader ring so impacts never pinch a dark hole.
	var min_rm := R_M * _vol * 0.36
	for i in N:
		var rel_m := _ring[i] - c3_vis
		var rml := rel_m.length()
		if rml < min_rm:
			var ang_i := TAU * float(i) / float(N)
			var fallback_d := Vector2(cos(ang_i), -sin(ang_i))
			_ring[i] = c3_vis + (rel_m / rml if rml > 0.0005 else fallback_d) * min_rm
	var smooth_ring := PackedVector2Array()
	smooth_ring.resize(N)
	for _p in 2:
		for i in N:
			var pa := _ring[(i + N - 1) % N]
			var pb := _ring[(i + 1) % N]
			var mid := (pa + pb) * 0.5
			var seg := pb - pa
			if seg.length_squared() < 1e-6:
				smooth_ring[i] = _ring[i]
				continue
			# In body-local metres (y up), ring runs clockwise: outward normal is (-seg.y, +seg.x).
			var out_n := Vector2(-seg.y, seg.x).normalized()
			var indent := (_ring[i] - mid).dot(out_n)
			smooth_ring[i] = _ring[i] - out_n * (indent * 0.65) if indent < 0.0 else _ring[i]
		for i in N:
			_ring[i] = smooth_ring[i]
	_body_mat.set_shader_parameter("ring", _arm_ring(c3_vis, dt))
	_body_mat.set_shader_parameter("ring_c", c3_vis)
	_body_mat.set_shader_parameter("radius", R_M * _vol)
	_body_mat.set_shader_parameter("depth", DEPTH * _vol)

	var asp := _aspect
	var centre := Vector3(c3_vis.x, c3_vis.y, 0.0)
	_core_mesh.position = centre + Vector3(0.0, -0.03, 0.0)
	var pull_k := clampf(sling_pull.length(), 0.0, 1.0)
	_core_mesh.scale = Vector3(asp.x, asp.y, 1.0) * (0.95 + pull_k * 0.12) * _vol

	# Soft glowing ground contact pool beneath the slime (helps judge 3D jump landings).
	if _ground_pool:
		if on_floor and gravity_dir.y < 0.8:
			_ground_pool.visible = false  # clinging to a wall or ceiling
		elif on_floor:
			if _ground_hit_valid and absf(global_position.y - _ground_hit_pos.y) < 0.45:
				_ground_pool.visible = true
				_ground_pool.global_position = Vector3(_ground_hit_pos.x, _ground_hit_pos.y + 0.02, 0.0)
				_ground_pool.scale = Vector3(asp.x * 1.05, 1.0, 1.0)
				_ground_pool_mat.set_shader_parameter("intensity", 1.0)
			else:
				_ground_pool.visible = false
		elif _ground_hit_valid:
			var h_dist := maxf(global_position.y - _ground_hit_pos.y, 0.0)
			var f := clampf(1.0 - h_dist / 8.5, 0.0, 1.0)
			_ground_pool.visible = f > 0.02
			_ground_pool.global_position = _ground_hit_pos + Vector3(0.0, 0.02, 0.0)
			_ground_pool.scale = Vector3(0.45 + 0.55 * f, 1.0, 0.45 + 0.55 * f)
			_ground_pool_mat.set_shader_parameter("intensity", f * f)
		else:
			_ground_pool.visible = false
	for i in _bubble_nodes.size():
		var b := _bubble_data[i]
		_bubble_nodes[i].position = centre + Vector3(b.x * asp.x, b.y * asp.y, b.z)
		_bubble_nodes[i].scale = Vector3.ONE * b.w

	# devourer-slime eye logic: rides jelly centre, deforms half as much (sqrt),
	# 2D look tracking with eye-pair convergence, independent pupil tracking,
	# alarm wide-open/tiny-pupil, opposite-swirling dizzy pupils, and > < wince.
	_face_c = _face_c.lerp(centre, 1.0 - exp(-22.0 * dt))

	var target_look := _mouse_look_vector()
	if is_instance_valid(wonder) and vel.length() < 3.0:
		var at := wonder.global_position - global_position
		if at.length() < 20.0:
			target_look = target_look.lerp(Vector2(at.x, at.y).normalized(), 0.92)
	if sling_pull.length() > 0.08:
		# While pulling the slingshot, eyes lock intensely onto the launch direction!
		target_look = (-sling_pull).normalized() * clampf(sling_pull.length() * 1.15, 0.25, 1.0)
	elif absf(_teeter) > 0.05:
		# Teetering on a ledge: peer nervously down at the drop.
		target_look = target_look.lerp(Vector2(signf(_teeter) * 0.7, -0.88), absf(_teeter) * 0.85)
	_look_2d = _look_2d.lerp(target_look, 1.0 - exp(-18.0 * dt))

	# Convert world look direction into the face rig's surface-aligned local frame so
	# mouse/target tracking works identically on floors, slopes, walls, and ceilings!
	var dir := Vector2(clampf(_look_2d.x, -1.0, 1.0), clampf(_look_2d.y, -1.0, 1.0))
	var local_dir := dir.rotated(-_surface_angle)

	# Measure actual jelly extents along the slime's own surface tangent & normal.
	var half_w := 0.5 * (_ring_radius_along(c3_vis, t_world) + _ring_radius_along(c3_vis, -t_world))
	var half_h := 0.5 * (_ring_radius_along(c3_vis, n_world) + _ring_radius_along(c3_vis, -n_world))
	var local_aspect := Vector2(
		clampf(half_w / (R_M * _vol), 0.55, 1.75),
		clampf(half_h / (R_M * _vol), 0.36, 1.65)
	)
	_face_aspect = _face_aspect.lerp(local_aspect, 1.0 - exp(-16.0 * dt))

	_face_rig.position = _face_c
	_face_rig.rotation = Vector3(0.0, 0.0, _surface_angle)
	_face_rig.scale = Vector3.ONE

	var ex := local_dir.x * (0.22 * _face_aspect.x)
	var ey := local_dir.y * (0.16 * _face_aspect.y) + 0.075 * _face_aspect.y
	var separation := lerpf(0.172, 0.118, absf(local_dir.x)) * lerpf(1.0, _face_aspect.x, 0.45)

	var show_wince := _wince > 0.12
	var show_happy := not show_wince and _happy
	var show_normal := not show_wince and not show_happy
	_wince_l.visible = show_wince
	_wince_r.visible = show_wince
	_happy_l.visible = show_happy
	_happy_r.visible = show_happy
	_eye_l.visible = show_normal
	_eye_r.visible = show_normal

	if show_wince:
		_pupil_l.visible = false
		_pupil_r.visible = false
		_glint_l.visible = false
		_glint_r.visible = false
		var pl := _place_on_jelly(c3_vis, Vector2(-separation + ex, ey), 0.09, 0.09, _surface_angle)
		var pr := _place_on_jelly(c3_vis, Vector2(separation + ex, ey), 0.09, 0.09, _surface_angle)
		_wince_l.position = pl
		_wince_r.position = pr
		_wince_l.rotation = Vector3(-pl.y * 0.30, pl.x * 0.40, 0.0)
		_wince_r.rotation = Vector3(-pr.y * 0.30, pr.x * 0.40, 0.0)
	elif show_happy:
		_pupil_l.visible = false
		_pupil_r.visible = false
		_glint_l.visible = false
		_glint_r.visible = false
		var pl := _place_on_jelly(c3_vis, Vector2(-separation + ex, ey), 0.09, 0.07, _surface_angle)
		var pr := _place_on_jelly(c3_vis, Vector2(separation + ex, ey), 0.09, 0.07, _surface_angle)
		_happy_l.position = pl
		_happy_r.position = pr
	else:
		var blink_amt := clampf(_blink / 0.13, 0.0, 1.0)
		var wince_amt := clampf(_wince * 4.0, 0.0, 1.0)
		var sleepy_amt := 0.85 if _sleepy else 0.0
		var closed := maxf(maxf(blink_amt, wince_amt), sleepy_amt)

		var eye_w := 0.192 * lerpf(1.0, sqrt(_face_aspect.x), 0.5)
		var daze_k := clampf(_daze, 0.0, 1.0)
		var open_h := (0.375 + _alarm * 0.075 - daze_k * 0.08 - pull_k * 0.055) * lerpf(1.0, sqrt(_face_aspect.y), 0.72)
		# Keep eye height safely shorter than the squished jelly height so it never clips out.
		open_h = minf(open_h, maxf(half_h * 1.45, 0.14))
		var eye_h := lerpf(open_h, 0.042, closed)
		var pupil_w := lerpf(eye_w * 0.44, eye_w * 0.28, _alarm) * (1.0 + pull_k * 0.10)
		var pupil_h := eye_h * lerpf(0.55, 0.30, _alarm) * (1.0 + pull_k * 0.10)

		var eyes := [_eye_l, _eye_r]
		var pupils := [_pupil_l, _pupil_r]
		var glints := [_glint_l, _glint_r]
		var sides := [-1.0, 1.0]
		for idx in 2:
			var side: float = sides[idx]
			var raw_xy := Vector2(side * separation + ex, ey)
			var ep := _place_on_jelly(c3_vis, raw_xy, eye_w * 0.52, eye_h * 0.52, _surface_angle)
			var tilt := Vector3(-ep.y * 0.32, ep.x * 0.42, 0.0)
			var em: MeshInstance3D = eyes[idx]
			var pm: MeshInstance3D = pupils[idx]
			var gm: MeshInstance3D = glints[idx]
			em.position = ep
			em.rotation = tilt
			em.scale = Vector3(eye_w, eye_h, 0.048)
			if closed < 0.8:
				em.material_override = _sclera_mat
				pm.visible = true
				gm.visible = _daze <= 0.0
				var max_px := (eye_w - pupil_w) * 0.46
				var max_py := (eye_h - pupil_h) * 0.46
				var px := local_dir.x * (eye_w * 0.34)
				var py := local_dir.y * (eye_h * 0.24) + lerpf(-eye_h * 0.04, 0.0, _alarm)
				if _daze > 0.0:
					var swirl := _daze_age * 9.0 + (PI if side > 0.0 else 0.0)
					px += cos(swirl) * (eye_w * 0.24) * daze_k
					py += sin(swirl) * (eye_h * 0.18) * daze_k
				px = clampf(px, -max_px, max_px)
				py = clampf(py, -max_py, max_py)
				pm.position = Vector3(ep.x + px, ep.y + py, ep.z + 0.026)
				pm.rotation = tilt
				pm.scale = Vector3(pupil_w, pupil_h, 0.036)
				var gs := minf(pupil_w, pupil_h) * 0.34
				gm.position = Vector3(ep.x + px - pupil_w * 0.20, ep.y + py + pupil_h * 0.24, ep.z + 0.046)
				gm.scale = Vector3(gs, gs, 0.02)
			else:
				em.material_override = _pupil_mat
				pm.visible = false
				gm.visible = false


	_draw_strands()


## Goo strings: tapered ribbons from the torn-off spot to the jelly, sagging a little.
func _draw_strands() -> void:
	_strand_mesh.clear_surfaces()
	if _strands.is_empty():
		return
	var gp := _v2(global_position)
	_strand_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for st in _strands:
		var a := Vector2(st.x, st.y)
		var b := gp + _o[int(st.z)]
		var life := 1.0 - st.w / STRAND_LIFE
		var stretch := clampf(a.distance_to(b) / STRAND_MAX, 0.0, 1.0)
		var w := (3.2 * life * (1.0 - stretch * 0.6)) / PX
		var sag := Vector2(0.0, a.distance_to(b) * 0.18 * (1.0 - life * 0.5))
		var seg := 8
		var prev_l := Vector3.ZERO
		var prev_r := Vector3.ZERO
		for k in seg + 1:
			var t := float(k) / seg
			var p := a.lerp(b, t) + sag * 4.0 * t * (1.0 - t)
			var dir := (b - a).normalized()
			var nrm := Vector2(-dir.y, dir.x)
			# Thick at both ends, thin in the middle, like a pulled thread of goo.
			var ww := w * (0.35 + 0.65 * absf(t * 2.0 - 1.0))
			var pl := _m3(p + nrm * ww * PX)
			var pr := _m3(p - nrm * ww * PX)
			if k > 0:
				var col := Color(GOO.r, GOO.g, GOO.b, GOO.a * clampf(life * 1.6, 0.0, 1.0))
				for v in [prev_l, prev_r, pl, prev_r, pr, pl]:
					_strand_mesh.surface_set_color(col)
					_strand_mesh.surface_add_vertex(v)
			prev_l = pl
			prev_r = pr
	_strand_mesh.surface_end()


## Switches the body between forms: 0 normal jelly, 1 elastic rubber, 2 hardened stone.
## Elastic springs back fast with little damping (it jiggles); hard barely deforms.
func set_form(form_id: int) -> void:
	match form_id:
		1:
			_shape_mult = 2.2
			_damp_mult = 0.22
			_adh_mult = 0.35
		2:
			_shape_mult = 16.0
			_damp_mult = 3.0
			_adh_mult = 0.0
		_:
			_shape_mult = 1.0
			_damp_mult = 1.0
			_adh_mult = 1.0
	if _body_mat == null:
		return
	if _form_tween and _form_tween.is_running():
		_form_tween.kill()
	var mat := _body_mat
	var h0: Variant = mat.get_shader_parameter("hard")
	var b0: Variant = mat.get_shader_parameter("bouncy")
	_form_tween = create_tween().set_parallel(true)
	_form_tween.tween_method(func(v: float) -> void: mat.set_shader_parameter("hard", v),
		float(h0) if h0 != null else 0.0, 1.0 if form_id == 2 else 0.0, 0.18)
	_form_tween.tween_method(func(v: float) -> void: mat.set_shader_parameter("bouncy", v),
		float(b0) if b0 != null else 0.0, 1.0 if form_id == 1 else 0.0, 0.18)
	squash(0.7 if form_id == 2 else 1.3)


## Visual only: tint the jelly toward light soaked up with 同化 (strength 0..1).
func set_absorbed_glow(strength: float, col: Color) -> void:
	if _body_mat == null:
		return
	var k := clampf(strength, 0.0, 1.0)
	var mx := maxf(maxf(col.r, col.g), maxf(col.b, 0.01))
	var n := Color(col.r / mx, col.g / mx, col.b / mx)
	_body_mat.set_shader_parameter("core_color", Color(0.22, 0.92, 0.46).lerp(n * 0.95, k * 0.7))
	_body_mat.set_shader_parameter("rim_color", Color(0.38, 1.15, 0.58).lerp(n * 1.25, k * 0.7))
	_body_mat.set_shader_parameter("glow", 1.0 + k * 0.45)
	if _core_mat:
		_core_mat.albedo_color = Color(0.22, 0.78, 0.38, 0.18).lerp(Color(n.r * 0.8, n.g * 0.8, n.b * 0.8, 0.30), k)


## Hurt a moment ago and out of harm's reach for `left` seconds: it thins to a clear bubble
## and fills again, softer each time.
func set_frail(left: float) -> void:
	if _body_mat:
		var thin := (0.5 + 0.5 * cos(left * 15.0)) * smoothstep(0.0, 0.7, left)
		_body_mat.set_shader_parameter("frail", 0.85 * thin)


## Leaves a fading afterimage of the current jelly shape (used while dashing).
func spawn_ghost(parent: Node) -> void:
	if not _sim_ok or _body_mesh == null or parent == null:
		return
	var g := MeshInstance3D.new()
	g.mesh = _body_mesh.mesh
	g.custom_aabb = _body_mesh.custom_aabb
	var mat := _body_mat.duplicate() as ShaderMaterial
	mat.set_shader_parameter("ghost_alpha", 0.38)
	mat.set_shader_parameter("body_color", Color(0.18, 0.88, 0.62, 0.36))
	g.material_override = mat
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(g)
	g.global_transform = global_transform
	var tw := g.create_tween()
	tw.tween_method(func(a: float) -> void:
		mat.set_shader_parameter("ghost_alpha", a)
	, 0.38, 0.0, 0.25)
	tw.tween_callback(g.queue_free)

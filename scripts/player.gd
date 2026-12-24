class_name Player
extends CharacterBody3D
## The slime cannot jump or dash. It switches between three forms (1 / 2 / 3, Q cycles):
##
## 黏性 (sticky)    Sticky jelly: crawls over floors, walls and ceilings, holding on
##                  where it stops; slick crystal can't be gripped. Its tentacle slowly
##                  shrinks by itself, reeling the slime in (W reels faster).
##                  Tap Space to let go of a wall or ceiling.
## 彈性 (elastic)   Rubber: bounces off whatever it hits instead of
##                  sticking (press Space just before a hit to pump the bounce). Hold
##                  Space as it touches a surface to catch on and charge, release to
##                  launch; the mouse slingshot works here too. Fast launches break
##                  crystal gates.
## 硬化 (hardened)  Stone: can't stick or bounce, rolls slowly, falls fast and heavy.
##                  Rams through crystal gates and crumbling floors.
##
## In every form it can shoot a goo tentacle (Shift / right mouse): hold to swing on it
## like a rope (W/S reel in/out, A/D pump the swing), tap to tug itself toward the spot.
## No shot limit for now.
##
## 同化 (assimilate) J next to a glow crystal soaks up its light (lights up dark
##                  caves); next to a shadow membrane it dissolves the membrane.

signal fell
signal hp_changed(hp: int, max_hp: int)
## Thorns or a pit cost a heart and send the slime back to the last safe spot;
## main fades the screen and then calls warp_to_safe().
signal hazard_warp
signal abilities_changed
signal form_changed(form_id: int)
signal latch_pulled

@export var fledgling := false
signal locked_form(id: String)
var growing := false
var has_hard := true
## Shadow membranes only give way while the slime carries light (stage 7).
var needs_light := false
var wall_grip := 1.0
var _slip_time := 0.0
var pull_latch: Marker3D

enum Form { NORMAL, ELASTIC, HARD }
enum Tent { IDLE, EXTEND, ATTACHED, DROOP, RETRACT }

const GRASS_MAT := preload("res://materials/grass_material.tres")
const SlimeSplatterScript := preload("res://scripts/slime_splatter.gd")
const MOTE_SHADER := preload("res://shaders/soft_mote.gdshader")
const BODY_R := 0.56  # collision sphere radius -> 1.20 m jelly (60% of one 2.0 m rock block)
const SQUISH_R := 0.29  # flattened collision sphere radius while holding Down

@export_group("Crawl")
@export var crawl_speed := 4.6
@export var crawl_accel := 24.0
@export var crawl_decel := 36.0
@export_group("Air")
@export var gravity := 20.0
@export var max_fall_speed := 11.0
@export var air_speed := 3.6
@export var air_accel := 9.0
@export_group("Elastic")
@export var launch_min := 7.0
@export var launch_max := 15.5
@export var sling_max_pull := 4.2
@export var charge_time := 0.85
@export var rebound_keep := 0.82
@export_group("Forms")
@export var hard_gravity := 46.0
@export var hard_max_fall := 24.0
@export var hard_roll_speed := 4.0
@export var hard_accel := 2.6        # 硬化 is a slick pebble: slow to get going...
@export var hard_friction := 0.45     # ...and it barely slows down on its own
@export var hard_brake := 3.2         # pushing against the slide
@export var elastic_roll_speed := 5.4
@export var elastic_restitution := 0.84
@export_group("Slopes")
@export var elastic_slope_pull := 0.8   # share of gravity rolling 彈性 down a ramp
@export var elastic_roll_friction := 3.0  # how fast built-up rolling speed bleeds off
@export var elastic_max_roll := 14.0
@export var hard_slope_pull := 0.4      # share of hard_gravity rolling 硬化 down a ramp
@export var hard_max_roll := 15.0
@export_group("Tentacle")
@export var tentacle_range := 10.5
@export var tentacle_speed := 52.0
@export var reel_speed := 4.5
@export var sticky_auto_reel := 0.0  # m/s when hanging without vertical input
@export var swing_accel := 9.0
@export var tug_speed := 9.0
@export_group("Metroidvania")
@export var has_ceiling := true
@export var has_elastic := true
@export var has_assimilate := true
@export var kill_y := -64.0
@export_group("Health")
@export var max_hp := 4

@onready var visual: SlimeVisual = $Visual
@onready var collision: CollisionShape3D = $Collision
@onready var camera: Camera3D = $Camera3D
@onready var splat: CPUParticles3D = $Splat
@onready var glow: OmniLight3D = $Light

var facing := 1
var level_bounds := Rect2(-124.0, -56.0, 368.0, 156.0)

var _stuck := false
var _n := Vector3.UP          # normal of the surface the slime clings to
var _tan_v := 0.0             # speed along the surface
var _crawl_sign := 0          # direction held while rounding corners
var _crawl_input := Vector2.ZERO
var _away_t := 0.0            # how long the stick has pushed away from a wall / ceiling
var _charging := false
var _charge := 0.0
var _squishing := false
var _squish := 0.0
var _regrab := 0.0            # can't re-stick right after letting go
var _launch_t := 0.0
var _press_t := 99.0          # time since Space was pressed (rebound pump)
var _space_held := false
var _space_down := false      # pressed this physics frame
var _space_up := false        # released this physics frame
var _anchored := false
var _anchor_pos := Vector3.ZERO
var _anchor_cd := 0.0
var _probe_shape := SphereShape3D.new()

var form: int = Form.NORMAL
var _recent_speed := 0.0      # fastest recent speed (hardened ramming)
var _coasting := false        # 彈性 rolling faster than it crawls (off a ramp): keep the momentum
var _ramp_s := 0.0            # 硬化 speed along the ramp it is rolling on (move_and_slide drops it)
var _on_ramp := false

var _tent_state: int = Tent.IDLE
var _tent_held := false
var _tent_dir := Vector3.UP
var _tent_len := 0.0
var _tent_anchor := Vector3.ZERO
var _grip_normal := Vector3.ZERO
var _tent_tip := Vector3.ZERO
var _tent_tip_vel := Vector3.ZERO
var _tent_droop_t := 0.0
var _tent_body: Node3D        # anchor follows moving platforms
var _tent_local := Vector3.ZERO
var _tent_t := 0.0            # time since attaching
var _rope_len := 0.0
var _tent_shots := 1
var _wraps: Array[Vector3] = []     # rope bent around rock corners, anchor side first
var _wrap_sign: Array[float] = []
var _ret_path: Array[Vector3] = []  # retracting rope: body side first, ending where it gripped
var _tent_peel := 0.0               # the sucker clings a moment before it peels off
var _prev_c := Vector3.ZERO         # body centre last frame (finding the corner the rope caught)
var _ripple_t := 0.0
var _rope_drip_t := 0.0
var _grip_pulse := 0.0
var _rope_vis: SlimeGooRope
var _mouse_aim_t := 0.0       # mouse moved recently: aim the tentacle with it

var _glow_boost := 0.0
## Seconds a soaked-up light lasts.
var glow_time := 60.0
var _glow_color := Color(0.35, 0.92, 0.88)
var _base_glow_color := Color(0.35, 0.92, 0.88)
var _base_glow_energy := 1.35
var _base_glow_range := 7.8

var _drip := 0.0
var _safe_pos := Vector3.ZERO
var _bench_pos := Vector3.ZERO
var _safe_timer := 0.0
var _look_timer := 0.0
var _dead := false
var hp := 4
var _warping := false
var can_float := false
var water_ward := false
var mist_guard := false
var _invuln := 0.0
var _cam_offset := Vector3(0.0, 1.4, 23.5)
var _cam_world := Vector3.ZERO
var cave: CaveLevel  # the map around it: the camera looks for something to see
var _cam_lift := 0.0
var _shake_t := 0.0
var _cam_cell := Vector2i(-999, -999)
var _cam_want := 0.0
## Height the camera keeps to (a boss arena shown from floor to roof); NAN follows the slime.
var cam_height := NAN
var _shake := 0.0
var _wake := Vector2(0.0, -9999.0)  # the glow it leaves in the plants behind it
var _hitstop := 0.0
var _step_dist := 0.0
var _g_vis := 20.0

# Slingshot mouse drag + 3D parabolic aiming line.
var _sling_active := false
var _sling_pull_vec := Vector2.ZERO
var _aim_pull_smooth := Vector2.ZERO
var _aim_n := Vector3.UP
var _aim_root: Node3D
var _aim_dots: Array[MeshInstance3D] = []
var _aim_dot_mats: Array[ShaderMaterial] = []
var _pull_dots: Array[MeshInstance3D] = []
var _aim_hit_ring: MeshInstance3D


func _ready() -> void:
	add_to_group("player")
	_safe_pos = global_position
	hp = max_hp
	_bench_pos = global_position
	_probe_shape.radius = BODY_R + 0.42
	floor_snap_length = 0.0
	floor_max_angle = deg_to_rad(80.0)
	if glow:
		_base_glow_color = glow.light_color
		_base_glow_energy = glow.light_energy
		_base_glow_range = glow.omni_range
		_glow_color = _base_glow_color
	camera.top_level = true
	_cam_world = global_position + _cam_offset
	camera.global_position = _cam_world
	_build_aim_line()
	var wake := SlimeWake.new()
	wake.body = self
	add_child(wake)
	_rope_vis = SlimeGooRope.new()
	_rope_vis.name = "GooRope"
	add_child(_rope_vis)
	visual.set_form(form)


func _build_aim_line() -> void:
	_aim_root = Node3D.new()
	_aim_root.top_level = true
	add_child(_aim_root)

	var dot_mesh := SphereMesh.new()
	dot_mesh.radius = 0.09
	dot_mesh.height = 0.18
	dot_mesh.radial_segments = 10
	dot_mesh.rings = 6

	var dot_quad := QuadMesh.new()
	dot_quad.size = Vector2(0.30, 0.30)

	for i in 16:
		var mat := ShaderMaterial.new()
		mat.shader = MOTE_SHADER
		mat.set_shader_parameter("tint", Color(0.55, 1.0, 1.05, 0.85))
		mat.set_shader_parameter("core_sharpness", 4.0)
		mat.set_shader_parameter("halo_strength", 0.8)
		var m := MeshInstance3D.new()
		m.mesh = dot_quad
		m.material_override = mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visible = false
		_aim_root.add_child(m)
		_aim_dots.append(m)
		_aim_dot_mats.append(mat)

	var pull_mat := StandardMaterial3D.new()
	pull_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pull_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pull_mat.no_depth_test = true
	pull_mat.albedo_color = Color(0.45, 0.85, 0.92, 0.45)
	for i in 3:
		var m := MeshInstance3D.new()
		m.mesh = dot_mesh
		m.material_override = pull_mat
		m.scale = Vector3.ONE * 0.65
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visible = false
		_aim_root.add_child(m)
		_pull_dots.append(m)

	var tor := TorusMesh.new()
	tor.inner_radius = 0.15
	tor.outer_radius = 0.23
	tor.rings = 16
	tor.ring_segments = 6
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.albedo_color = Color(0.65, 1.05, 1.08, 0.78)
	_aim_hit_ring = MeshInstance3D.new()
	_aim_hit_ring.mesh = tor
	_aim_hit_ring.material_override = ring_mat
	_aim_hit_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_aim_hit_ring.visible = false
	_aim_root.add_child(_aim_hit_ring)


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("slime_light", Vector4(0.0, -9999.0, 0.0, -9999.0))


func _unhandled_input(event: InputEvent) -> void:
	if _dead or get_tree().paused:
		return
	if event is InputEventMouseMotion:
		_mouse_aim_t = 2.5
	if event.is_action_pressed("form_normal"):
		set_form(Form.NORMAL)
	elif event.is_action_pressed("form_elastic"):
		set_form(Form.ELASTIC)
	elif event.is_action_pressed("form_hard"):
		set_form(Form.HARD)
	elif event.is_action_pressed("form_next"):
		var nxt := (form + 1) % 3
		if nxt == Form.ELASTIC and not has_elastic:
			nxt = Form.HARD
		if nxt == Form.HARD and not has_hard:
			nxt = Form.NORMAL
		set_form(nxt)
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_try_start_sling()
			elif _sling_active:
				_release_sling()
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed and _sling_active:
			_cancel_sling()


func _mouse_world_xy() -> Vector2:
	var vp := get_viewport()
	var c := _anchor_pos if _anchored else _center()
	if vp == null or camera == null:
		return Vector2(c.x, c.y)
	var mpos := vp.get_mouse_position()
	# Project from un-jittered _cam_world so screen shake never jitters the aim vector.
	var saved_pos := camera.global_position
	camera.global_position = _cam_world
	var orig := camera.project_ray_origin(mpos)
	var rdir := camera.project_ray_normal(mpos)
	camera.global_position = saved_pos
	if absf(rdir.z) > 0.0001:
		var t := -orig.z / rdir.z
		if t > 0.0:
			var hit := orig + rdir * t
			return Vector2(hit.x, hit.y)
	return Vector2(c.x, c.y)


func _try_start_sling() -> void:
	if not _is_elastic() or not (_stuck or _anchored):
		return
	_sling_active = true
	_charging = true
	_aim_n = _n
	_tan_v = 0.0
	var c := _anchor_pos if _anchored else _center()
	_sling_pull_vec = _mouse_world_xy() - Vector2(c.x, c.y)
	_aim_pull_smooth = _sling_pull_vec
	_play_sfx("sling_stretch", -5.0, randf_range(0.95, 1.08))


func _cancel_sling() -> void:
	_sling_active = false
	_charging = false
	_charge = 0.0
	_sling_pull_vec = Vector2.ZERO
	_aim_pull_smooth = Vector2.ZERO
	visual.sling_pull = Vector2.ZERO
	_hide_aim_line()


func _sling_can_launch(pull: Vector2) -> bool:
	if pull.length_squared() < 0.0001:
		return false
	if _anchored or not _stuck:
		return true
	var d3 := Vector3(-pull.x, -pull.y, 0.0).normalized()
	var n_ref := _aim_n if (_sling_active or _charging) else _n
	# ~4.5 deg skim tolerance; aiming further into the surface cancels the launch.
	return d3.dot(n_ref) >= -0.08


func _sling_launch_dir(pull: Vector2) -> Vector3:
	if pull.length_squared() < 0.0001:
		return _aim_n if (_sling_active or _charging) else _n
	var d3 := Vector3(-pull.x, -pull.y, 0.0).normalized()
	if _stuck and not _anchored:
		var n_ref := _aim_n if (_sling_active or _charging) else _n
		var lift := d3.dot(n_ref)
		if lift < 0.18:
			var t_ref := Vector3(n_ref.y, -n_ref.x, 0.0)
			var side := d3.dot(t_ref)
			var n_weight := lerpf(0.18, 1.0, clampf((0.18 - lift) / 1.18, 0.0, 1.0))
			d3 = (t_ref * side + n_ref * n_weight).normalized()
	return d3


func _release_sling() -> void:
	var pull := _aim_pull_smooth if _aim_pull_smooth.length() > 0.05 else _sling_pull_vec
	var was_anchor := _anchored
	var n_snap := _aim_n
	var pull_len := pull.length()
	var power := clampf(pull_len / sling_max_pull, 0.0, 1.0)
	var dir := _sling_launch_dir(pull)
	var can_launch := pull_len >= 0.35 and _sling_can_launch(pull)
	_cancel_sling()
	if not can_launch:
		if pull_len >= 0.35:
			visual.sling_snap((-pull).normalized(), power * 0.65)
			_play_sfx("land", -9.0, lerpf(1.05, 1.32, power))
		return
	var spd := lerpf(launch_min, launch_max, power)

	_let_go(Vector3.ZERO)
	if was_anchor:
		_anchor_cd = 0.12
	if absf(dir.x) > 0.12:
		facing = 1 if dir.x > 0.0 else -1
	velocity = dir * spd
	_regrab = 0.16
	_launch_t = 0.5 if power > 0.5 else 0.0
	_shake = maxf(_shake, 0.06 + 0.12 * power)
	visual.sling_snap(Vector2(dir.x, dir.y), power)
	_splat_at(_center() - n_snap * BODY_R, 0.45 + 0.55 * power)
	_play_sfx("sling_release", lerpf(-5.0, -1.0, power), lerpf(0.88, 1.22, power))


func _hide_aim_line() -> void:
	for m in _aim_dots:
		m.visible = false
	for m in _pull_dots:
		m.visible = false
	if _aim_hit_ring:
		_aim_hit_ring.visible = false


func _update_aim_line() -> void:
	var pull_len := _aim_pull_smooth.length()
	if not _sling_active or pull_len < 0.30 or not _sling_can_launch(_aim_pull_smooth):
		_hide_aim_line()
		return
	var power := clampf(pull_len / sling_max_pull, 0.0, 1.0)
	var dir := _sling_launch_dir(_aim_pull_smooth)
	var spd := lerpf(launch_min, launch_max, power)
	_draw_aim_arc(dir, spd, power, true)


func _space_can_launch(input: Vector2) -> bool:
	if _anchored or not _stuck or input == Vector2.ZERO:
		return true
	var n_ref := _aim_n if _charging else _n
	var d3 := Vector3(input.x, input.y, 0.0).normalized()
	return d3.dot(n_ref) >= -0.45


func _space_launch_dir(input: Vector2) -> Vector3:
	var n_ref := _aim_n if _charging else _n
	var dir := n_ref
	if input != Vector2.ZERO:
		var d3 := Vector3(input.x, input.y, 0.0).normalized()
		dir = (n_ref * 0.55 + d3).normalized()
		var lift := dir.dot(n_ref)
		if lift < 0.25:
			var t_ref := Vector3(n_ref.y, -n_ref.x, 0.0)
			var side := dir.dot(t_ref)
			var n_weight := lerpf(0.25, 1.0, clampf((0.25 - lift) / 1.25, 0.0, 1.0))
			dir = (t_ref * side + n_ref * n_weight).normalized()
	return dir


func _draw_aim_arc(dir: Vector3, spd: float, power: float, show_pull: bool) -> void:
	var origin := _anchor_pos if _anchored else _center()
	if show_pull:
		var pull_clamped := _aim_pull_smooth.limit_length(sling_max_pull * 0.65)
		for i in _pull_dots.size():
			var f := float(i + 1) / float(_pull_dots.size() + 1)
			_pull_dots[i].visible = true
			_pull_dots[i].global_position = origin + Vector3(pull_clamped.x * f, pull_clamped.y * f, 0.12)
	else:
		for m in _pull_dots:
			m.visible = false

	# Slight surface clearance on step 0 prevents Chaikin ledge seams from grazing ray 0.
	var n_clear := (_aim_n if (_sling_active or _charging) else _n) * 0.05 if (_stuck and not _anchored) else Vector3.ZERO
	var pos := origin + n_clear
	var v := dir * spd
	var dt_step := 0.055
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.new()
	q.exclude = [get_rid()]
	var hit_found := false
	var base_col := Color(0.45, 0.92, 0.96).lerp(Color(0.85, 1.02, 0.72), power)

	for i in _aim_dots.size():
		if hit_found:
			_aim_dots[i].visible = false
			continue
		var next_v := Vector3(v.x, maxf(v.y - gravity * dt_step, -max_fall_speed), 0.0)
		var next_pos := pos + (v + next_v) * 0.5 * dt_step
		q.from = pos
		q.to = next_pos
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			hit_found = true
			_aim_dots[i].visible = false
			_aim_hit_ring.visible = true
			_aim_hit_ring.global_position = hit.position + hit.normal * 0.06
			var ang := atan2(-hit.normal.x, hit.normal.y)
			_aim_hit_ring.rotation = Vector3(0.0, 0.0, ang)
			continue
		pos = next_pos
		v = next_v
		var frac := 1.0 - float(i) / float(_aim_dots.size())
		_aim_dots[i].visible = true
		_aim_dots[i].global_position = pos + Vector3(0.0, 0.0, 0.12)
		_aim_dots[i].scale = Vector3.ONE * (0.45 + 0.65 * frac)
		_aim_dot_mats[i].set_shader_parameter("tint", Color(base_col.r, base_col.g, base_col.b, 0.9 * frac))
	if not hit_found:
		_aim_hit_ring.visible = false


# ------------------------------------------------------------------ API used by the world

func is_launching() -> bool:
	return _launch_t > 0.0 and velocity.length() > 8.0


## Kept for older props.
func is_dashing() -> bool:
	return is_launching()


func is_grounded() -> bool:
	if form == Form.HARD:
		return is_on_floor()
	return _stuck and _n.y > 0.6


func is_hard() -> bool:
	return form == Form.HARD


## Hardened slime moving fast enough to ram through crystal gates.
func can_smash() -> bool:
	return form == Form.HARD and _recent_speed > 2.5


func _is_elastic() -> bool:
	return form == Form.ELASTIC


func set_form(f: int) -> void:
	if fledgling:
		return
	if f == form or _dead:
		return
	if (f == Form.ELASTIC and not has_elastic) or (f == Form.HARD and not has_hard):
		locked_form.emit("elastic" if f == Form.ELASTIC else "hard")
		visual.squash(1.12)
		_play_sfx("bump", -9.0, 1.4)
		return
	form = f
	if _sling_active:
		_cancel_sling()
	_charging = false
	_charge = 0.0
	if f == Form.HARD:
		# Stone can't hold on to anything.
		if _anchored:
			_let_go(Vector3.ZERO)
		elif _stuck:
			_let_go(_n * 0.4)
		_regrab = 0.0
		if _tent_state == Tent.ATTACHED:
			# Mid-swing combo into stone: lock rope at current length (no upward hoist) for wrecking-ball drop!
			_rope_len = clampf(_center().distance_to(_tent_world_anchor()), 1.2, _form_tentacle_range() * 1.5)
	visual.set_form(f)
	if _rope_vis:
		_rope_vis.set_form(f)
	var col: Color = [Color(0.35, 1.2, 0.6, 0.9), Color(0.55, 1.4, 1.1, 0.9), Color(0.55, 0.62, 0.6, 0.9)][f]
	FX.burst_3d(get_parent(), _center(), col, 10, Vector2(1.5, 3.8), Vector3.UP, 180.0, -6.0,
		Vector2(0.3, 0.6), 0.4, true)
	_play_sfx(["land", "bounce", "bump"][f], -7.0, [1.25, 1.2, 0.7][f])
	form_changed.emit(f)


func unlock_ability(ability_id: String) -> void:
	match ability_id:
		"ceiling":
			has_ceiling = true
		"elastic":
			has_elastic = true
		"assimilate":
			has_assimilate = true
		"hard":
			has_hard = true
	abilities_changed.emit()


func has_ability(ability_id: String) -> bool:
	match ability_id:
		"ceiling": return has_ceiling
		"elastic": return has_elastic
		"assimilate": return has_assimilate
		"hard": return has_hard
	return false


func rest_at_bench(pos: Vector3) -> void:
	_bench_pos = pos
	_safe_pos = pos
	heal(max_hp)
	visual.squash(0.75)


## Root lanterns: the slime comes back here when it loses its last heart.
func set_checkpoint(pos: Vector3) -> void:
	_safe_pos = pos
	_bench_pos = pos
	heal(max_hp)


func heal(amount: int) -> void:
	var before := hp
	hp = clampi(hp + amount, 0, max_hp)
	if hp != before:
		hp_changed.emit(hp, max_hp)


## An enemy hit: one heart, a knock back away from the attacker and a moment of
## invulnerability. The last heart ends in death and the checkpoint.
func _ward_time() -> float:
	return (0.5 if water_ward else 0.0) + ((1.5 if hp == 1 else 0.5) if mist_guard else 0.0)


func take_hit(from: Vector3) -> void:
	if _dead or _warping or _invuln > 0.0:
		return
	hp -= 1
	hp_changed.emit(hp, max_hp)
	if hp <= 0:
		_trigger_death(true)
		return
	if _sling_active:
		_cancel_sling()
	_charging = false
	_release_tentacle(false)
	_stuck = false
	_anchored = false
	_regrab = 0.35
	var away := _center() - from
	away.z = 0.0
	away = away.normalized() if away.length() > 0.05 else Vector3(-facing, 0.0, 0.0)
	velocity = Vector3(signf(away.x) * 6.5 if absf(away.x) > 0.1 else away.x * 6.5, 5.5, 0.0)
	_invuln = 1.4 + _ward_time()
	_hitstop = 0.09
	_shake = maxf(_shake, 0.24)
	visual.squash(0.7)
	_play_sfx("hurt", -3.0, randf_range(1.05, 1.2))
	FX.burst_3d(get_parent(), _center(), Color(0.32, 1.1, 1.08, 0.85), 12,
		Vector2(2.5, 6.0), away, 120.0, -18.0, Vector2(0.3, 0.7), 0.5, true)
	# A little of it is knocked off, and the plants around flinch in its light.
	SlimeSplatterScript.spawn_at(get_parent(), _center(), [get_rid()], 7)
	LightWave.send(get_parent(), _center(), 0.75, 8.0, 0.7)


## Bounce mushrooms fling the slime straight up (scaled for the slow, floaty fall).
func on_mushroom_bounce(launch_velocity: float) -> void:
	_stuck = false
	_anchored = false
	_charging = false
	_regrab = 0.3
	var k := 0.5 if form == Form.HARD else (0.72 if form == Form.ELASTIC else 0.62)
	velocity = Vector3(velocity.x * 0.5, launch_velocity * k, 0.0)
	_shake = maxf(_shake, 0.12)
	_hitstop = 0.028
	visual.squash(1.42)
	_splat_at(global_position, 0.85)


## Sticky anchor crystals: the slime wraps around them in mid-air and hangs there.
func on_dash_crystal(crystal_pos := Vector3.INF) -> void:
	if _anchor_cd > 0.0 or crystal_pos == Vector3.INF or form == Form.HARD:
		return
	_release_tentacle(false)
	_anchored = true
	_stuck = false
	_charging = false
	_anchor_pos = crystal_pos
	_n = Vector3.UP
	velocity = Vector3.ZERO
	_shake = maxf(_shake, 0.08)
	visual.squash(0.8)
	_splat_at(crystal_pos, 0.6)
	_play_sfx("land", -6.0, 1.2)


func _trigger_death(spawn_splatter := true) -> void:
	if _dead:
		return
	if _sling_active:
		_cancel_sling()
	_dead = true
	_shake = maxf(_shake, 0.30)
	_play_sfx("hurt", -1.2, randf_range(0.88, 1.05))
	if spawn_splatter:
		SlimeSplatterScript.spawn_at(get_parent(), _center(), [get_rid()], 24)
		FX.burst_3d(get_parent(), _center(), Color(0.32, 1.1, 1.08, 0.85), 22,
			Vector2(2.8, 8.2), Vector3.UP, 165.0, -22.0, Vector2(0.42, 1.05), 0.72, true)
	visual.visible = false
	fell.emit()
	if fell.get_connections().is_empty():
		respawn()


func on_hazard_hit() -> void:
	if _dead or _warping or _invuln > 0.0:
		return
	_hazard_loss()


## Thorns and pits: one heart, then back to the last safe ground (Hollow Knight style).
func _hazard_loss() -> void:
	hp -= 1
	hp_changed.emit(hp, max_hp)
	if hp <= 0:
		_trigger_death(true)
		return
	if _sling_active:
		_cancel_sling()
	_warping = true
	_shake = maxf(_shake, 0.22)
	_play_sfx("hurt", -2.0, randf_range(0.95, 1.08))
	FX.burst_3d(get_parent(), _center(), Color(0.32, 1.1, 1.08, 0.85), 14,
		Vector2(2.5, 6.5), Vector3.UP, 150.0, -20.0, Vector2(0.35, 0.8), 0.6, true)
	visual.visible = false
	set_physics_process(false)
	hazard_warp.emit()
	if hazard_warp.get_connections().is_empty():
		warp_to_safe()


func warp_to_safe() -> void:
	var keep := hp
	_bench_respawn_at(_safe_pos)
	hp = keep
	_warping = false
	_invuln = 1.0 + _ward_time()
	set_physics_process(true)


## 同化 on a gate or other target. Returns true when the slime can do it.
func try_assimilate(target: Vector3) -> bool:
	if not has_assimilate:
		return false
	if global_position.distance_to(target) > 4.0:
		return false
	if needs_light and _glow_boost <= 0.0:
		visual.squash(1.12)
		_play_sfx("bump", -7.0, 0.7)
		return false
	_absorb_fx(target, Color(0.55, 0.3, 1.0))
	return true


# ------------------------------------------------------------------ main loop

func _physics_process(delta: float) -> void:
	if _hitstop > 0.0:
		_hitstop = maxf(_hitstop - delta, 0.0)
		return

	if _invuln > 0.0:
		_invuln = maxf(_invuln - delta, 0.0)
		visual.visible = true
		visual.set_frail(_invuln if _invuln < 90.0 else 0.0)  # a scene holds it at 99

	var input := Vector2(Input.get_axis("move_left", "move_right"), Input.get_axis("move_down", "move_up"))
	if input.length() < 0.25:
		input = Vector2.ZERO
	_regrab = maxf(_regrab - delta, 0.0)
	_launch_t = maxf(_launch_t - delta, 0.0)
	_anchor_cd = maxf(_anchor_cd - delta, 0.0)
	var held := not fledgling and Input.is_action_pressed("jump")
	_space_down = held and not _space_held
	_space_up = _space_held and not held
	_space_held = held
	_press_t = 0.0 if _space_down else _press_t + delta

	if has_assimilate and Input.is_action_just_pressed("attack"):
		_try_absorb_crystal()

	_mouse_aim_t = maxf(_mouse_aim_t - delta, 0.0)
	_recent_speed = maxf(_recent_speed - delta * 12.0, 0.0)
	_update_tentacle(delta)

	var prev_x := global_position.x
	if form == Form.HARD:
		_hard_move(delta, input)
	elif _anchored:
		_hang(delta, input)
	elif _stuck:
		_crawl(delta, input)
	else:
		_air(delta, input)
	if _stuck or _anchored or (form == Form.HARD and is_on_floor()):
		_tent_shots = 1
	if _stuck or _anchored:
		_release_tentacle(false)
	global_position.z = 0.0
	velocity.z = 0.0

	if _stuck:
		_step_dist += absf(global_position.x - prev_x) + absf(velocity.y) * delta
		if _step_dist > 1.3:
			_step_dist = 0.0
			_play_sfx("step", -13.0, randf_range(0.75, 0.95))
		if absf(_n.y) < 0.6 and absf(_tan_v) > 0.5:
			_drip -= delta
			if _drip <= 0.0:
				_drip = 0.22
				_splat_at(_center() - _n * BODY_R, 0.3)
	_after_move(delta, input)


func _body_r() -> float:
	return lerpf(BODY_R, SQUISH_R, _squish)


func _update_squish(delta: float, target: bool) -> void:
	if target and not _squishing:
		_play_sfx("land", -11.0, 0.85)
	elif not target and _squishing:
		if not _has_headroom():
			target = true
		else:
			visual.squash(1.22)
	_squishing = target
	var prev_s := _squish
	_squish = move_toward(_squish, 1.0 if _squishing else 0.0, delta * 9.5)
	if absf(_squish - prev_s) > 0.0001 and collision and collision.shape is SphereShape3D:
		var r := _body_r()
		(collision.shape as SphereShape3D).radius = r
		collision.position.y = r


func _has_headroom() -> bool:
	var from := global_position + Vector3(0.0, SQUISH_R, 0.0)
	var to := global_position + Vector3(0.0, BODY_R * 2.05, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _center() -> Vector3:
	return global_position + Vector3(0.0, _body_r(), 0.0)


func _tangent() -> Vector3:
	return Vector3(_n.y, -_n.x, 0.0)


func _can_stick(nn: Vector3, collider: Object) -> bool:
	if collider is Node:
		var node := collider as Node
		if node.is_in_group("slick"):
			return nn.y > 0.96  # only genuinely flat slick floors; never slick walls or corner bevels
		if node.is_in_group("shortcut_gate") and String(node.get("kind")) == "impact":
			return nn.y > 0.96  # smooth crystal gates cannot be climbed
	if nn.y > 0.65:
		return true  # floors: gravity holds the slime there anyway
	if nn.y < -0.15 and not has_ceiling:
		return false
	return true


## A map ramp ("/" or "\"), as opposed to the small bevels rounding rock corners.
func _is_slope(collider: Object) -> bool:
	return collider is Node and (collider as Node).is_in_group("slope")


## Floor normal of the ramp right under the slime, or ZERO when it isn't on one.
func _slope_below() -> Vector3:
	var c := _center()
	var q := PhysicsRayQueryParameters3D.create(c, c + Vector3(0.0, -(_body_r() + 0.9), 0.0))
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or not _is_slope(hit.collider):
		return Vector3.ZERO
	var nn: Vector3 = hit.normal
	nn.z = 0.0
	if nn.dot(c - (hit.position as Vector3)) < 0.0:
		nn = -nn  # the outline's faces are two-sided: turn the normal out of the rock
	nn = nn.normalized()
	return nn if nn.y > 0.3 and nn.y < 0.98 else Vector3.ZERO


## Finds the surface under the slime along its current normal; when rounding an
## outside corner the ray misses, so fall back to the nearest contact point.
func _probe() -> Dictionary:
	var c := _center()
	var br := _body_r()
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(c, c - _n * (br + 0.50))
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		var nn: Vector3 = hit.normal
		nn.z = 0.0
		if nn.length() > 0.1:
			nn = nn.normalized()
			if nn.dot(c - hit.position) < 0.0:
				nn = -nn
			return {"n": nn, "dist": (c - hit.position).dot(nn), "col": hit.collider}
	var sq := PhysicsShapeQueryParameters3D.new()
	sq.shape = _probe_shape
	sq.transform = Transform3D(Basis(), c)
	sq.exclude = [get_rid()]
	var info := space.get_rest_info(sq)
	if info.is_empty():
		return {}
	var d: Vector3 = c - (info.point as Vector3)
	d.z = 0.0
	if d.length() < 0.01:
		return {}
	return {"n": d.normalized(), "dist": d.length(), "col": instance_from_id(info.collider_id)}


# ------------------------------------------------------------------ states

func _crawl(delta: float, input: Vector2) -> void:
	var pr := _probe()
	if pr.is_empty():
		# A rubber ball rolling fast keeps all of its speed as it leaves the rock.
		_let_go(_tangent() * _tan_v * 0.5 if (_is_elastic() and _coasting) else Vector3.ZERO)
		return
	var nn: Vector3 = pr.n
	if not _can_stick(nn, pr.col):
		_let_go(nn * 0.6)
		return
	var aiming_hold := _sling_active or (_charging and _is_elastic())
	if _is_elastic() and _coasting and not aiming_hold:
		# Rolling fast over a crest or a lip: fly on instead of hugging the rock.
		var fwd := _tangent() * signf(_tan_v)
		if nn.dot(fwd) > 0.3:
			var fly := fwd * absf(_tan_v)
			_let_go(Vector3.ZERO)
			velocity = fly
			return
	if not aiming_hold:
		if _is_elastic() and _n.y > 0.6 and nn.y < 0.85 and not _is_slope(pr.col):
			# Rubber form rolling on a floor must not creep up wall-base bevels.
			nn = Vector3.UP
			_tan_v = 0.0
		var ang := lerp_angle(atan2(_n.y, _n.x), atan2(nn.y, nn.x), 1.0 - exp(-30.0 * delta))
		_n = Vector3(cos(ang), sin(ang), 0.0)
	else:
		_n = _aim_n
	var t := _tangent()

	var limited := fledgling or (growing and not has_ceiling)
	if limited:
		if nn.y > 0.65 or (not fledgling and wall_grip > 0 and input.is_zero_approx() and not aiming_hold):
			wall_grip = minf(1.0, wall_grip + delta * 1.5)
			_slip_time = 0.0
		else:
			wall_grip = maxf(0.0, wall_grip - delta / (1.55 if fledgling else 3.6))
			if wall_grip <= 0.0:
				_slip_time += delta
				if _sling_active:
					_cancel_sling()
				_charging = false

	if (not limited or wall_grip > 0) and _handle_space(delta, input):
		return
	if _sling_active or (_charging and _is_elastic()):
		# Planted firmly while aiming/charging: never bounce across Chaikin facet seams.
		_tan_v = move_toward(_tan_v, 0.0, crawl_decel * delta)
		if pr.col is AnimatableBody3D:
			var gap_m: float = _body_r() - float(pr.dist)
			velocity = t * _tan_v + nn * clampf(gap_m * 14.0, -5.0, 5.0)
			up_direction = _n
			move_and_slide()
		elif absf(_tan_v) > 0.01:
			velocity = t * _tan_v
			up_direction = _n
			move_and_slide()
		else:
			velocity = Vector3.ZERO
		_g_vis = 38.0 + _charge * 185.0 + _squish * 90.0
		return
	# Holding away from a wall or ceiling for a moment peels the slime off it.
	if _n.y < 0.6 and not _charging and _crawl_sign == 0 and input.dot(Vector2(_n.x, _n.y)) > 0.7:
		_away_t += delta
		if _away_t > 0.16:
			_away_t = 0.0
			_let_go(_n * 2.2)
			return
	else:
		_away_t = 0.0

	var want_squish := _n.y > 0.6 and not _charging and not _sling_active and Input.is_action_pressed("move_down")
	_update_squish(delta, want_squish)

	var want := 0.0
	if _squishing:
		_crawl_sign = 0
		if absf(input.x) > 0.25:
			want = signf(input.x) * crawl_speed * 0.55
	elif input != Vector2.ZERO and not _charging:
		if _crawl_sign == 0 or input.dot(_crawl_input) < 0.3:
			_crawl_input = input
			_crawl_sign = 0
			var s := input.dot(Vector2(t.x, t.y))
			if absf(s) < 0.35:
				# Pushing straight into the surface: climb (up, or the way it faces).
				if -input.dot(Vector2(_n.x, _n.y)) > 0.5:
					s = signf(t.y) if absf(t.y) > 0.3 else float(facing) * signf(t.x)
				else:
					s = 0.0
			_crawl_sign = int(signf(s))
		want = _crawl_sign * crawl_speed
		if _is_elastic():
			# Rubber rolls quickly along floors but can't creep up walls: it just
			# stays pressed where it is, spring-loaded, until launched or let go.
			want = 0.0 if _n.y < 0.6 else signf(want) * elastic_roll_speed
	else:
		_crawl_sign = 0
	if _is_elastic() and _n.y > 0.6 and not _squishing:
		_roll_elastic(delta, want, _is_slope(pr.col))
	else:
		_coasting = false
		var acc := crawl_accel if want != 0.0 else crawl_decel
		_tan_v = move_toward(_tan_v, want, acc * delta)

	if limited and wall_grip <= 0.0 and nn.y <= 0.65:
		# Gravity wins even when the player keeps pushing into the wall.
		var slide := lerpf(0.45,5.6,smoothstep(0.0,0.85,_slip_time))
		_tan_v = move_toward(_tan_v,-signf(t.y)*slide,30.0*delta)
	var dist: float = pr.dist
	var gap := _body_r() - dist
	var adhere := 0.0 if (absf(_tan_v) < 0.02 and absf(gap) < 0.018) else clampf(gap * 14.0, -5.0, 5.0)
	velocity = t * _tan_v + nn * adhere
	up_direction = _n
	move_and_slide()

	# Inside corners: the next surface blocks the way, so climb onto it.
	var ahead := t * signf(_tan_v)
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var cn := col.get_normal()
		cn.z = 0.0
		if cn.length() < 0.1:
			continue
		cn = cn.normalized()
		var rubber_wall := _is_elastic() and _n.y > 0.6 and cn.y < 0.85 and not _is_slope(col.get_collider())
		if cn.dot(ahead) < -0.25 and (not _can_stick(cn, col.get_collider()) or rubber_wall):
			_tan_v = 0.0
			continue
		if cn.dot(_n) < 0.7 and cn.dot(ahead) < -0.3 and _can_stick(cn, col.get_collider()) and not rubber_wall:
			_n = cn
			break
	var hx := (t * _tan_v).x
	if absf(hx) > 0.4:
		facing = 1 if hx > 0.0 else -1
	_g_vis = 38.0 + _charge * 185.0 + _squish * 90.0


## 彈性 on a floor or ramp rolls like a ball: ramps speed it up downhill, and speed
## built up beyond its crawl keeps rolling until friction bleeds it off.
func _roll_elastic(delta: float, want: float, on_slope: bool) -> void:
	if absf(_tan_v) > elastic_roll_speed + 0.1:
		_coasting = true
	elif absf(_tan_v) < 0.3:
		_coasting = false
	var riding := want != 0.0 and signf(want) == signf(_tan_v) and absf(_tan_v) > absf(want) + 0.1
	if want != 0.0 and not riding:
		_tan_v = move_toward(_tan_v, want, crawl_accel * delta)
	elif _coasting or on_slope:
		_tan_v = move_toward(_tan_v, 0.0, elastic_roll_friction * delta)
	else:
		_tan_v = move_toward(_tan_v, 0.0, crawl_decel * delta)
	if on_slope:
		# Gravity along the surface: t = (n.y, -n.x), so its share is g * n.x.
		_tan_v += gravity * elastic_slope_pull * _n.x * delta
	_tan_v = clampf(_tan_v, -elastic_max_roll, elastic_max_roll)


func _air(delta: float, input: Vector2) -> void:
	_update_squish(delta, false)
	velocity.y -= gravity * delta
	# Swinging may fall faster than a plain drop; after letting go it eases back to the cap.
	var fall_cap := 24.0 if _rope_attached() else max_fall_speed
	var floating := can_float and input.y > 0.5 and not _rope_attached()
	if floating:
		fall_cap = 3.5
	if velocity.y < -fall_cap:
		velocity.y = move_toward(velocity.y, -fall_cap, (65.0 if floating else 30.0) * delta)
	if _tent_state == Tent.ATTACHED:
		_rope_physics(delta, input)
		if input.x != 0.0:
			facing = 1 if input.x > 0.0 else -1
	elif input.x != 0.0:
		if absf(velocity.x) <= air_speed or signf(input.x) != signf(velocity.x):
			velocity.x = move_toward(velocity.x, input.x * air_speed, air_accel * delta)
		facing = 1 if input.x > 0.0 else -1
	else:
		velocity.x = move_toward(velocity.x, 0.0, 1.5 * delta)
	up_direction = Vector3.UP
	var pre := velocity
	move_and_slide()
	_g_vis = gravity

	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var cn := col.get_normal()
		cn.z = 0.0
		if cn.length() < 0.1:
			continue
		cn = cn.normalized()
		var into := -pre.dot(cn)
		if _launch_t > 0.0 and into > 8.0 and col.get_collider() is ShortcutGate:
			col.get_collider().smash_by_player(pre)
		if _is_elastic():
			if _elastic_contact(pre, cn, into, col.get_collider()):
				return
			continue
		# In Sticky form, allow sticking during tentacle reel when hitting the target surface (or any surface not opposing the pull).
		var rope_ok := not _rope_attached()
		var bypass_regrab := false
		if _rope_attached() and form == Form.NORMAL:
			var pull_dir := (_tent_world_anchor() - _center()).normalized()
			var into_pull := pull_dir.dot(cn)
			rope_ok = into_pull <= 0.35
			bypass_regrab = into_pull < -0.25
		if (_regrab <= 0.0 or bypass_regrab) and rope_ok and _can_stick(cn, col.get_collider()):
			_stick(cn, pre)
			return
		if cn.y < -0.5 and into > 6.0:
			visual.bump(into)
			_play_sfx("bump", -4.0, randf_range(0.92, 1.08))


func _hang(delta: float, input: Vector2) -> void:
	var target := _anchor_pos - Vector3(0.0, BODY_R, 0.0)
	velocity = (target - global_position) * 12.0
	up_direction = Vector3.UP
	move_and_slide()
	_g_vis = 30.0 + _charge * 185.0
	_handle_space(delta, input)


## Space while holding on: tap = let go, hold = charge an elastic launch.
## Returns true when the slime left the surface this frame.
func _handle_space(delta: float, input: Vector2) -> bool:
	if _sling_active:
		_tan_v = move_toward(_tan_v, 0.0, crawl_decel * delta)
		return false
	if _space_down:
		_charging = true
		_charge = 0.0
		_aim_n = _n
	if _charging and _space_held:
		if _is_elastic():
			_charge = minf(_charge + delta / charge_time, 1.0)
			_tan_v = move_toward(_tan_v, 0.0, crawl_decel * delta)
		return false
	if _charging:
		_charging = false
		var c := _charge
		_charge = 0.0
		if _is_elastic() and c >= 0.15:
			if not _space_can_launch(input):
				_hide_aim_line()
				visual.squash(1.25)  # blocked launch: cute in-place wobble
				return false
			_launch(input, c)
			return true
		if _anchored or _n.y < 0.6:
			_let_go(_n * 2.2 if not _anchored else Vector3.ZERO)
			return true
		visual.squash(1.15)  # on a floor a tap is just a wobble: slimes can't jump
	return false


func _stick(cn: Vector3, pre: Vector3) -> void:
	_stuck = true
	_anchored = false
	_n = cn
	var t := _tangent()
	_tan_v = clampf(pre.dot(t) * 0.35, -crawl_speed, crawl_speed)
	_crawl_sign = 0
	var impact := -pre.dot(cn)
	if impact > 4.0:
		var k := clampf(impact / max_fall_speed, 0.25, 1.0)
		_splat_at(_center() - cn * BODY_R, k)
		_play_sfx("land", lerpf(-12.0, -3.0, k), lerpf(1.15, 0.85, k))
		if impact > 10.0:
			_shake = maxf(_shake, 0.16)
		if cn.y < -0.35:
			visual.bump(impact)


func _let_go(push: Vector3) -> void:
	_stuck = false
	if _anchored:
		_anchor_cd = 0.12  # the crystal just left stays dark for a second by itself
	_anchored = false
	_charging = false
	_regrab = 0.25
	velocity = _tangent() * _tan_v * 0.5 + push
	_tan_v = 0.0
	_coasting = false


func _launch(input: Vector2, c: float) -> void:
	var dir := _space_launch_dir(input)
	var spd := lerpf(launch_min, launch_max, c)
	var was_anchor := _anchored
	var n_snap := _n
	_let_go(Vector3.ZERO)
	_hide_aim_line()
	if was_anchor:
		_anchor_cd = 0.12
	velocity = dir * spd
	_regrab = 0.16
	_launch_t = 0.5 if c > 0.5 else 0.0
	_shake = maxf(_shake, 0.08 + 0.14 * c)
	visual.sling_snap(Vector2(dir.x, dir.y), c)
	_splat_at(_center() - n_snap * BODY_R, 0.5 + 0.55 * c)
	_play_sfx("sling_release", lerpf(-4.5, -1.0, c), lerpf(0.9, 1.22, c))


func _rebound(pre: Vector3, cn: Vector3) -> void:
	var v := pre.bounce(cn) * rebound_keep
	if _press_t < 0.2:
		v *= 1.14  # pressed right before the hit: pumped bounce
	v = v.limit_length(launch_max * 1.1)
	var out := v.dot(cn)
	if out < 4.5:
		v += cn * (4.5 - out)
	velocity = v
	if v.length() > 9.0:
		_launch_t = maxf(_launch_t, 0.3)
	_n = cn
	visual.squash(0.6)
	_splat_at(_center() - cn * BODY_R, 0.6)
	_play_sfx("bounce", -4.0, randf_range(1.0, 1.15))


# ------------------------------------------------------------------ elastic & hardened

## 彈性 touching something in the air. Returns true when the contact was handled.
func _elastic_contact(pre: Vector3, cn: Vector3, into: float, collider: Object) -> bool:
	_tent_shots = 1
	if _space_held and _regrab <= 0.0 and _can_stick(cn, collider):
		# Catch the surface and keep the impact as a head start on the charge.
		_stick(cn, pre)
		_charging = true
		_aim_n = cn
		_charge = clampf(into / launch_max, 0.0, 0.7)
		return true
	if (cn.y > 0.85 or (cn.y > 0.6 and _is_slope(collider))) and into < 3.0 and _can_stick(cn, collider):
		if _regrab <= 0.0 and not _rope_attached():
			_stick(cn, pre)  # bounces have died down: settle on the floor (and roll down a ramp)
			return true
		return false
	if into < 1.0:
		return false
	var v := pre.bounce(cn) * elastic_restitution
	if _press_t < 0.2:
		v *= 1.14  # Space pressed right before the hit: pumped bounce
	v = v.limit_length(launch_max * 1.15)
	if cn.y < 0.65:
		var out := v.dot(cn)
		if out < 2.5:
			v += cn * (2.5 - out)
	velocity = v
	if v.length() > 9.0:
		_launch_t = maxf(_launch_t, 0.3)
	visual.squash(lerpf(0.85, 0.55, clampf(into / 12.0, 0.0, 1.0)))
	_splat_at(_center() - cn * _body_r(), clampf(into / 12.0, 0.2, 0.7))
	_play_sfx("bounce", lerpf(-12.0, -4.0, clampf(into / 12.0, 0.0, 1.0)), randf_range(1.0, 1.18))
	return true


## 硬化: a slick, polished stone. Nothing grips: it slides on every surface, keeps
## its momentum, and is hard to steer or stop. No bouncing; it rams.
func _hard_move(delta: float, input: Vector2) -> void:
	_update_squish(delta, false)
	var ramp := Vector3.ZERO if _tent_state == Tent.ATTACHED or velocity.y > 2.0 else _slope_below()
	var along := Vector3(ramp.y, -ramp.x, 0.0)
	var was_ramp := _on_ramp
	_on_ramp = ramp != Vector3.ZERO
	var v0 := velocity
	velocity.y = maxf(velocity.y - hard_gravity * delta, -hard_max_fall)
	var on_f := is_on_floor()
	if _tent_state == Tent.ATTACHED:
		_rope_physics(delta, input)
	elif _on_ramp:
		# On a ramp the stone rolls downhill and gathers speed; pushing uphill is too
		# weak to climb it without a run-up.
		var s := _ramp_s if was_ramp else v0.dot(along)
		s += hard_gravity * hard_slope_pull * ramp.x * delta + input.x * 3.0 * delta
		_ramp_s = clampf(s, -hard_max_roll, hard_max_roll)
		# Purely along the ramp: pressing into it would turn into a sideways shove,
		# since move_and_slide drops the into-floor part. floor_snap keeps it on.
		velocity = along * _ramp_s
	elif was_ramp and on_f:
		# Rolled off the ramp onto flat ground: carry the whole speed on.
		velocity.x = signf(v0.x) * absf(_ramp_s)
	elif on_f:
		# Slick: no grip, so the slide carries on and the input only nudges it.
		var vx := velocity.x
		if input.x == 0.0:
			vx = move_toward(vx, 0.0, hard_friction * delta)
		elif vx != 0.0 and signf(input.x) != signf(vx):
			vx = move_toward(vx, 0.0, hard_brake * delta)
		elif absf(vx) < hard_roll_speed:
			vx = move_toward(vx, input.x * hard_roll_speed, hard_accel * delta)
		else:
			vx = move_toward(vx, 0.0, hard_friction * delta)  # faster than a push: just coast
		velocity.x = vx
	elif input.x != 0.0:
		velocity.x = move_toward(velocity.x, input.x * air_speed * 0.6, air_accel * 0.2 * delta)
	if input.x != 0.0:
		facing = 1 if input.x > 0.0 else -1
	up_direction = Vector3.UP
	floor_max_angle = deg_to_rad(50.0 if ramp != Vector3.ZERO else 36.0)
	floor_snap_length = 0.5 if ramp != Vector3.ZERO else 0.25
	var pre := velocity
	_recent_speed = maxf(_recent_speed, pre.length())
	move_and_slide()
	if on_f and not _on_ramp and _tent_state != Tent.ATTACHED and absf(pre.x) > 0.3 \
			and absf(velocity.x) < absf(pre.x) * 0.5:
		# Slick: a small floor-angled lip (a basin rim, a seam) doesn't stop the slide dead;
		# the speed is turned along the lip so the stone rides up and over it.
		for i in get_slide_collision_count():
			var ln := get_slide_collision(i).get_normal()
			ln.z = 0.0
			if ln.y > 0.6 and ln.y < 0.98 and ln.x * pre.x < 0.0:
				ln = ln.normalized()
				velocity = Vector3(ln.y, -ln.x, 0.0) * signf(pre.x) * maxf(absf(pre.x), 1.6) * 0.92
				break
	if _on_ramp and _tent_state != Tent.ATTACHED:
		# Keep only the speed it really made along the ramp (a wall stops it).
		var real := get_real_velocity().dot(along)
		if absf(real) < absf(_ramp_s):
			_ramp_s = real
		velocity = along * _ramp_s
	floor_snap_length = 0.0
	floor_max_angle = deg_to_rad(80.0)
	_g_vis = hard_gravity
	if on_f and absf(velocity.x) > 0.5:
		_step_dist += absf(velocity.x) * delta
		if _step_dist > 1.1:
			_step_dist = 0.0
			_play_sfx("step", -10.0, randf_range(0.5, 0.62))
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var cn := col.get_normal()
		cn.z = 0.0
		if cn.length() < 0.1:
			continue
		cn = cn.normalized()
		var into := -pre.dot(cn)
		var hit := col.get_collider()
		if hit and hit.has_method("smash_by_player") and into > 2.5:
			hit.smash_by_player(pre)
		if into > 7.0:
			var k := clampf(into / hard_max_fall, 0.3, 1.0)
			_shake = maxf(_shake, 0.1 + 0.2 * k)
			_play_sfx("land", lerpf(-7.0, 0.0, k), lerpf(0.7, 0.5, k))
			FX.burst_3d(get_parent(), _center() - cn * _body_r(), Color(0.5, 0.55, 0.55, 0.8),
				int(6 + 10 * k), Vector2(1.5, 4.5), cn, 70.0, -18.0, Vector2(0.3, 0.7), 0.5, false)
			visual.squash(0.85)
			break


# ------------------------------------------------------------------ tentacle rope

func _form_tentacle_range() -> float:
	if fledgling:
		return 4.2
	if form == Form.ELASTIC:
		return tentacle_range * 1.15
	if form == Form.HARD:
		return tentacle_range * 0.78
	return tentacle_range


func _update_tentacle(delta: float) -> void:
	var held := Input.is_action_pressed("tentacle")
	var down := held and not _tent_held
	_tent_held = held
	var max_range := _form_tentacle_range()
	_grip_pulse = move_toward(_grip_pulse, 0.0, delta * 4.0)
	if down and _tent_state != Tent.EXTEND and _tent_state != Tent.ATTACHED and not _sling_active:
		# No shot limit for now (_tent_shots is still tracked if a limit comes back).
		# Re-firing while the last one is still drooping or slurping back is allowed.
		_tent_dir = _assist_aim(_tentacle_aim(), max_range)
		if is_instance_valid(pull_latch):
			var reach := pull_latch.global_position - _center()
			if reach.length() <= max_range and reach.length() > 0.05:
				_tent_dir = reach.normalized()
		_tent_len = 0.0
		_wraps.clear()
		_wrap_sign.clear()
		_ret_path.clear()
		_tent_state = Tent.EXTEND
		visual.sling_snap(Vector2(_tent_dir.x, _tent_dir.y), 0.16)  # the body lurches into the throw
		_play_sfx("sling_stretch", -8.0, [1.35, 1.55, 0.82][form])

	match _tent_state:
		Tent.EXTEND:
			var c := _center()
			var prev := _tent_len
			var spd := tentacle_speed * (1.15 if form == Form.ELASTIC else (0.82 if form == Form.HARD else 1.0))
			_tent_len = minf(_tent_len + spd * delta, max_range)
			var q := PhysicsRayQueryParameters3D.create(c + _tent_dir * prev, c + _tent_dir * _tent_len)
			q.exclude = [get_rid()]
			var hit := get_world_3d().direct_space_state.intersect_ray(q)
			if is_instance_valid(pull_latch):
				var tip := c + _tent_dir * _tent_len if hit.is_empty() else hit.position as Vector3
				var point := pull_latch.global_position
				var nearest := Geometry3D.get_closest_point_to_segment(point,q.from,tip)
				if c.distance_to(point) <= max_range and nearest.distance_to(point) < 0.39:
					_start_tentacle_droop(point, -_tent_dir)
					latch_pulled.emit()
					return
			if not hit.is_empty():
				_grip_normal = hit.normal
				_tent_anchor = (hit.position as Vector3) + _grip_normal * 0.04
				_tent_anchor.z = 0.0
				_tent_len = c.distance_to(_tent_anchor)
				if _tentacle_can_grip(hit.collider) and ((has_ceiling and not fledgling) or _grip_normal.y >= -0.15):
					_attach_tentacle(hit.collider as Node3D, held)
				else:
					_start_tentacle_droop(_tent_anchor, (hit.normal as Vector3) * 2.5)
					_play_sfx("bump", -10.0, 1.6)
			elif _tent_len >= max_range:
				_tent_anchor = c + _tent_dir * _tent_len
				_start_tentacle_droop(_tent_anchor, _tent_dir * 1.2)
		Tent.ATTACHED:
			_tent_t += delta
			_update_wraps()
			if _tent_state != Tent.ATTACHED:
				return
			var snap_lim := max_range * (2.3 if form == Form.ELASTIC else 1.85)
			var total := _rope_fixed_len() + _center().distance_to(_rope_pivot())
			if not held:
				_release_tentacle(_tent_t < 0.18)
			elif total > snap_lim:
				_release_tentacle(false)  # stretched too far: it snaps
			else:
				_rope_goo_fx(delta)
		Tent.DROOP:
			_tent_droop_t += delta
			var c := _center()
			_tent_tip_vel.y -= gravity * 0.85 * delta
			_tent_tip_vel *= exp(-2.8 * delta)
			var next_tip := _tent_tip + _tent_tip_vel * delta
			# Keep drooping tip tethered within current length like a limp wet noodle.
			var rel := next_tip - c
			var dist := rel.length()
			if dist > _tent_len and dist > 0.01:
				var dir_out := rel / dist
				next_tip = c + dir_out * _tent_len
				var v_out := _tent_tip_vel.dot(dir_out)
				if v_out > 0.0:
					_tent_tip_vel -= dir_out * v_out
			# Rest gently on floors/walls instead of clipping into rock.
			var dq := PhysicsRayQueryParameters3D.create(_tent_tip, next_tip)
			dq.exclude = [get_rid()]
			var dhit := get_world_3d().direct_space_state.intersect_ray(dq)
			if not dhit.is_empty():
				next_tip = (dhit.position as Vector3) + (dhit.normal as Vector3) * 0.06
				_tent_tip_vel *= 0.25
			_tent_tip = next_tip
			# Lazily ooze back in after drooping limply; faster once the player lets go.
			var shrink := 1.8 if (held and _tent_droop_t < 0.65) else (12.0 if not held else 5.5)
			_tent_len = maxf(_tent_len - shrink * delta, 0.0)
			if _tent_len <= 0.15:
				_tent_len = 0.0
				_tent_state = Tent.IDLE
		Tent.RETRACT:
			if _tent_peel > 0.0:
				# The sucker clings for a moment, stretching, before it pops off the rock.
				_tent_peel -= delta
				_tent_len = _path_len(_center(), _ret_path)
				if _tent_peel <= 0.0 and not _ret_path.is_empty():
					_splat_at(_ret_path.back(), 0.22)
					_play_sfx("step", -12.0, 1.6)
			else:
				_tent_len = maxf(_tent_len - tentacle_speed * 1.6 * delta, 0.0)
				if _tent_len <= 0.0:
					_tent_state = Tent.IDLE
					_ret_path.clear()
					visual.squash(1.12)  # the goo slurps back into the body


func _start_tentacle_droop(tip_world: Vector3, init_vel: Vector3) -> void:
	_tent_state = Tent.DROOP
	_tent_droop_t = 0.0
	_tent_tip = tip_world
	_tent_tip_vel = velocity * 0.35 + init_vel


func _tentacle_aim() -> Vector3:
	var c := _center()
	if _mouse_aim_t > 0.0:
		var m := _mouse_world_xy()
		var d := Vector3(m.x - c.x, m.y - c.y, 0.0)
		if d.length() > 0.3:
			return d.normalized()
	var input := Vector2(Input.get_axis("move_left", "move_right"), Input.get_axis("move_down", "move_up"))
	if input.length() > 0.3:
		return Vector3(input.x, input.y, 0.0).normalized()
	return Vector3(facing * 0.5, 0.866, 0.0)


func _tentacle_can_grip(collider: Object) -> bool:
	if not (collider is Node):
		return false
	var n := collider as Node
	if n.is_in_group("slick"):
		return false
	if n.is_in_group("shortcut_gate") and String(n.get("kind")) == "impact":
		return false
	return true


func _attach_tentacle(body: Node3D, held: bool) -> void:
	_tent_state = Tent.ATTACHED
	_tent_t = 0.0
	_tent_body = body if body is AnimatableBody3D else null
	if _tent_body:
		_tent_local = _tent_body.global_transform.affine_inverse() * _tent_anchor
	_rope_len = maxf(_center().distance_to(_tent_anchor), 0.35 if form == Form.NORMAL else 1.2)
	_wraps.clear()
	_wrap_sign.clear()
	_prev_c = _center()
	_ripple_t = 0.3
	_grip_pulse = 1.0
	visual.arm_grip_pulse()
	visual.arm_ripple(0.55, true)  # a gulp of goo runs back down the arm
	_splat_at(_tent_anchor, 0.35)
	_play_sfx("land", -8.0, [1.45, 1.65, 0.78][form])
	if _stuck or _anchored:
		_let_go(Vector3.ZERO)
	if not held:
		_release_tentacle(true)


func _tent_world_anchor() -> Vector3:
	if _tent_body and is_instance_valid(_tent_body):
		return _tent_body.global_transform * _tent_local
	return _tent_anchor


func _rope_attached() -> bool:
	return _tent_state == Tent.ATTACHED


## Lets go of the rope. Behavior preserves each form's core identity:
## - NORMAL (Sticky): quick tap gives a gentle short pull to reach walls (no high jump).
## - ELASTIC (Rubber): taut bungee release snaps & launches; quick tap yanks briskly.
## - HARD (Stone): never yanks upward; releases cleanly with heavy wrecking-ball momentum.
## Letting go mid-swing keeps the momentum (with a little lift) so arcs carry on.
func _release_tentacle(tug: bool) -> void:
	if _tent_state != Tent.ATTACHED:
		return
	var c := _center()
	var piv := _rope_pivot()
	var d := c.distance_to(piv)
	var total := _rope_fixed_len() + d
	var stretch := total - _rope_len
	_ret_path = _rope_path_from_body()
	_tent_anchor = _tent_world_anchor()
	_wraps.clear()
	_wrap_sign.clear()
	_tent_body = null
	_tent_len = total
	_tent_peel = 0.0 if form == Form.HARD else 0.09
	_tent_state = Tent.RETRACT
	if _stuck or _anchored or d < 0.05:
		return
	var dir := (piv - c) / d
	match form:
		Form.NORMAL:
			if tug:
				velocity = velocity * 0.35 + dir * (tug_speed * 0.68)
				visual.sling_snap(Vector2(dir.x, dir.y), 0.32)
				_play_sfx("sling_release", -8.0, 1.15)
			else:
				_swing_pop()
		Form.ELASTIC:
			if stretch > 0.35:
				var k := clampf(stretch / 2.8, 0.0, 1.0)
				velocity = (velocity * 0.45 + dir * lerpf(5.5, 13.5, k)).limit_length(22.0)
				if k > 0.50:
					_launch_t = maxf(_launch_t, 0.45)
				_shake = maxf(_shake, 0.04 + 0.09 * k)
				visual.sling_snap(Vector2(dir.x, dir.y), 0.4 + 0.55 * k)
				_play_sfx("sling_release", lerpf(-6.0, -2.0, k), lerpf(1.05, 1.38, k))
			elif tug:
				velocity = velocity * 0.35 + dir * tug_speed + Vector3(0.0, 1.8, 0.0)
				visual.sling_snap(Vector2(dir.x, dir.y), 0.52)
				_play_sfx("sling_release", -5.5, 1.32)
			else:
				_swing_pop()
		Form.HARD:
			# Heavy stone ball: no upward tug; preserves pure pendulum momentum for smashing.
			pass


## Let go mid-swing: keep the speed, add a little lift on the way up.
func _swing_pop() -> void:
	if velocity.length() < 3.0:
		return
	velocity *= 1.06
	if velocity.y > 0.0:
		velocity.y += 1.4
	visual.squash(1.12)
	_play_sfx("sling_release", -12.0, 1.25)


## Rope swinging differentiated by form:
## - NORMAL (Sticky): viscous winch that steadily auto-reels & lightly damps the swing.
## - ELASTIC (Rubber): lively bungee cord that stretches under load & pumps big rubbery arcs.
## - HARD (Stone): rigid heavy wrecking-ball pendulum; too heavy to reel up, builds smashing momentum.
## The rope collides with rock: it pulls toward the nearest corner it is bent around, and
## only the length past that corner is free to swing.
func _rope_physics(delta: float, input: Vector2) -> void:
	var pivot := _rope_pivot()
	var fixed := _rope_fixed_len()
	var c := _center()
	var to := pivot - c
	var d := to.length()
	if d < 0.01:
		return
	var dir := to / d
	var max_len := _form_tentacle_range() + (2.4 if form == Form.ELASTIC else 1.2)
	if fledgling:
		max_len = _form_tentacle_range()
	var min_free := 0.30 if form == Form.NORMAL else (1.2 if _wraps.is_empty() else 0.6)
	var old_len := _rope_len
	match form:
		Form.NORMAL:
			if input.y > 0.3:
				_rope_len -= reel_speed * 2.0 * delta
			elif input.y < -0.3:
				_rope_len += reel_speed * 0.75 * delta
			else:
				_rope_len -= sticky_auto_reel * 1.25 * delta
		Form.ELASTIC:
			if input.y > 0.3:
				_rope_len -= reel_speed * delta
			elif input.y < -0.3:
				_rope_len += reel_speed * 1.15 * delta
		Form.HARD:
			# Too heavy to hoist upward with W; S pays out slack for a deeper wrecking-ball drop.
			if input.y < -0.3:
				_rope_len += reel_speed * 0.9 * delta
	_rope_len = clampf(_rope_len, fixed + min_free, maxf(max_len, fixed + min_free))
	var free := _rope_len - fixed

	var tan_base := Vector3(-dir.y, dir.x, 0.0)
	# Reeling in while swinging spins the swing up (angular momentum), like a real pendulum.
	var free_old := maxf(old_len - fixed, 0.05)
	if free < free_old and d >= free_old * 0.95 and form != Form.ELASTIC:
		var vt0 := velocity.dot(tan_base)
		velocity += tan_base * vt0 * (minf(free_old / free, 1.04) - 1.0)
	var vt := velocity.dot(tan_base)
	if input.x != 0.0:
		var tan := tan_base if tan_base.x * input.x >= 0.0 else -tan_base
		var pump_mult := 1.35 if form == Form.ELASTIC else (0.55 if form == Form.HARD else 0.95)
		var low := clampf(dir.y, 0.0, 1.0)  # under the pivot: pumping bites hardest at the bottom
		var with_motion := 1.2 if tan.dot(velocity) > 0.5 else 1.0
		velocity += tan * swing_accel * pump_mult * (0.6 + 0.7 * low) * with_motion * absf(input.x) * delta
	if form == Form.NORMAL:
		# Sticky goo damps the swing a little, mostly when you stop pumping.
		var damp := 0.15 if input.x != 0.0 else 0.45
		velocity -= tan_base * vt * (1.0 - exp(-damp * delta))

	var passive_grip := form == Form.NORMAL and absf(input.y) <= 0.3
	if d > free or (passive_grip and d - velocity.dot(dir) * delta > free):
		var outward := -velocity.dot(dir)
		if form == Form.ELASTIC:
			velocity += dir * (d - free) * 64.0 * delta
			if outward > 0.0:
				velocity += dir * outward * 0.04
		elif form == Form.HARD:
			if outward > 0.0:
				velocity += dir * outward
			velocity += dir * clampf((d - free) / delta * 0.55, 0.0, 12.0)
		elif passive_grip:
			# Under load the gel yields a little, then settles. Only damp radial
			# motion, leaving pendulum momentum and manual reeling intact.
			var stretch := d - free
			var radial_speed := outward - gravity * dir.y * delta
			var pull := maxf(0.0, 145.0 * stretch + 13.0 * radial_speed)
			var correction := maxf(pull * delta, outward - maxf(0.46 - stretch, 0.0) / delta)
			velocity += dir * minf(correction, maxf(0.0, outward + 6.0))
		else:
			if outward > 0.0:
				velocity += dir * outward
			velocity += dir * clampf((d - free) / delta * 0.35, 0.0, 8.5)
	velocity = velocity.limit_length(24.0)


# ------------------------------------------------------------------ rope collision

func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)


func _cross_z(a: Vector3, b: Vector3) -> float:
	return a.x * b.y - a.y * b.x


## The point the rope pulls toward: the nearest corner it bends around, else the anchor.
func _rope_pivot() -> Vector3:
	return _wraps.back() if not _wraps.is_empty() else _tent_world_anchor()


## Rope already laid along the rock (anchor -> corners), not free to swing.
func _rope_fixed_len() -> float:
	var total := 0.0
	var prev := _tent_world_anchor()
	for w in _wraps:
		total += prev.distance_to(w)
		prev = w
	return total


## The rope from the body outward: nearest corner first, ending at the anchor.
func _rope_path_from_body() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in range(_wraps.size() - 1, -1, -1):
		out.append(_wraps[i])
	out.append(_tent_world_anchor())
	return out


func _path_len(from: Vector3, path: Array[Vector3]) -> float:
	var total := 0.0
	var prev := from
	for p in path:
		total += prev.distance_to(p)
		prev = p
	return total


## The first [param length] metres of the rope from [param from] along [param path].
func _truncate_path(from: Vector3, path: Array[Vector3], length: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var prev := from
	var left := length
	for p in path:
		var seg := prev.distance_to(p)
		if seg >= left:
			out.append(prev.move_toward(p, left))
			return out
		out.append(p)
		left -= seg
		prev = p
	if out.is_empty():
		out.append(from)
	return out


## Rope collision: bends the rope around rock corners it swings against, and
## straightens it again when the slime swings back past the corner.
func _update_wraps() -> void:
	var c := _center()
	while not _wraps.is_empty():
		var w: Vector3 = _wraps.back()
		var prev: Vector3 = _wraps[_wraps.size() - 2] if _wraps.size() > 1 else _tent_world_anchor()
		if _cross_z(w - prev, c - w) * _wrap_sign.back() > 0.0:
			break  # still bent around this corner
		if not _ray(c, prev.move_toward(c, 0.15)).is_empty():
			break
		_wraps.pop_back()
		_wrap_sign.pop_back()
	for _guard in 2:
		var piv := _rope_pivot()
		if _ray(c, piv.move_toward(c, 0.15)).is_empty():
			break
		var corner := _find_corner(piv, c)
		if corner == Vector3.INF or corner.distance_to(piv) < 0.25 or corner.distance_to(c) < 0.25:
			break
		var sgn := signf(_cross_z(corner - piv, c - corner))
		if sgn == 0.0:
			break
		if _wraps.size() >= 8:
			_release_tentacle(false)
			return
		_wraps.append(corner)
		_wrap_sign.append(sgn)
		_splat_at(corner, 0.14)  # a dab of goo glued onto the corner
		_play_sfx("step", -14.0, 1.4)
	_prev_c = c


## Where the rope catches: slide from last frame's (clear) position toward now until the
## line just touches rock, take that grazing contact and nudge it out of the rock.
func _find_corner(piv: Vector3, c: Vector3) -> Vector3:
	var lo := _prev_c
	var hi := c
	if _ray(lo, piv.move_toward(lo, 0.15)).is_empty():
		for _i in 7:
			var mid := lo.lerp(hi, 0.5)
			if _ray(mid, piv.move_toward(mid, 0.15)).is_empty():
				lo = mid
			else:
				hi = mid
	var h1 := _ray(hi, piv.move_toward(hi, 0.15))
	if h1.is_empty():
		return Vector3.INF
	var p: Vector3 = h1.position
	var nrm: Vector3 = h1.normal
	var h2 := _ray(piv.move_toward(hi, 0.15), hi)
	if not h2.is_empty() and (h2.position as Vector3).distance_to(p) < 0.8:
		p = (p + (h2.position as Vector3)) * 0.5
		nrm += h2.normal as Vector3
	nrm.z = 0.0
	if nrm.length() < 0.01:
		return Vector3.INF
	var out := p + nrm.normalized() * 0.12
	out.z = 0.0
	return out


## Aim help: if the straight shot would find nothing to grip, try a few nearby angles
## and take the closest one that does.
func _assist_aim(dir: Vector3, max_range: float) -> Vector3:
	var c := _center()
	for a: float in [0.0, 0.09, -0.09, 0.18, -0.18, 0.27, -0.27]:
		var d2 := dir.rotated(Vector3(0.0, 0.0, 1.0), a)
		var hit := _ray(c, c + d2 * max_range)
		if not hit.is_empty() and _tentacle_can_grip(hit.collider) \
				and c.distance_to(hit.position as Vector3) > 0.9:
			return d2
	return dir


## Sticky goo while hanging on the rope: contraction ripples run down the arm while it
## reels in, and now and then a drop of goo falls off it.
func _rope_goo_fx(delta: float) -> void:
	if form == Form.HARD:
		return
	_ripple_t -= delta
	if _ripple_t <= 0.0:
		var fast := Input.is_action_pressed("move_up")
		_ripple_t = (0.24 if fast else 0.45) if form == Form.NORMAL else 0.9
		visual.arm_ripple(0.5 if form == Form.NORMAL else 0.3, true)
	_rope_drip_t -= delta
	if _rope_drip_t <= 0.0:
		_rope_drip_t = randf_range(0.35, 0.8)
		var c := _center()
		var piv := _rope_pivot()
		var p := c.lerp(piv, randf_range(0.25, 0.9))
		FX.burst_3d(get_parent(), p, Color(0.25, 0.95, 0.5, 0.85), 1, Vector2(0.1, 0.4),
			Vector3.DOWN, 15.0, -14.0, Vector2(0.18, 0.3), 0.7, false)


## The tentacle is the slime's own jelly: SlimeVisual pulls a pseudopod out of the body
## that reaches the flying tip, the anchor, or the nearest rock corner the rope is bent
## around; past that corner the goo continues as a tube glued around each corner.
func _draw_tentacle(delta: float) -> void:
	visual.contact_normal = Vector2(_grip_normal.x, _grip_normal.y) if _tent_state == Tent.ATTACHED and _wraps.is_empty() else Vector2.ZERO
	if _tent_state == Tent.IDLE:
		visual.set_arm(false, Vector3.ZERO)
		if _rope_vis:
			_rope_vis.clear()
		return
	var c := _center()
	var wiggle := 0.0 if form == Form.HARD else 1.0
	var sag := 0.0
	var thin := 1.0
	var sucker_end := false
	var chain: Array[Vector3] = []  # body side first; chain[0] is where the body arm reaches
	match _tent_state:
		Tent.ATTACHED:
			chain = _rope_path_from_body()
			wiggle = 0.0
			sucker_end = true
			var piv := chain[0]
			var d := c.distance_to(piv)
			var free := maxf(_rope_len - _rope_fixed_len(), 0.05)
			sag = maxf(free - d, 0.0) * (0.25 if form == Form.HARD else 0.45)
			thin = clampf(sqrt(free / maxf(d, 0.05)), 0.55, 1.1)  # stretched goo gets thinner
			if d >= free * 0.98:
				var dir := (piv - c) / maxf(d, 0.01)
				var pull_vis := clampf((d - free) / 2.5, 0.18, 0.85) if form == Form.ELASTIC else (0.12 if form == Form.HARD else 0.32)
				if form == Form.NORMAL:
					var load_factor := smoothstep(0.0, 0.38, d - free)
					pull_vis = 0.19 + 0.35 * load_factor
					thin *= 1.0 - 0.22 * load_factor
				visual.sling_pull = Vector2(dir.x, dir.y) * pull_vis
		Tent.EXTEND:
			chain = [c + _tent_dir * _tent_len]
		Tent.DROOP:
			chain = [_tent_tip]
			wiggle = 0.0 if form == Form.HARD else 0.18
			sag = clampf(0.28 + _tent_droop_t * 1.6, 0.28, 1.45)
		_:
			if _tent_peel > 0.0:
				chain = _ret_path.duplicate()
				sucker_end = true
				thin = 0.7  # stretched thin as the sucker clings on
				wiggle = 0.0
			else:
				chain = _truncate_path(c, _ret_path, _tent_len)
				wiggle = 0.0 if form == Form.HARD else 0.4
	if chain.is_empty():
		chain = [c]
	var lone := chain.size() == 1
	visual.set_arm(true, chain[0], wiggle, sag if lone else 0.0, lone, thin)
	if _rope_vis:
		if lone:
			_rope_vis.clear()
		else:
			var r_tip := 0.6 * 0.17 * clampf(thin, 0.45, 1.3)
			_rope_vis.draw(PackedVector3Array(chain), r_tip, r_tip * 0.8, sucker_end, _grip_pulse, delta)


func _try_absorb_crystal() -> void:
	var best: Node3D = null
	var best_d := 0.0
	for n in get_tree().get_nodes_in_group("absorbable"):
		var node := n as Node3D
		if node == null or (node.has_method("can_absorb") and not node.can_absorb()):
			continue
		# Big things (bosses) can be reached from further away.
		var reach: float = node.absorb_range() if node.has_method("absorb_range") else 2.6
		var d := node.global_position.distance_to(global_position) - reach
		if d < best_d:
			best_d = d
			best = node
	if best == null:
		return
	var col := Color(0.4, 1.0, 1.0)
	if "crystal_color" in best:
		col = best.crystal_color
	if best.has_method("absorb"):
		best.absorb()
	_glow_boost = 1.0
	_glow_color = col
	_absorb_fx(best.global_position + Vector3(0.0, 0.6, 0.0), col)
	LightWave.send(self, global_position, 0.6, 8.0, 1.2)


func _absorb_fx(from: Vector3, col: Color) -> void:
	visual.squash(1.3)
	_play_sfx("crystal_refresh", -3.0, 0.8)
	FX.burst_3d(get_parent(), from, Color(col.r * 1.4, col.g * 1.4, col.b * 1.4, 0.9), 16,
		Vector2(1.5, 4.0), (global_position - from).normalized(), 40.0, 0.0,
		Vector2(0.3, 0.7), 0.5, true)


# ------------------------------------------------------------------ after move

func _after_move(delta: float, input: Vector2) -> void:
	var on_floor := is_grounded()

	# Remember a safe spot to recover to after thorns or falls.
	if on_floor and not _charging:
		_safe_timer += delta
		if _safe_timer > 0.4 and _ground_at(-0.52) and _ground_at(0.52):
			_safe_pos = global_position
	else:
		_safe_timer = 0.0

	# Light soaked up with 同化 fades slowly back to the slime's own glow.
	if glow:
		_glow_boost = maxf(_glow_boost - delta / glow_time, 0.0)
		var k := smoothstep(0.0, 0.25, _glow_boost)
		glow.light_color = _base_glow_color.lerp(_glow_color, k)
		glow.light_energy = _base_glow_energy + 1.6 * k
		glow.omni_range = _base_glow_range + 7.0 * k
		visual.set_absorbed_glow(k, _glow_color)

	# Smooth camera with look-ahead & peek up/down while resting.
	var look := 0.0
	if on_floor and not _sling_active and not _charging and input.x == 0.0 and absf(_tan_v) < 0.15:
		var v := input.y
		_look_timer = _look_timer + delta if v != 0.0 else 0.0
		if _look_timer > 0.45:
			look = v * 5.2
	else:
		_look_timer = 0.0
	_cam_lift = lerpf(_cam_lift, _view_lift(), 1.0 - exp(-1.5 * delta))
	var target_off := Vector3(facing * 1.6, 1.2 + _cam_lift + look, 23.5)
	if not _stuck and not _anchored:
		target_off.x += clampf(velocity.x * 0.18, -2.6, 2.6)  # look ahead while flying / swinging
	_cam_offset = _cam_offset.lerp(target_off, 1.0 - exp(-2.6 * delta))
	var desired := global_position + _cam_offset
	if not is_nan(cam_height):
		desired.y = cam_height
	desired.x = clampf(desired.x, level_bounds.position.x + 15.5, level_bounds.end.x - 15.5)
	desired.y = clampf(desired.y, level_bounds.position.y + 8.5, level_bounds.end.y - 8.5)
	_cam_world = _cam_world.lerp(desired, 1.0 - exp(-5.0 * delta))
	_shake = move_toward(_shake, 0.0, delta * 1.1)
	# The ground shudders: a heavy sway that dies away, not a flicker from frame to frame.
	_shake_t = _shake_t + delta if _shake > 0.0 else 0.0
	var jitter := Vector3(sin(_shake_t * 47.0) + 0.5 * sin(_shake_t * 83.0 + 1.3),
		cos(_shake_t * 41.0 + 0.4) + 0.5 * sin(_shake_t * 71.0), 0.0) * (0.62 * _shake * smoothstep(0.0, 0.05, _shake))
	camera.global_position = _cam_world + jitter
	var look_target := Vector3(
		lerpf(_cam_world.x, global_position.x, 0.22),
		lerpf(_cam_world.y, global_position.y + 0.6, 0.18),
		0.0
	)
	camera.look_at(look_target, Vector3.UP)
	var target_fov := 44.5 if is_launching() else 42.0
	camera.fov = lerpf(camera.fov, target_fov, 1.0 - exp(-8.0 * delta))

	var ledge := 0.0
	if on_floor and not _sling_active and not _charging and input.x == 0.0 and absf(_tan_v) < 0.15 and not _ground_at(0.0):
		var l := _ground_at(-0.46)
		var r := _ground_at(0.46)
		if l != r:
			ledge = 1.0 if l else -1.0
	var holding := _stuck or _anchored
	if _sling_active:
		if not holding:
			_cancel_sling()
		else:
			var c := _anchor_pos if _anchored else _center()
			_sling_pull_vec = _mouse_world_xy() - Vector2(c.x, c.y)
			if _aim_pull_smooth == Vector2.ZERO:
				_aim_pull_smooth = _sling_pull_vec
			else:
				_aim_pull_smooth = _aim_pull_smooth.lerp(_sling_pull_vec, 1.0 - exp(-34.0 * delta))
			var plen := _aim_pull_smooth.length()
			if plen > 0.05:
				var pwr := clampf(plen / sling_max_pull, 0.0, 1.0)
				var valid := _sling_can_launch(_aim_pull_smooth)
				_charge = pwr if valid else 0.0
				visual.sling_pull = (_aim_pull_smooth / plen) * pwr
			else:
				_charge = 0.0
				visual.sling_pull = Vector2.ZERO
			_update_aim_line()
	elif _charging and _is_elastic() and holding:
		# Holding Spacebar to charge: coil & squash dramatically + show 3D parabolic aim line!
		if _space_can_launch(input):
			var dir := _space_launch_dir(input)
			var spd := lerpf(launch_min, launch_max, _charge)
			visual.sling_pull = -Vector2(dir.x, dir.y) * (_charge * 1.25)
			if _charge >= 0.06:
				_draw_aim_arc(dir, spd, _charge, false)
			else:
				_hide_aim_line()
		else:
			# Aiming into the surface: no launch, but still stretch the jelly for the cute wobble.
			visual.sling_pull = -input.normalized() * (_charge * 0.85)
			_hide_aim_line()
	else:
		visual.sling_pull = Vector2.ZERO
		_hide_aim_line()

	_draw_tentacle(delta)

	visual.squish = _squish
	visual.set_state(velocity, facing, holding, _stuck and absf(_n.y) < 0.6,
		is_launching(), ledge, _g_vis)
	visual.set_gravity_dir(-_n if _stuck else Vector3.DOWN)
	visual.set_surface_normal(Vector2(_n.x, _n.y) if _stuck else Vector2.UP)
	if GRASS_MAT:
		GRASS_MAT.set_shader_parameter("player_pos", global_position)
	var here := Vector2(global_position.x, global_position.y + 0.5)
	_wake = here if _wake.distance_to(here) > 14.0 else _wake.lerp(here, 1.0 - exp(-1.1 * delta))
	RenderingServer.global_shader_parameter_set("slime_light", Vector4(here.x, here.y, _wake.x, _wake.y))

	if not _dead and not _warping and global_position.y < kill_y:
		_hazard_loss()


func _play_sfx(sound_name: String, vol := 0.0, pitch := 1.0) -> void:
	if has_node("/root/SFX"):
		get_node("/root/SFX").play(sound_name, vol, pitch)


func _ground_at(dx: float) -> bool:
	var from := global_position + Vector3(dx, 0.14, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -0.45, 0.0))
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return not hit.is_empty() and not (hit.collider is MovingPlatform or hit.collider is CrumblePlatform or hit.collider is ShortcutGate)


func _splat_at(pos: Vector3, strength: float) -> void:
	splat.global_position = pos
	splat.amount = maxi(4, int(14 * strength))
	splat.restart()
	if strength > 0.32:
		LightWave.touch(self, pos, clampf(strength, 0.0, 1.0))  # the moss feels it


## Over thick rock the picture lifts, so half of it isn't solid ground; where there is
## anything to see below (a drop, a pool, thorns) it comes back down.
func _view_lift() -> float:
	if cave == null:
		return 0.0
	var at := Vector2i(floori((global_position.x - CaveLevel.X0) / CaveLevel.CELL),
		floori((CaveLevel.Y_TOP - global_position.y) / CaveLevel.CELL))
	if at == _cam_cell:
		return _cam_want
	_cam_cell = at
	var ground := at.y + 1
	while ground < at.y + 7 and not cave.solid(at.x, ground):
		ground += 1
	var below := 0.0
	var above := 0.0
	for c in range(at.x - 7, at.x + 8):
		var near := 1.0 if absi(c - at.x) < 6 else 0.5
		for k in 4:
			if not cave.solid(c, ground + k) and not cave.is_slope(c, ground + k):
				below += near / 52.0
			if not cave.solid(c, at.y - 4 - k):
				above += near / 52.0
	_cam_want = 3.2 * (1.0 - smoothstep(0.02, 0.20, below)) * smoothstep(0.12, 0.45, above) \
		* (1.0 - smoothstep(3.0, 6.0, float(ground - at.y)))
	return _cam_want


func reset_camera() -> void:
	_cam_lift = _view_lift()
	_cam_offset.y = 1.2 + _cam_lift
	_cam_world = global_position + _cam_offset
	_cam_world.x = clampf(_cam_world.x, level_bounds.position.x + 15.5, level_bounds.end.x - 15.5)
	_cam_world.y = clampf(_cam_world.y, level_bounds.position.y + 8.5, level_bounds.end.y - 8.5)
	camera.global_position = _cam_world


func respawn() -> void:
	# Always respawn at the last checkpoint (癒光靈泉 or root lantern), healed.
	_bench_respawn_at(_bench_pos)
	_safe_pos = _bench_pos
	hp = max_hp
	hp_changed.emit(hp, max_hp)


func _bench_respawn_at(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	_stuck = false
	_anchored = false
	_squishing = false
	_squish = 0.0
	if collision and collision.shape is SphereShape3D:
		(collision.shape as SphereShape3D).radius = BODY_R
		collision.position.y = BODY_R
	_cancel_sling()
	_release_tentacle(false)
	_tent_state = Tent.IDLE
	_wraps.clear()
	_wrap_sign.clear()
	_ret_path.clear()
	visual.set_arm(false, Vector3.ZERO)
	if _rope_vis:
		_rope_vis.clear()
	_tent_shots = 1
	_regrab = 0.0
	_tan_v = 0.0
	_n = Vector3.UP
	_hitstop = 0.0
	_invuln = 0.9
	_dead = false
	visual.visible = true
	visual.reset_reactions()
	reset_camera()
	set_physics_process(true)

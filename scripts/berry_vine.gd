class_name BerryVine
extends Node3D
## 漿果藤: a vine hanging from a ceiling with glowing berries near its tip.
##   彈性 bouncing into it fast, or 硬化 ramming it, shakes the ripe berries loose
##   (GlowBerry: 同化 them for their light). 黏性 only brushes it aside.
## Berries grow back.

const REGROW := 18.0
const TOUCH := Player.BODY_R + 0.3
const ACTIVE_RANGE := 25.0

var length := 2.5
var color := Color(0.5, 1.4, 0.9)

var _player: Player
var _pivot: Node3D
var _angle := 0.0
var _ang_vel := 0.0
var _t := 0.0
var _touch_cd := 0.0
var _berries: Array[MeshInstance3D] = []
var _grow: Array[float] = []


func _ready() -> void:
	_t = randf() * 20.0
	_pivot = Node3D.new()
	add_child(_pivot)
	var vine_mat := _emissive(Color(0.12, 0.3, 0.26), 0.25)
	var leaf_mat := _emissive(Color(color.r * 0.25, color.g * 0.35, color.b * 0.3), 0.4)
	var berry_mat := _emissive(color, 1.0)
	# Stem: two strands twisting a little around each other.
	for k in 2:
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.035
		cyl.bottom_radius = 0.022
		cyl.height = length
		cyl.radial_segments = 6
		cyl.rings = 1
		var mi := _mesh(cyl, vine_mat, Vector3((k - 0.5) * 0.05, -length * 0.5, 0.0))
		mi.rotation.z = (k - 0.5) * 0.03
	# Leaves along it.
	var n_leaf := int(length * 2.2)
	for i in n_leaf:
		var y := -length * (0.12 + 0.8 * float(i) / maxf(n_leaf - 1, 1))
		var side := 1.0 if i % 2 == 0 else -1.0
		var leaf := _mesh(_sphere(0.1), leaf_mat, Vector3(side * 0.1, y, randf_range(-0.05, 0.05)))
		leaf.scale = Vector3(1.6, 0.4, 0.9)
		leaf.rotation.z = side * -0.6
	# A cluster of berries at the tip.
	for i in 5:
		var a := float(i) * 1.26
		var p := Vector3(cos(a) * 0.12, -length + 0.08 + float(i % 3) * 0.16, sin(a) * 0.1)
		var b := _mesh(_sphere(0.1), berry_mat, p)
		_berries.append(b)
		_grow.append(1.0)


func _physics_process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Player
		if _player == null:
			return
	if _player.global_position.distance_squared_to(global_position) > ACTIVE_RANGE * ACTIVE_RANGE:
		return
	_t += delta
	_touch_cd = maxf(_touch_cd - delta, 0.0)
	_contact()
	# Pendulum, damped, with a faint idle sway.
	_ang_vel += (-9.8 / length * sin(_angle) + sin(_t * 0.7) * 0.05) * delta
	_ang_vel *= exp(-0.9 * delta)
	_angle = clampf(_angle + _ang_vel * delta, -1.1, 1.1)
	_pivot.rotation.z = _angle
	for i in _berries.size():
		if _grow[i] < 1.0:
			_grow[i] = minf(_grow[i] + delta / REGROW, 1.0)
		var s := smoothstep(0.0, 1.0, _grow[i])
		_berries[i].scale = Vector3.ONE * maxf(s, 0.001)


func _contact() -> void:
	var c := _player.global_position + Vector3(0.0, Player.BODY_R, 0.0)
	var top := global_position
	var tip := top + Vector3(sin(_angle) * length, -cos(_angle) * length, 0.0)
	var seg := tip - top
	seg.z = 0.0
	var rel := c - top
	rel.z = 0.0
	var s := clampf(rel.dot(seg) / seg.length_squared(), 0.0, 1.0)
	if rel.distance_to(seg * s) > TOUCH or _touch_cd > 0.0:
		return
	_touch_cd = 0.35
	var v := _player.velocity
	var strong := (_player.form == Player.Form.ELASTIC and v.length() > 5.0) \
		or (_player.form == Player.Form.HARD and v.length() > 2.5)
	var push := 0.3 if strong else 0.12
	_ang_vel += clampf(v.x, -9.0, 9.0) * push * (0.4 + s) / maxf(length * 0.5, 1.0)
	if strong:
		_drop(v)


func _drop(v: Vector3) -> void:
	var dropped := 0
	for i in _berries.size():
		if _grow[i] < 1.0:
			continue
		var b := GlowBerry.new()
		b.crystal_color = color
		b.vel = Vector3(v.x * 0.25 + randf_range(-1.5, 1.5), randf_range(0.5, 2.5), 0.0)
		get_parent().add_child(b)
		b.global_position = _berries[i].global_position * Vector3(1.0, 1.0, 0.0) + Vector3(0.0, 0.0, 0.35)
		_grow[i] = 0.0
		dropped += 1
	if dropped > 0 and has_node("/root/SFX"):
		get_node("/root/SFX").play("orb", -8.0, randf_range(1.2, 1.4))
		FX.burst_3d(get_parent(), global_position + Vector3(sin(_angle) * length, -cos(_angle) * length, 0.3),
			color, 8, Vector2(1.0, 3.0), Vector3.UP, 120.0, -8.0, Vector2(0.25, 0.5), 0.5, true)


func _emissive(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r * 0.3, col.g * 0.3, col.b * 0.3)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.roughness = 0.5
	return m


func _mesh(mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pivot.add_child(mi)
	return mi


static func _sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 8
	s.rings = 4
	return s

@tool
class_name CrumblePlatform
extends StaticBody3D
## A thin clear crust grown across a gap: light bursts from its cracks when stepped on, it
## shatters after `crumble_delay` and freezes over again from both banks after `reform_time`.

const MOTE_SHADER := preload("res://shaders/soft_mote.gdshader")
const REGROW := 0.75  # the last part of `reform_time`: it grows in again, not yet solid

@export var size := Vector3(4.2, 0.9, 3.6)
@export var crumble_delay := 0.72
@export var reform_time := 3.0
@export var platform_color := Color(0.36, 0.88, 1.02)
## How far its solid top reaches past the slab on either side, over the rounded edges of
## the rock it lies between, so nothing rolling fast catches on the seam.
@export var lip := 0.0
## How far up the roof is over an end that lies free (0: rock holds it there).
@export var hang_left := 0.0
@export var hang_right := 0.0

var _mesh_node: Node3D
var _mat: ShaderMaterial
var _col: CollisionShape3D
var _state := 0  # 0=solid, 1=shaking, 2=broken
var _timer := 0.0
var _sig: Array = []
var _halo: MeshInstance3D
var _pieces: Array = []  # [plate, velocity, spin axis, spin, age]


func _ready() -> void:
	_rebuild()


func _rebuild() -> void:
	_sig = [size, platform_color]
	for c in get_children():
		c.queue_free()

	_col = CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size + Vector3(lip * 2.0, 0.0, 0.0)
	_col.shape = shape
	add_child(_col)

	_mesh_node = Node3D.new()
	add_child(_mesh_node)

	var mx := maxf(maxf(platform_color.r, maxf(platform_color.g, platform_color.b)), 0.01)
	var base_c := Color(platform_color.r / mx, platform_color.g / mx, platform_color.b / mx)

	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/cracked_crystal.gdshader")
	_mat.set_shader_parameter("tint", Vector3(base_c.r, base_c.g, base_c.b))
	_mat.set_shader_parameter("height", size.y)

	_mat.set_shader_parameter("half_width", size.x * 0.5 + 0.3)
	var crust := MeshInstance3D.new()
	crust.mesh = _crust(int(position.x * 13.0 + position.y * 7.0))
	crust.material_override = _mat
	crust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh_node.add_child(crust)
	if not Engine.is_editor_hint():
		_look_through.call_deferred()

	for side: float in [-1.0, 1.0]:
		var up := hang_left if side < 0.0 else hang_right
		if up > 1.0:
			_hold_up(side, up)

	# Soft radial underglow halo.
	var hmat := ShaderMaterial.new()
	hmat.shader = MOTE_SHADER
	hmat.set_shader_parameter("tint", Color(base_c.r * 1.1, base_c.g * 1.1, base_c.b * 1.15, 0.13))
	var hquad := QuadMesh.new()
	hquad.size = Vector2(size.x * 0.95, 1.6)
	var halo := MeshInstance3D.new()
	halo.mesh = hquad
	halo.material_override = hmat
	halo.position = Vector3(0.0, -0.15, -0.2)
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh_node.add_child(halo)
	_halo = halo


## A root from the roof that has closed round a free end: one winding stem that forks low
## down into a claw. The crust breaks and grows back; the claw stays and shows where.
func _hold_up(side: float, up: float) -> void:
	var bark := Sculpt.bark({"stone_light": Color("4f6470"), "moss": 0.55})
	var rng := RandomNumberGenerator.new()
	rng.seed = int(position.x * 7.0 + position.y * 3.0 + side * 5.0)
	var end := side * (size.x * 0.5 - 0.35)
	var fork := minf(rng.randf_range(1.7, 2.3), up * 0.45)
	var knot := Vector3(end + side * 0.15, fork, -0.75)
	var sway := rng.randf_range(0.55, 0.9)
	var turn := rng.randf() * TAU
	var stem := func(t: float) -> Vector3:
		var free := sin(minf(t * 1.15, 1.0) * PI * 0.5)
		return knot + Vector3(free * (side * 0.8 * t + sway * sin(t * up * 0.42 + turn) - sway * sin(turn)), (up - fork + 0.4) * t, -0.5 * t + 0.25 * sin(t * up * 0.33 + turn))
	var pts: Array[Vector3] = []
	var radii: Array[float] = []
	var steps := maxi(5, int((up - fork) / 0.8))
	for k in steps + 1:
		var t := float(k) / steps
		pts.append(stem.call(t))
		radii.append(0.13 + 0.20 * pow(t, 4.0) + 0.05 * exp(-t * 14.0))
	Sculpt.part(self, Sculpt.tube(pts, radii, 5, 9, 0.10), bark).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# A thinner one winds round it.
	var twin: Array[Vector3] = []
	var thin_r: Array[float] = []
	for k in steps * 2 + 1:
		var t := float(k) / (steps * 2)
		var a := t * up * 1.1 + turn
		twin.append((stem.call(t) as Vector3) + Vector3(cos(a), 0.0, sin(a)) * (0.17 + 0.10 * t))
		thin_r.append(0.055 + 0.03 * t)
	Sculpt.part(self, Sculpt.tube(twin, thin_r, 9, 6, 0.12), bark).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The claw: over the edge, down the face and in underneath.
	var y := size.y * 0.5
	for f in 5:
		var z: float = [-1.3, -0.5, 0.45, 1.25, 0.9][f]
		var out: float = [0.42, 0.62, 0.55, 0.34, -0.55][f]
		var wide: float = [0.075, 0.085, 0.085, 0.075, 0.05][f]
		var at := end + side * out
		var under := side * -rng.randf_range(0.35, 0.8)
		var grip: Array[Vector3] = [knot + Vector3(0.0, 0.10, 0.0), knot.lerp(Vector3(at, y, z), 0.45) + Vector3(side * 0.22 * signf(out), 0.12, 0.10),
			Vector3(at + side * 0.04, y + 0.12, z), Vector3(at + side * 0.03, y - 0.42, z + 0.16), Vector3(at + under * 0.4, y - 0.80, z + 0.10), Vector3(at + under, y - 0.66, z - 0.05)]
		if f >= 3:  # the near ones come down in front of the crust
			grip[3].z = size.z * 0.5 + 0.06
			grip[4].z = size.z * 0.5 - 0.02
		var fine: Array[float] = [wide * 1.35, wide * 1.1, wide, wide * 0.8, wide * 0.5, 0.012]
		Sculpt.part(self, Sculpt.tube(grip, fine, f + 11, 7, 0.07), bark).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _look_through() -> void:
	var view := get_tree().get_first_node_in_group("cave_backdrop") if is_inside_tree() else null
	if view:
		view.lend(_mat)


## Level on top; underneath thick where it grew out of the banks and thin in the middle,
## with fine icicles.
func _crust(seed_val: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var st := {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "uv": PackedVector2Array(), "uv2": PackedVector2Array(), "top": 99.0, "i": PackedInt32Array()}
	var h := size * 0.5
	var half := h.x + 0.3  # its ends lie inside the rock
	var n := maxi(12, int(half * 2.0 / 0.10))
	var a := rng.randf() * TAU
	var thick := func(x: float) -> float:
		var bank := absf(x) / half
		return size.y * (0.17 + 0.62 * pow(bank, 3.2)) + 0.05 * sin(x * 3.1 + a) + 0.035 * sin(x * 7.3 + a * 2.0)
	var grid: Array = []
	var tint: Array = []
	for j in 12:
		grid.append(PackedVector3Array())
		tint.append(PackedColorArray())
	for i in n + 1:
		var x := lerpf(-half, half, float(i) / n)
		var t: float = thick.call(x)
		var out: float = h.z - 0.10 + 0.09 * sin(x * 2.3 + a) + 0.05 * sin(x * 5.9 + a)
		var ring := [Vector2(-h.z, 0.0), Vector2(0.0, 0.0), Vector2(out - 0.22, 0.0), Vector2(out - 0.10, -0.012), Vector2(out - 0.03, -0.05),
			Vector2(out, -0.12), Vector2(out - 0.02, -0.12 - (t - 0.12) * 0.45), Vector2(out - 0.10, -0.12 - (t - 0.12) * 0.85), Vector2(out - 0.24, -t),
			Vector2(out - 0.60, -t * 1.03), Vector2(0.0, -t), Vector2(-h.z, -t * 0.8)]
		for j in 12:
			grid[j].append(Vector3(x, h.y + ring[j].y, ring[j].x))
			tint[j].append(Color.WHITE)
	Flowstone._sheet(st, grid, tint, [], 0.0, true)
	for k in int(size.x * 2.6):
		var x := rng.randf_range(-h.x + 0.1, h.x - 0.1)
		var bank := absf(x) / half
		var z := rng.randf_range(-0.9, h.z - 0.35)
		var long := rng.randf_range(0.12, 0.42) * (0.65 + 0.9 * bank) * (1.0 if rng.randf() < 0.7 else 1.7)
		var wide := 0.045 + long * 0.085
		var y: float = h.y - thick.call(x) + 0.05
		var cone: Array = []
		var tone: Array = []
		for j in 7:
			var q := j / 6.0
			var r := wide * (pow(1.0 - q, 0.85) + 1.1 * pow(1.0 - q, 7.0))
			var line := PackedVector3Array()
			var shade := PackedColorArray()
			for i in 9:
				var g := TAU * i / 8.0
				line.append(Vector3(x + cos(g) * r, y - long * q, z + sin(g) * r))
				shade.append(Color.WHITE)
			cone.append(line)
			tone.append(shade)
		Flowstone._sheet(st, cone, tone, [], 0.0, false)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = st.v
	arrays[Mesh.ARRAY_NORMAL] = st.n
	arrays[Mesh.ARRAY_INDEX] = st.i
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Smooth rounded slab, also used by the moving platforms and shortcut gates.
static func _smooth_beveled_slab(sz: Vector3, seed_val: int) -> ArrayMesh:
	var box := BoxMesh.new()
	box.size = sz
	box.subdivide_width = clampi(int(sz.x / 0.65), 3, 24)
	box.subdivide_height = 2
	box.subdivide_depth = 4
	var arrays := box.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx_arr: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var h := sz * 0.5
	var r := minf(0.32, minf(sz.x, minf(sz.y, sz.z)) * 0.36)
	var inner := h - Vector3(r, r, r)
	var rounded_n := PackedVector3Array()
	rounded_n.resize(verts.size())
	for i in verts.size():
		var v := verts[i]
		var cl := v.clamp(-inner, inner)
		var dv := v - cl
		var n := dv.normalized() if dv.length_squared() > 0.000001 else Vector3.UP
		v = cl + n * r
		rounded_n[i] = n
		var key := (v * 6.0).round() + Vector3(seed_val, 0.0, 0.0)
		var und := FX._h3(key, 1.0) * 0.05
		if n.y > 0.6:
			und *= 0.15
		verts[i] = v + n * und
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	for t in range(0, idx_arr.size(), 3):
		var ia := idx_arr[t]; var ib := idx_arr[t + 1]; var ic := idx_arr[t + 2]
		var fn := (verts[ib] - verts[ia]).cross(verts[ic] - verts[ia])
		normals[ia] += fn; normals[ib] += fn; normals[ic] += fn
	var weld := {}
	for i in verts.size():
		var wkey := Vector3i((verts[i] * 256.0).round())
		weld[wkey] = weld.get(wkey, Vector3.ZERO) + normals[i] * (1.0 if normals[i].dot(rounded_n[i]) >= 0.0 else -1.0)
	for i in verts.size():
		var wn: Vector3 = weld[Vector3i((verts[i] * 256.0).round())]
		normals[i] = wn.normalized() if wn.length_squared() > 0.0 else rounded_n[i]
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = null
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		if [size, platform_color] != _sig:
			_rebuild()
		return

	if not _pieces.is_empty():
		_fall(delta)
	match _state:
		0:
			var player := get_tree().get_first_node_in_group("player") as CharacterBody3D
			var grounded: bool = player != null and (player.is_on_floor() or (player.has_method("is_grounded") and bool(player.call("is_grounded"))))
			if grounded:
				var p := player.global_position
				var top := global_position.y + size.y * 0.5
				if absf(p.x - global_position.x) <= size.x * 0.5 + 0.42 and absf(p.y - top) < 0.42:
					if player.has_method("is_hard") and player.is_hard():
						_shatter()  # hardened slime is too heavy: it breaks straight through
						return
					_state = 1
					_timer = crumble_delay
					if has_node("/root/SFX"):
						get_node("/root/SFX").play("crumble_warn", -4.0, 1.0)
		1:
			_timer -= delta
			var frac := 1.0 - clampf(_timer / crumble_delay, 0.0, 1.0)
			_mesh_node.position = Vector3(randf_range(-0.1, 0.1), randf_range(-0.06, 0.06), 0.0) * (0.4 + frac)
			_mat.set_shader_parameter("stress", 0.15 + frac * 0.85)
			if _timer <= 0.0:
				_shatter()
		2:
			_timer -= delta
			if _timer < REGROW:
				_mesh_node.visible = true
				_mat.set_shader_parameter("stress", 0.0)
				_halo.scale = Vector3.ONE * (1.0 - clampf(_timer / REGROW, 0.0, 1.0))
				_mat.set_shader_parameter("grown", 0.96 * (1.0 - clampf(_timer / REGROW, 0.0, 1.0)))
			if _timer <= 0.0:
				_reform()


## The hardened slime rammed into it.
func smash_by_player(_v: Vector3) -> void:
	if _state != 2:
		_shatter()


func _shatter() -> void:
	_state = 2
	_timer = reform_time
	_col.disabled = true
	_mesh_node.visible = false
	_mesh_node.position = Vector3.ZERO
	if has_node("/root/SFX"):
		get_node("/root/SFX").play("crumble_break", -2.5, randf_range(0.92, 1.08))
	FX.burst_3d(get_parent(), global_position, Color(platform_color.r * 1.4, platform_color.g * 1.4, platform_color.b * 1.5, 0.9),
		18, Vector2(1.8, 5.5), Vector3.DOWN, 120.0, -22.0, Vector2(0.55, 1.25), 0.75, true)
	_break_up()


## The plates it was made of tip over and fall, turning, catching the light.
func _break_up() -> void:
	var shard := Sculpt.facet(Color(platform_color.r * 0.95, platform_color.g * 0.95, platform_color.b * 1.0).lerp(Color(0.9, 1.0, 1.05), 0.35), 0.2, -0.4)
	var count := clampi(int(size.x * 4.0), 8, 26)
	for i in count:
		var x := lerpf(-size.x * 0.5, size.x * 0.5, (i + randf()) / count)
		var wide := randf_range(0.18, 0.46)
		var plate := MeshInstance3D.new()
		plate.mesh = FX.faceted_slab(Vector3(wide * randf_range(0.8, 1.5), randf_range(0.07, 0.15), wide), randi() % 999, 0.05)
		plate.material_override = shard
		plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(plate)
		plate.position = Vector3(x, size.y * 0.5 - randf_range(0.05, 0.3), randf_range(-0.4, size.z * 0.45))
		plate.rotation = Vector3(randf_range(-0.3, 0.3), randf() * TAU, randf_range(-0.3, 0.3))
		var out := Vector3(x * randf_range(0.1, 0.7) + randf_range(-0.8, 0.8), randf_range(-0.6, 2.6), randf_range(-0.3, 1.2))
		_pieces.append([plate, out, Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5).normalized(), randf_range(3.0, 9.0), -randf_range(0.0, 0.10)])


func _fall(delta: float) -> void:
	for p: Array in _pieces:
		var plate: MeshInstance3D = p[0]
		p[4] += delta
		if p[4] < 0.0:
			continue
		p[1].y -= 21.0 * delta
		plate.position += p[1] * delta
		plate.rotate(p[2], p[3] * delta)
		plate.scale = Vector3.ONE * (1.0 - smoothstep(0.75, 1.3, p[4])) + Vector3.ONE * 0.001
		if p[4] > 1.3:
			plate.queue_free()
	_pieces = _pieces.filter(func(p: Array) -> bool: return p[4] <= 1.3)

func _reform() -> void:
	var player := get_tree().get_first_node_in_group("player") as Player
	if player:
		var offset := (player._center() - global_position).abs() - size * 0.5
		if offset.max(Vector3.ZERO).length() <= Player.BODY_R + 0.05:
			_timer = 0.12
			return
	_state = 0
	_col.disabled = false
	_mesh_node.visible = true
	_mat.set_shader_parameter("stress", 0.0)
	_mat.set_shader_parameter("grown", 1.0)
	_halo.scale = Vector3.ONE
	_mesh_node.scale = Vector3.ONE

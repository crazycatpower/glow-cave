class_name ZoneFlora
extends Node3D
## Each region's own plants, grown from the map so they follow it when it is edited.
## Everything is decoration (no collision) and sits off the play line (z = 0) unless
## it is low or under water.
##
##   沉沒水窟 / 斷柱水廊   光蘆葦 glow reeds (thick beside and under water), 浮萍
##                         lily pads on pools, 垂藤 ivy down the walls (水廊 only)
##   琥珀砂井             火絨灌木 ember shrubs: dry twigs with glowing amber berries
##   古脈樞紐 / 晶軌井     晶苔 crystal lichen on walls, ceilings and floors (cyan)
##   幽光入口             光苔 the same lichen, soft blue-green
##   冰晶塔 / 尖塔 / 觀測台 霜苔 frost lichen, pale
##   幽暗深淵             影鬚草 dark tendrils with violet eye-bulbs, rising and hanging
##   虛空聖堂             靈光蓮 spirit lotus cups breathing out motes
##   菌絲深谷 / 巨菇豎井   巨菇 giant mushrooms towering behind the corridor

const GRASS_MAT := preload("res://materials/grass_material.tres")
const MOTE_SHADER := preload("res://shaders/soft_mote.gdshader")

const LICHEN_COLORS := {
	"conduit": Color(0.35, 1.25, 1.35),
	"rail_depths": Color(0.35, 1.25, 1.35),
	"crossroads": Color(0.45, 1.15, 0.95),
	"frost_tower": Color(0.85, 1.25, 1.45),
	"spire": Color(0.85, 1.25, 1.45),
	"star_dome": Color(0.75, 1.1, 1.5),
	"prism": Color(0.85, 1.25, 1.45),
}

var _lv: CaveLevel
var _rng := RandomNumberGenerator.new()

# Transforms (and grass glow per instance) per species part.
var _reeds: Array[Transform3D] = []
var _reed_glow: Array[float] = []
var _ivy: Array[Transform3D] = []
var _ivy_glow: Array[float] = []
var _ivy_stems: Array[Transform3D] = []
var _twigs: Array[Transform3D] = []
var _embers: Array[Transform3D] = []
var _lichen := {}  # Color -> Array[Transform3D]
var _tendrils: Array[Transform3D] = []
var _eyes: Array[Transform3D] = []
var _lotus: Array[Transform3D] = []
var _lotus_core: Array[Transform3D] = []
var _lotus_motes: Array[Vector3] = []
var _shroom_stems: Array[Transform3D] = []
var _shroom_caps_pink: Array[Transform3D] = []
var _shroom_caps_cyan: Array[Transform3D] = []


func build(level: CaveLevel) -> void:
	_lv = level
	_rng.seed = 7171
	for r in _lv._h:
		for c in _lv._w:
			var k := _lv.ch(c, r)
			var p := _lv.cell_center(c, r)
			var zid := String(WorldZone.zone_at(p).id)
			if k == "~":
				_water_cell(c, r, p, zid)
				continue
			if not _lv.is_air(c, r):
				continue
			match zid:
				"grotto", "ruins":
					_wet_cell(c, r, p, zid)
				"amber_wells":
					_amber_cell(c, r, p)
				"abyss":
					_abyss_cell(c, r, p)
				"void_sanctum":
					_void_cell(c, r, p)
				"fungal", "spore_shaft":
					_fungal_cell(c, r, p)
			if LICHEN_COLORS.has(zid):
				_lichen_cell(c, r, p, LICHEN_COLORS[zid], 0.12 if zid == "crossroads" else 0.3)
	_emit()


# ------------------------------------------------------------------ cells

func _floor_y(r: int) -> float:
	return CaveLevel.Y_TOP - (r + 1) * CaveLevel.CELL


func _on_floor(c: int, r: int) -> bool:
	return _lv.solid(c, r + 1)


func _wet_cell(c: int, r: int, p: Vector3, zid: String) -> void:
	if _on_floor(c, r):
		var by_water := _lv.ch(c - 1, r) == "~" or _lv.ch(c + 1, r) == "~" or _lv.ch(c - 1, r + 1) == "~" or _lv.ch(c + 1, r + 1) == "~"
		if _rng.randf() < (0.9 if by_water else 0.3):
			_reed_clump(Vector3(p.x + _rng.randf_range(-0.7, 0.7), _floor_y(r), _back_or_front(0.2)), 2.2)
	if zid == "ruins":
		for s in [-1, 1]:
			if _lv.solid(c + s, r) and _rng.randf() < 0.45:
				_ivy_column(p.x + s * (CaveLevel.CELL * 0.5 - 0.04), CaveLevel.Y_TOP - r * CaveLevel.CELL)


func _water_cell(c: int, r: int, p: Vector3, zid: String) -> void:
	if zid != "grotto" and zid != "ruins":
		return
	if _lv.solid(c, r + 1) and _rng.randf() < 0.6:
		# Reeds rooted on the pool bed, never taller than the water.
		var depth := 1
		while _lv.ch(c, r - depth) == "~":
			depth += 1
		_reed_clump(Vector3(p.x + _rng.randf_range(-0.7, 0.7), _floor_y(r), _rng.randf_range(-2.2, 2.2)),
			minf(2.4, depth * CaveLevel.CELL - 0.5))


func _amber_cell(c: int, r: int, p: Vector3) -> void:
	if not _on_floor(c, r) or _rng.randf() > 0.22:
		return
	var root := Vector3(p.x + _rng.randf_range(-0.7, 0.7), _floor_y(r) - 0.03, _rng.randf_range(-2.5, -1.2))
	for i in _rng.randi_range(5, 9):
		var lng := _rng.randf_range(0.35, 1.05)
		var b := Basis().rotated(Vector3.FORWARD, _rng.randf_range(-0.75, 0.75)).rotated(Vector3.UP, _rng.randf_range(0.0, TAU))
		var twig := Transform3D(_rs(b, Vector3(1.0, lng, 1.0)), root)
		_twigs.append(twig)
		if _rng.randf() < 0.6:
			_embers.append(Transform3D(Basis().scaled(Vector3.ONE * _rng.randf_range(0.045, 0.085)), twig * Vector3(0.0, 1.0, 0.0)))


func _abyss_cell(c: int, r: int, p: Vector3) -> void:
	if _on_floor(c, r) and _rng.randf() < 0.32:
		var base := Vector3(p.x + _rng.randf_range(-0.7, 0.7), _floor_y(r), _rng.randf_range(-2.6, -1.2))
		for i in _rng.randi_range(2, 5):
			_tendril(base + Vector3(_rng.randf_range(-0.3, 0.3), 0.0, _rng.randf_range(-0.2, 0.2)), _rng.randf_range(0.8, 2.2), 1.0)
	if _lv.solid(c, r - 1) and _rng.randf() < 0.2:
		var top := CaveLevel.Y_TOP - r * CaveLevel.CELL
		for i in _rng.randi_range(1, 3):
			_tendril(Vector3(p.x + _rng.randf_range(-0.8, 0.8), top, _rng.randf_range(-2.6, -1.2)), _rng.randf_range(0.6, 1.6), -1.0)


func _void_cell(c: int, r: int, p: Vector3) -> void:
	if not _on_floor(c, r) or _rng.randf() > 0.16:
		return
	var s := _rng.randf_range(0.7, 1.25)
	var pos := Vector3(p.x + _rng.randf_range(-0.6, 0.6), _floor_y(r) - 0.02, _rng.randf_range(-2.4, -1.3))
	_lotus.append(Transform3D(Basis().rotated(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * s), pos))
	_lotus_core.append(Transform3D(Basis().scaled(Vector3.ONE * 0.11 * s), pos + Vector3(0.0, 0.22 * s, 0.0)))
	if _lotus_motes.size() < 12:
		_lotus_motes.append(pos + Vector3(0.0, 0.4, 0.0))


func _fungal_cell(c: int, r: int, p: Vector3) -> void:
	if not _on_floor(c, r) or _rng.randf() > 0.15:
		return
	var room := 0
	while room < 5 and _lv.is_air(c, r - room - 1):
		room += 1
	if room < 2:
		return
	var hgt := minf(_rng.randf_range(2.6, 5.5), (room + 1) * CaveLevel.CELL - 0.6)
	var pos := Vector3(p.x + _rng.randf_range(-0.6, 0.6), _floor_y(r) - 0.1, _rng.randf_range(-5.2, -3.6))
	var lean := _rng.randf_range(-0.12, 0.12)
	var stem_w := _rng.randf_range(2.2, 3.6)
	var b := Basis().rotated(Vector3.FORWARD, lean)
	_shroom_stems.append(Transform3D(_rs(b, Vector3(stem_w, hgt / 0.6, stem_w)), pos))
	var cap := Transform3D(b.scaled(Vector3.ONE * _rng.randf_range(7.0, 11.0)), pos + b * Vector3(0.0, hgt, 0.0))
	(_shroom_caps_pink if _rng.randf() < 0.65 else _shroom_caps_cyan).append(cap)


func _lichen_cell(c: int, r: int, p: Vector3, col: Color, chance: float) -> void:
	var spots: Array = []  # [position, surface normal]
	if _on_floor(c, r):
		spots.append([Vector3(p.x, _floor_y(r) + 0.01, 0.0), Vector3.UP])
	if _lv.solid(c, r - 1):
		spots.append([Vector3(p.x, CaveLevel.Y_TOP - r * CaveLevel.CELL - 0.01, 0.0), Vector3.DOWN])
	for s in [-1, 1]:
		if _lv.solid(c + s, r):
			spots.append([Vector3(p.x + s * (CaveLevel.CELL * 0.5 - 0.01), p.y, 0.0), Vector3(-s, 0.0, 0.0)])
	if not _lichen.has(col):
		var fresh: Array[Transform3D] = []
		_lichen[col] = fresh
	for sp in spots:
		if _rng.randf() > chance:
			continue
		var n: Vector3 = sp[1]
		var along := Vector3(1.0, 0.0, 0.0) if absf(n.y) > 0.5 else Vector3(0.0, 1.0, 0.0)
		var centre: Vector3 = sp[0] + along * _rng.randf_range(-0.6, 0.6)
		centre.z = _rng.randf_range(-2.7, -1.0)
		for i in _rng.randi_range(3, 7):
			var rad := _rng.randf_range(0.05, 0.17)
			var pos := centre + along * _rng.randf_range(-0.35, 0.35) + Vector3(0.0, 0.0, _rng.randf_range(-0.3, 0.3))
			# The disc's flat face (local y) lies against the rock.
			var b := Basis(along * rad, n, along.cross(n) * rad).rotated(n, _rng.randf_range(0.0, TAU))
			(_lichen[col] as Array).append(Transform3D(b, pos))


# ------------------------------------------------------------------ species parts

func _back_or_front(front_chance: float, near := 1.1, far := 2.5) -> float:
	if _rng.randf() < front_chance:
		return _rng.randf_range(near + 0.4, far + 0.1)
	return -_rng.randf_range(near, far)


func _reed_clump(root: Vector3, max_h: float) -> void:
	for i in _rng.randi_range(4, 8):
		var h := minf(_rng.randf_range(0.9, 2.3), max_h)
		if h < 0.4:
			continue
		var b := Basis().rotated(Vector3.UP, _rng.randf_range(-1.2, 1.2)).rotated(Vector3.FORWARD, _rng.randf_range(-0.18, 0.18))
		var pos := root + Vector3(_rng.randf_range(-0.35, 0.35), -0.03, _rng.randf_range(-0.2, 0.2))
		_reeds.append(Transform3D(_rs(b, Vector3(1.0, h, 1.0)), pos))
		_reed_glow.append(1.0 if _rng.randf() < 0.3 else 0.0)


func _ivy_column(x: float, top: float) -> void:
	var z := _rng.randf_range(-2.5, -1.2)
	var n := _rng.randi_range(4, 9)
	_ivy_stems.append(Transform3D(Basis.from_scale(Vector3(0.5, -(n * 0.21 + 0.2), 1.0)), Vector3(x, top, z)))
	for i in n:
		var y := top - 0.1 - i * _rng.randf_range(0.16, 0.26)
		var s := _rng.randf_range(0.16, 0.3)
		var b := _rs(Basis().rotated(Vector3.FORWARD, PI + _rng.randf_range(-0.6, 0.6)), Vector3(s, s * 1.3, s))
		_ivy.append(Transform3D(b, Vector3(x + _rng.randf_range(-0.12, 0.12), y, z + _rng.randf_range(-0.15, 0.15))))
		_ivy_glow.append(1.0 if _rng.randf() < 0.12 else 0.0)


func _tendril(base: Vector3, hgt: float, up: float) -> void:
	var curve := _rng.randf_range(-0.35, 0.35)
	var b := Basis()
	if up > 0.0:
		b = b.rotated(Vector3.FORWARD, PI)  # the mesh hangs down: turn it upright
	b = _rs(b.rotated(Vector3.UP, _rng.randf_range(-0.5, 0.5)), Vector3(curve if absf(curve) > 0.08 else 0.12, hgt, 1.0))
	var t := Transform3D(b, base)
	_tendrils.append(t)
	# The eye-bulb sits on the tendril's tip, at about (-0.28, -1) in the mesh.
	_eyes.append(Transform3D(Basis().scaled(Vector3.ONE * _rng.randf_range(0.05, 0.09)), t * Vector3(-0.28, -1.0, 0.0)))


## Rotation `rot` applied after scaling by `sc` in the part's own axes.
static func _rs(rot: Basis, sc: Vector3) -> Basis:
	return rot * Basis.from_scale(sc)


# ------------------------------------------------------------------ build

func _emit() -> void:
	_mm(_blade_mesh(0.035, 6, 0.18), GRASS_MAT, _reeds, _reed_glow)
	_mm(_leaf_mesh(), GRASS_MAT, _ivy, _ivy_glow)
	_mm(_blade_mesh(0.03, 5, 0.1), CaveLevel.flora_mat(Color(0.04, 0.09, 0.07), 0.1), _ivy_stems, [])
	_mm(_twig_mesh(), _mat(Color(0.16, 0.10, 0.06), Color(0.5, 0.3, 0.1), 0.0), _twigs, [])
	_mm(_ball(), CaveLevel.flora_mat(Color(1.3, 0.55, 0.16), 1.0, 0.1, 0.8), _embers, [])
	for col in _lichen.keys():
		var xf: Array[Transform3D] = []
		xf.assign(_lichen[col])
		_mm(_disc_mesh(1.0, 0.03, 14), CaveLevel.flora_mat(Color(col.r, col.g, col.b) * 0.16, 0.3, 0.55, 0.5), xf, [])
	_mm(_tendril_mesh(), _mat(Color(0.03, 0.04, 0.09), Color(0.25, 0.2, 0.6), 0.0), _tendrils, [])
	_mm(_ball(), CaveLevel.flora_mat(Color(0.7, 0.35, 1.2), 1.0, 0.2, 0.8), _eyes, [])
	_mm(_lotus_mesh(), _shader_mat(preload("res://shaders/lotus.gdshader")), _lotus, [])
	_mm(_ball(), CaveLevel.flora_mat(Color(1.0, 0.7, 1.2), 1.0, 0.2, 0.8), _lotus_core, [])
	for pos in _lotus_motes:
		add_child(_motes(pos, Color(1.0, 0.7, 1.4, 0.9)))
	_mm(_stem_mesh(), _stalk_mat(), _shroom_stems, [])
	_mm(_cap_mesh(), _cap_mat(Vector3(0.80, 0.34, 1.05)), _shroom_caps_pink, [])
	_mm(_cap_mesh(), _cap_mat(Vector3(0.26, 0.66, 1.0)), _shroom_caps_cyan, [])


func _mm(mesh: Mesh, mat: Material, xf: Array[Transform3D], glow: Array) -> void:
	if xf.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not glow.is_empty()
	mm.mesh = mesh
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
		if mm.use_colors:
			mm.set_instance_color(i, Color(glow[i], _rng.randf(), 0.0, 1.0))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


static func _shader_mat(shader: Shader) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	return m


static func _mat(albedo: Color, rim_tint: Color, emission: float) -> Material:
	return CaveLevel.flora_mat(albedo.lerp(rim_tint, emission * 0.4), emission, 0.4, 0.35)


static func _glow_mat(col: Color, energy := 1.0, alpha := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r * 0.35, col.g * 0.35, col.b * 0.35, alpha)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.roughness = 0.35
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


func _motes(pos: Vector3, col: Color) -> CPUParticles3D:
	var fx := CPUParticles3D.new()
	var mat := ShaderMaterial.new()
	mat.shader = MOTE_SHADER
	mat.set_shader_parameter("tint", col)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.16, 0.16)
	fx.mesh = quad
	fx.material_override = mat
	fx.amount = 6
	fx.lifetime = 4.0
	fx.preprocess = 4.0
	fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fx.emission_sphere_radius = 0.25
	fx.direction = Vector3.UP
	fx.spread = 25.0
	fx.gravity = Vector3.ZERO
	fx.initial_velocity_min = 0.15
	fx.initial_velocity_max = 0.35
	fx.position = pos
	return fx


# ------------------------------------------------------------------ meshes (unit size)

## A tapering blade, root at the origin, 1 m tall (UV.y = 1 at the root, 0 at the tip).
static func _blade_mesh(width: float, segs: int, arch: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in segs:
		var t0 := float(i) / segs
		var t1 := float(i + 1) / segs
		var a := Vector3(arch * t0 * t0, t0, 0.0)
		var b := Vector3(arch * t1 * t1, t1, 0.0)
		var w0 := width * (1.0 - t0 * 0.85)
		var w1 := width * (1.0 - t1 * 0.85)
		st.set_normal(Vector3(0.0, 0.25, 1.0).normalized())
		st.set_uv(Vector2(0, 1.0 - t0)); st.add_vertex(a - Vector3(w0, 0, 0))
		st.set_uv(Vector2(1, 1.0 - t0)); st.add_vertex(a + Vector3(w0, 0, 0))
		st.set_uv(Vector2(1, 1.0 - t1)); st.add_vertex(b + Vector3(w1, 0, 0))
		st.set_uv(Vector2(0, 1.0 - t0)); st.add_vertex(a - Vector3(w0, 0, 0))
		st.set_uv(Vector2(1, 1.0 - t1)); st.add_vertex(b + Vector3(w1, 0, 0))
		st.set_uv(Vector2(0, 1.0 - t1)); st.add_vertex(b - Vector3(w1, 0, 0))
	return st.commit()


## A pointed leaf hanging from its stalk at the origin, along +y.
static func _leaf_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# A folded ivy leaf: broad shoulders, drawn out to a tip.
	var rim := [Vector3(0, 0, 0), Vector3(0.24, -0.06, 0.04), Vector3(0.46, 0.16, 0.10), Vector3(0.40, 0.42, 0.08),
		Vector3(0.20, 0.70, 0.04), Vector3(0, 1, 0)]
	st.set_normal(Vector3.BACK)
	for side in [-1.0, 1.0]:
		for i in rim.size() - 2:
			for v: Vector3 in [rim[0], rim[i + 1], rim[i + 2]]:
				st.set_uv(Vector2(0.5, 1.0 - clampf(v.y * 0.7 + absf(v.x) * 0.4, 0.0, 1.0)))
				st.add_vertex(Vector3(v.x * side, v.y, v.z))
	return st.commit()


static func _disc_mesh(radius: float, thick: float, sides: int) -> ArrayMesh:
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = thick
	cyl.radial_segments = sides
	cyl.rings = 1
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, cyl.get_mesh_arrays())
	return m


static func _ball() -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = 8
	s.rings = 4
	return s


## A thin twig from the origin up to (0, 1, 0).
static func _twig_mesh() -> ArrayMesh:
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.008
	cyl.bottom_radius = 0.025
	cyl.height = 1.0
	cyl.radial_segments = 5
	cyl.rings = 1
	var arr := cyl.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		var tv := verts[i]
		tv.y += 0.5
		verts[i] = tv
	arr[Mesh.ARRAY_VERTEX] = verts
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## A curling tendril hanging from the origin down to about (0.12, -1, 0).
static func _tendril_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 7
	for i in segs:
		var t0 := float(i) / segs
		var t1 := float(i + 1) / segs
		var x0 := sin(t0 * PI * 1.3) * 0.5 + t0 * 0.12
		var x1 := sin(t1 * PI * 1.3) * 0.5 + t1 * 0.12
		var w0 := lerpf(0.05, 0.012, t0)
		var w1 := lerpf(0.05, 0.012, t1)
		st.add_vertex(Vector3(x0 - w0, -t0, 0.0))
		st.add_vertex(Vector3(x0 + w0, -t0, 0.0))
		st.add_vertex(Vector3(x1 + w1, -t1, 0.0))
		st.add_vertex(Vector3(x0 - w0, -t0, 0.0))
		st.add_vertex(Vector3(x1 + w1, -t1, 0.0))
		st.add_vertex(Vector3(x1 - w1, -t1, 0.0))
	st.generate_normals()
	return st.commit()


## A lotus cup: petals flaring out from a narrow base at the origin.
static func _lotus_mesh() -> ArrayMesh:
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.42
	cyl.bottom_radius = 0.06
	cyl.height = 0.32
	cyl.radial_segments = 16
	cyl.rings = 3
	cyl.cap_top = false
	var arr := cyl.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		var v := verts[i]
		var u := v.y / 0.32 + 0.5
		var ang := atan2(v.z, v.x)
		var petal := 0.75 + 0.25 * absf(cos(ang * 4.0))  # eight petal points
		v.x *= lerpf(1.0, petal, u)
		v.z *= lerpf(1.0, petal, u)
		v.y = u * 0.32 + 0.06 * absf(cos(ang * 4.0)) * u
		verts[i] = v
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = null
	arr[Mesh.ARRAY_TANGENT] = null
	var tmp := ArrayMesh.new()
	tmp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var st := SurfaceTool.new()
	st.create_from(tmp, 0)
	st.generate_normals()
	return st.commit()


## Mushroom stem 0.6 tall from the origin (scaled up per instance): swollen foot, a
## ragged ring under the cap, a slight sway in between.
static func _stem_mesh() -> ArrayMesh:
	var profile: Array[Vector2] = [Vector2(0.150, -0.01), Vector2(0.142, 0.03), Vector2(0.112, 0.08), Vector2(0.084, 0.15), Vector2(0.070, 0.24),
		Vector2(0.064, 0.33), Vector2(0.066, 0.405), Vector2(0.118, 0.398), Vector2(0.122, 0.408), Vector2(0.068, 0.440), Vector2(0.074, 0.50),
		Vector2(0.094, 0.56), Vector2(0.13, 0.61)]
	var arr := Sculpt.lathe(profile, 22, [] as Array[Color], 0.07, 7).surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		var v := verts[i]
		var bow := sin(clampf(v.y / 0.6, 0.0, 1.0) * PI)
		v.x += bow * 0.05
		v.z += bow * 0.02
		verts[i] = v
	arr[Mesh.ARRAY_VERTEX] = verts
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


static func _cap_mat(tint: Vector3) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/fungus_cap.gdshader")
	m.set_shader_parameter("tint", tint)
	return m


## A domed mushroom cap about 0.44 wide, centred on the origin: soft folds run out to a
## wavy brim, the underside goes back up to the stalk.
static func _cap_mesh() -> ArrayMesh:
	return Sculpt.sheet(16, 56, func(u: float, v: float) -> Vector3:
		var a := -v * TAU
		var over := minf(u / 0.64, 1.0)
		var r := 0.22 * sin(over * PI * 0.5) if u < 0.64 else lerpf(0.22, 0.02, (u - 0.64) / 0.36)
		var y := 0.135 - 0.150 * pow(over, 2.3) if u < 0.64 else lerpf(-0.015, 0.012, smoothstep(0.0, 0.6, (u - 0.64) / 0.36))
		var fold := (sin(a * 5.0) * 0.6 + sin(a * 8.0 + 1.0) * 0.4) * smoothstep(0.35, 1.0, r / 0.22)
		return Vector3(cos(a) * r * (1.0 + fold * 0.05), y - fold * 0.016 * smoothstep(0.5, 1.0, over), sin(a) * r * (1.0 + fold * 0.05)),
		func(_u: float, _v: float) -> Color: return Color.BLACK, true)


static func _stalk_mat() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/fungus_stalk.gdshader")
	m.set_shader_parameter("own_cap", true)
	return m

@tool
class_name CaveRock
extends StaticBody3D
## Procedural 3D cave rock slab: noise-sculpted 3D mesh, crisp BoxShape3D collision,
## swaying 3D moss/grass blades on top, optional 3D stalactites and hanging roots.
## Origin = center of the rock box (walkable top is at local y = +size.y * 0.5).

const ROCK_MAT := preload("res://materials/rock_material.tres")
const GRASS_MAT := preload("res://materials/grass_material.tres")

@export var size := Vector3(12.0, 6.0, 5.5)
@export var rock_seed := 1
@export var roughness_amp := 0.34
## Off when a CaveLevel supplies one seamless collision outline for the whole map.
@export var collide := true
@export_group("Decoration")
@export var moss := true
@export var stalactites := 0
@export var stalactite_length := Vector2(1.0, 3.6)
@export var hanging_roots := 0

var _sig: Array = []


func _ready() -> void:
	add_to_group("cave_rock")
	_rebuild()
	set_process(Engine.is_editor_hint())


func _process(_delta: float) -> void:
	if _signature() != _sig:
		_rebuild()


func _signature() -> Array:
	return [size, rock_seed, roughness_amp, collide, moss, stalactites, stalactite_length, hanging_roots]


func _rebuild() -> void:
	_sig = _signature()
	for c in get_children():
		c.queue_free()

	var w := size.x
	var hh := size.y * 0.5
	var hd := size.z * 0.5

	# 1. Rounded, undulating play-line collision (matches the sculpted rock at z = 0
	#    so the slime never floats over 90-degree corners or clips into curved walls).
	if collide:
		var col := CollisionShape3D.new()
		col.shape = _build_playline_collision()
		add_child(col)

	# 2. Rounded, noise-sculpted rock mesh. The walkway along the play line
	#    (z ~ 0) stays flat so the slime never floats or sinks; everything the
	#    camera sees away from it gets crumbly, chipped edges.
	var final_mesh := _sculpt_mesh()

	var mi := MeshInstance3D.new()
	mi.mesh = final_mesh
	mi.material_override = ROCK_MAT
	add_child(mi)

	var rng := RandomNumberGenerator.new()
	rng.seed = rock_seed

	# 3. 3D glowing cave moss/grass blades along the walkable top surface.
	if moss and w >= 2.0:
		_build_moss_grass(rng, w, hh, hd)

	# 4. 3D stalactites hanging from the underside.
	if stalactites > 0:
		_build_stalactites(rng, w, hh, hd)

	# 5. 3D hanging roots under ledges & ceilings.
	if hanging_roots > 0:
		_build_roots(rng, w, hh, hd)


func _corner_radius() -> float:
	return minf(0.75, minf(size.x, minf(size.y, size.z)) * 0.3)


## Packs vertices toward the box edges so the rounded corners get enough of them.
static func _edge_dense(u: float, half: float) -> float:
	var s := absf(u) / half
	return signf(u) * half * lerpf(s, 1.0 - (1.0 - s) * (1.0 - s), 0.6)


func _sculpt_mesh() -> ArrayMesh:
	var hw := size.x * 0.5
	var hh := size.y * 0.5
	var hd := size.z * 0.5
	var r := _corner_radius()
	var inner := Vector3(hw - r, hh - r, hd - r)

	var box := BoxMesh.new()
	box.size = size
	box.subdivide_width = clampi(int(size.x / 0.75), 3, 64)
	box.subdivide_height = clampi(int(size.y / 0.75), 3, 48)
	box.subdivide_depth = clampi(int(size.z / 0.6), 3, 12)
	var arrays := box.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]

	var noise := FastNoiseLite.new()
	noise.seed = rock_seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.22
	noise.fractal_octaves = 3

	var rounded_n := PackedVector3Array()
	rounded_n.resize(verts.size())
	for i in verts.size():
		var v := verts[i]
		v = Vector3(_edge_dense(v.x, hw), _edge_dense(v.y, hh), _edge_dense(v.z, hd))
		var cl := v.clamp(-inner, inner)
		var dv := v - cl
		var n := dv.normalized() if dv.length_squared() > 0.000001 else Vector3.UP
		v = cl + n * r
		rounded_n[i] = n

		# How far this spot is from the play line: 0 on the walkway, 1 well off it.
		var off_track := smoothstep(1.0, 2.2, absf(v.z))
		var nz := noise.get_noise_3d(v.x + rock_seed * 13.0, v.y, v.z)
		var nz2 := noise.get_noise_3d(v.x * 2.7 + 41.0, v.y * 2.7, v.z * 2.7)
		var disp := (nz * 0.75 + nz2 * 0.25) * roughness_amp
		var weight := 1.0
		if n.y > 0.6:
			weight = 0.04          # walkway: flat
		elif absf(n.x) > 0.6:
			weight = 0.3           # walls the slime slides on: gently uneven
		weight = lerpf(weight, 1.6, off_track)
		v += n * disp * weight

		# Chip the visible outline (in the camera plane) away from the play line.
		# The top only ever crumbles downward so no lip rises in front of the walkway.
		if off_track > 0.0:
			var cx := noise.get_noise_3d(v.x * 1.7 + 7.0, v.y * 1.7, 3.0) * roughness_amp * 1.4 * off_track
			var cy := noise.get_noise_3d(v.x * 1.7 - 9.0, v.y * 1.7, 11.0) * roughness_amp * 1.4 * off_track
			if v.y > hh - r:
				cy = -absf(cy) - 0.06 * off_track
			v.x += cx * absf(n.x)
			v.y += cy * maxf(absf(n.y), 0.35)
		verts[i] = v

	# Smooth normals, welded across the box's face seams by position.
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	for t in range(0, idx.size(), 3):
		var ia := idx[t]
		var ib := idx[t + 1]
		var ic := idx[t + 2]
		var fn := (verts[ib] - verts[ia]).cross(verts[ic] - verts[ia])
		normals[ia] += fn
		normals[ib] += fn
		normals[ic] += fn
	var weld := {}
	for i in verts.size():
		var key := Vector3i((verts[i] * 256.0).round())
		weld[key] = weld.get(key, Vector3.ZERO) + normals[i] * (1.0 if normals[i].dot(rounded_n[i]) >= 0.0 else -1.0)
	for i in verts.size():
		var n: Vector3 = weld[Vector3i((verts[i] * 256.0).round())]
		normals[i] = n.normalized() if n.length_squared() > 0.0 else rounded_n[i]

	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = null
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Builds a clean extruded ConcavePolygonShape3D matching the exact rounded + noise-sculpted
## XY silhouette at z = 0 so both the player capsule and slime soft-body ring hug corners cleanly.
func _build_playline_collision() -> ConcavePolygonShape3D:
	var hw := size.x * 0.5
	var hh := size.y * 0.5
	var r := _corner_radius()
	var iw := hw - r
	var ih := hh - r

	var noise := FastNoiseLite.new()
	noise.seed = rock_seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.22
	noise.fractal_octaves = 3

	var pts: Array[Vector2] = []
	var step := 1.25
	var nx := maxi(1, int(ceil((iw * 2.0) / step)))
	for i in nx:
		var t := float(i) / float(nx)
		pts.append(_eval_playline_pt(Vector2(lerpf(-iw, iw, t), hh), Vector2.UP, noise))
	_append_arc(pts, Vector2(iw, ih), PI * 0.5, 0.0, r, noise)
	var ny := maxi(1, int(ceil((ih * 2.0) / step)))
	for i in ny:
		var t := float(i) / float(ny)
		pts.append(_eval_playline_pt(Vector2(hw, lerpf(ih, -ih, t)), Vector2.RIGHT, noise))
	_append_arc(pts, Vector2(iw, -ih), 0.0, -PI * 0.5, r, noise)
	for i in nx:
		var t := float(i) / float(nx)
		pts.append(_eval_playline_pt(Vector2(lerpf(iw, -iw, t), -hh), Vector2.DOWN, noise))
	_append_arc(pts, Vector2(-iw, -ih), -PI * 0.5, -PI, r, noise)
	for i in ny:
		var t := float(i) / float(ny)
		pts.append(_eval_playline_pt(Vector2(-hw, lerpf(-ih, ih, t)), Vector2.LEFT, noise))
	_append_arc(pts, Vector2(-iw, ih), PI, PI * 0.5, r, noise)

	var faces := PackedVector3Array()
	var z_half := minf(size.z * 0.5, 1.8)
	var count := pts.size()
	for i in count:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % count]
		var a0 := Vector3(a.x, a.y, -z_half)
		var a1 := Vector3(a.x, a.y, z_half)
		var b0 := Vector3(b.x, b.y, -z_half)
		var b1 := Vector3(b.x, b.y, z_half)
		faces.append(a0); faces.append(b0); faces.append(b1)
		faces.append(a0); faces.append(b1); faces.append(a1)

	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	return shape


func _append_arc(pts: Array[Vector2], center: Vector2, a0: float, a1: float, r: float, noise: FastNoiseLite) -> void:
	var segs := 5
	for i in segs:
		var a := lerpf(a0, a1, float(i) / float(segs))
		var n := Vector2(cos(a), sin(a))
		pts.append(_eval_playline_pt(center + n * r, n, noise))


func _eval_playline_pt(p: Vector2, n: Vector2, noise: FastNoiseLite) -> Vector2:
	var nz := noise.get_noise_3d(p.x + rock_seed * 13.0, p.y, 0.0)
	var nz2 := noise.get_noise_3d(p.x * 2.7 + 41.0, p.y * 2.7, 0.0)
	var disp := (nz * 0.75 + nz2 * 0.25) * roughness_amp
	var weight := 1.0
	if n.y > 0.6:
		weight = 0.04
	elif absf(n.x) > 0.6:
		weight = 0.3
	return p + n * disp * weight


func _build_moss_grass(rng: RandomNumberGenerator, w: float, hh: float, hd: float) -> void:
	var tuft_count := clampi(int(w * 4.2), 8, 115)
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var flat := w * 0.5 - _corner_radius() * 0.85
	var max_z := minf(hd - 0.5, 1.65)

	for t in tuft_count:
		var tx := rng.randf_range(-flat, flat)
		var tz := rng.randf_range(-max_z, max_z)
		var blades_in_tuft := rng.randi_range(3, 6)
		var tuft_glow := rng.randf() < 0.24
		var tuft_h := rng.randf_range(0.24, 0.72)
		for k in blades_in_tuft:
			var bx := clampf(tx + rng.randf_range(-0.20, 0.20), -flat, flat)
			var bz := clampf(tz + rng.randf_range(-0.16, 0.16), -max_z, max_z)
			var h_scale := tuft_h * rng.randf_range(0.70, 1.22)
			var w_scale := rng.randf_range(0.048, 0.088)
			var fan := (float(k) / maxf(float(blades_in_tuft - 1), 1.0) - 0.5) * 0.85
			var b := Basis()
			b = b.rotated(Vector3.UP, rng.randf_range(-0.95, 0.95))
			b = b.rotated(Vector3.FORWARD, fan + rng.randf_range(-0.16, 0.16))
			b = b.scaled(Vector3(w_scale, h_scale, w_scale))
			transforms.append(Transform3D(b, Vector3(bx, hh - 0.04, bz)))
			var glowing := 1.0 if (tuft_glow and k <= 1) else 0.0
			colors.append(Color(glowing, rng.randf(), 0.0, 1.0))

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _make_blade_mesh()
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		mm.set_instance_color(i, colors[i])

	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = GRASS_MAT
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


## Gracefully arching 4-segment grass blade (UV.y = 1 at root, 0 at tip).
func _make_blade_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 4
	var pts: Array[Vector3] = []
	var widths: Array[float] = []
	for i in segs + 1:
		var t := float(i) / float(segs)
		# Gentle outward arch so blades look lush & organic rather than stiff needles.
		var bend_x := 0.44 * t * t
		var y := t - 0.14 * t * t * t
		pts.append(Vector3(bend_x, y, 0.0))
		widths.append(0.42 * pow(1.0 - t, 0.75) + 0.02)
	for i in segs:
		var a := pts[i]
		var b := pts[i + 1]
		var wa := widths[i]
		var wb := widths[i + 1]
		var ua := 1.0 - float(i) / float(segs)
		var ub := 1.0 - float(i + 1) / float(segs)
		st.set_normal(Vector3(0, 0.28, 1).normalized())
		if i < segs - 1:
			st.set_uv(Vector2(0, ua)); st.add_vertex(a + Vector3(-wa, 0, 0))
			st.set_uv(Vector2(1, ua)); st.add_vertex(a + Vector3(wa, 0, 0))
			st.set_uv(Vector2(1, ub)); st.add_vertex(b + Vector3(wb, 0, 0))
			st.set_uv(Vector2(0, ua)); st.add_vertex(a + Vector3(-wa, 0, 0))
			st.set_uv(Vector2(1, ub)); st.add_vertex(b + Vector3(wb, 0, 0))
			st.set_uv(Vector2(0, ub)); st.add_vertex(b + Vector3(-wb, 0, 0))
		else:
			st.set_uv(Vector2(0, ua)); st.add_vertex(a + Vector3(-wa, 0, 0))
			st.set_uv(Vector2(1, ua)); st.add_vertex(a + Vector3(wa, 0, 0))
			st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(b)
	return st.commit()


func _build_stalactites(rng: RandomNumberGenerator, w: float, hh: float, hd: float) -> void:
	for i in stalactites:
		var length := rng.randf_range(stalactite_length.x, stalactite_length.y)
		var rad := rng.randf_range(0.34, 0.88)
		var m := MeshInstance3D.new()
		m.mesh = _make_craggy_cone(rad, length, float(i) * 3.7 + float(rock_seed))
		m.material_override = ROCK_MAT
		# Keep decorative stalactites strictly behind the play line (z = 0) so ceiling-crawling slimes never clip them.
		var z_front := -maxf(1.25, rad + 0.65)
		var z_back := minf(-hd * 0.85, z_front - 0.35)
		m.position = Vector3(
			rng.randf_range(-w * 0.44, w * 0.44),
			-hh - length * 0.40,
			rng.randf_range(z_back, z_front)
		)
		m.rotation = Vector3(rng.randf_range(-0.06, 0.06), rng.randf_range(0, TAU), rng.randf_range(-0.06, 0.06))
		add_child(m)


func _make_craggy_cone(rad: float, length: float, salt: float) -> ArrayMesh:
	var cyl := CylinderMesh.new()
	cyl.top_radius = rad
	cyl.bottom_radius = 0.03
	cyl.height = length
	cyl.radial_segments = 10
	cyl.rings = 6
	var arr := cyl.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for k in verts.size():
		var v := verts[k]
		var u := clampf(v.y / maxf(length, 0.01) + 0.5, 0.0, 1.0)  # 0 at tip, 1 at ceiling root
		var ang := atan2(v.z, v.x)
		var flute := 1.0 + 0.20 * sin(ang * 3.0 + u * 4.5 + salt) * u + 0.10 * cos(ang * 5.0 - u * 3.2) * u
		var flare := 1.0 + 0.25 * pow(u, 3.0)
		v.x *= flute * flare
		v.z *= flute * flare
		verts[k] = v
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TANGENT] = null
	var st := SurfaceTool.new()
	var tmp := ArrayMesh.new()
	tmp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	st.create_from(tmp, 0)
	st.generate_normals()
	return st.commit()


func _build_roots(rng: RandomNumberGenerator, w: float, hh: float, hd: float) -> void:
	var root_mat := StandardMaterial3D.new()
	root_mat.albedo_color = Color(0.075, 0.13, 0.15)
	root_mat.roughness = 0.88
	root_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	root_mat.rim_enabled = true
	root_mat.rim = 0.48
	root_mat.rim_tint = 0.35
	var tendril := _make_root_tendril()
	for i in hanging_roots:
		var length := rng.randf_range(0.85, 2.8)
		var curve := rng.randf_range(0.18, 0.48) * (-1.0 if rng.randf() < 0.5 else 1.0)
		var m := MeshInstance3D.new()
		m.mesh = tendril
		m.material_override = root_mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.scale = Vector3(curve, length, 1.0)
		m.position = Vector3(
			rng.randf_range(-w * 0.44, w * 0.44),
			-hh + 0.06,
			rng.randf_range(-maxf(hd * 0.82, 1.3), -0.95)
		)
		m.rotation.y = rng.randf_range(-0.35, 0.35)
		add_child(m)


func _make_root_tendril() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 7
	for i in segs:
		var t0 := float(i) / float(segs)
		var t1 := float(i + 1) / float(segs)
		var x0 := sin(t0 * PI * 1.1) * 0.65 + t0 * t0 * 0.35
		var x1 := sin(t1 * PI * 1.1) * 0.65 + t1 * t1 * 0.35
		var w0 := lerpf(0.052, 0.010, t0)
		var w1 := lerpf(0.052, 0.010, t1)
		st.set_normal(Vector3.BACK)
		st.add_vertex(Vector3(x0 - w0, -t0, 0.0))
		st.add_vertex(Vector3(x0 + w0, -t0, 0.0))
		st.add_vertex(Vector3(x1 + w1, -t1, 0.0))
		st.add_vertex(Vector3(x0 - w0, -t0, 0.0))
		st.add_vertex(Vector3(x1 + w1, -t1, 0.0))
		st.add_vertex(Vector3(x1 - w1, -t1, 0.0))
	st.generate_normals()
	return st.commit()

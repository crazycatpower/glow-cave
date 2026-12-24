@tool
class_name FX
extends RefCounted
## Shared 3D particle bursts and procedural materials/meshes.

static var _sphere_mesh: SphereMesh
static var _fade_ramp: Gradient
static var _mats := {}
static var _quad: QuadMesh
static var _shrink: Curve
static var _swell: Curve


static func droplet_mesh() -> SphereMesh:
	if _sphere_mesh == null:
		_sphere_mesh = SphereMesh.new()
		_sphere_mesh.radius = 0.06
		_sphere_mesh.height = 0.12
		_sphere_mesh.radial_segments = 8
		_sphere_mesh.rings = 4
	return _sphere_mesh


static func _get_fade_ramp() -> Gradient:
	if _fade_ramp == null:
		_fade_ramp = Gradient.new()
		_fade_ramp.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
		_fade_ramp.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
	return _fade_ramp


## One-shot 3D particle burst that frees itself when finished.
static func burst_3d(parent: Node, pos: Vector3, color: Color, amount := 10,
		speed := Vector2(2.0, 6.0), dir := Vector3.UP, spread := 55.0, gravity := -24.0,
		scale_range := Vector2(0.5, 1.2), lifetime := 0.55, additive := false) -> void:
	if parent == null:
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = maxi(1, amount)
	p.lifetime = lifetime
	p.local_coords = false
	p.mesh = droplet_mesh()
	p.direction = dir.normalized() if dir.length_squared() > 0.0001 else Vector3.UP
	p.spread = spread
	p.gravity = Vector3(0.0, gravity, 0.0)
	p.initial_velocity_min = speed.x
	p.initial_velocity_max = speed.y
	p.scale_amount_min = scale_range.x
	p.scale_amount_max = scale_range.y
	p.color = color
	p.color_ramp = _get_fade_ramp()

	# Three kinds: sparks of light, drops of goo, and light grey dust that hangs in the air.
	var dust := not additive and gravity > -12.0
	p.material_override = _burst_material(additive, dust)
	if additive or dust:
		if _quad == null:
			_quad = QuadMesh.new()
			_quad.size = Vector2.ONE * 0.30
			_shrink = Curve.new()
			for at: Vector2 in [Vector2(0.0, 1.0), Vector2(0.35, 0.85), Vector2(1.0, 0.12)]:
				_shrink.add_point(at)
			_swell = Curve.new()
			_swell.max_value = 4.0
			for at: Vector2 in [Vector2(0.0, 1.0), Vector2(1.0, 3.6)]:
				_swell.add_point(at)
		p.mesh = _quad
		p.scale_amount_curve = _swell if dust else _shrink
		p.damping_min = speed.x * 0.6
		p.damping_max = speed.y * 0.6

	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.finished.connect(p.queue_free)


## Shared particle materials (colour comes from the particles' vertex colour), so
## bursts don't each create a new material.
static func _burst_material(additive: bool, dust := false) -> Material:
	var key := "spark" if additive else ("dust" if dust else "goo")
	if not _mats.has(key):
		if additive or dust:
			var soft := ShaderMaterial.new()
			soft.shader = preload("res://shaders/soft_mote.gdshader") if additive else preload("res://shaders/soft_puff.gdshader")
			if additive:
				soft.set_shader_parameter("lean", 0.15)
			_mats[key] = soft
		else:
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.vertex_color_use_as_albedo = true
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_mats[key] = mat
	return _mats[key]


# ---------------------------------------------------------------- shared props

static func _h3(p: Vector3, salt: float) -> float:
	var s := sin(p.dot(Vector3(12.9898, 78.233, 37.719)) + salt * 17.13) * 43758.5453
	return (s - floorf(s)) * 2.0 - 1.0


## Low-poly chipped slab (flat shaded): rounded box whose vertices are jittered by
## position, so it reads as hewn stone / crystal instead of a perfect box. The top
## stays flat near the play line (z ~ 0) so the slime sits on it exactly.
static func faceted_slab(sz: Vector3, seed_val: int, jitter := 0.12) -> ArrayMesh:
	var box := BoxMesh.new()
	box.size = sz
	box.subdivide_width = clampi(int(sz.x / 0.7), 2, 24)
	box.subdivide_height = clampi(int(sz.y / 0.7), 1, 16)
	box.subdivide_depth = clampi(int(sz.z / 0.7), 2, 10)
	var arrays := box.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var h := sz * 0.5
	var r := minf(0.45, minf(sz.x, minf(sz.y, sz.z)) * 0.38)
	var inner := h - Vector3(r, r, r)
	for i in verts.size():
		var v := verts[i]
		var cl := v.clamp(-inner, inner)
		var dv := v - cl
		var n := dv.normalized() if dv.length_squared() > 0.000001 else Vector3.UP
		v = cl + n * r
		var key := (v * 8.0).round() + Vector3(seed_val, 0.0, 0.0)
		var j := Vector3(_h3(key, 1.0), _h3(key, 2.0), _h3(key, 3.0)) * jitter
		if v.y > h.y - r * 0.5 and absf(v.z) < 1.0:
			j.y = minf(j.y, 0.0) * 0.3  # walkway: only chips downward, barely
		verts[i] = v + j
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)  # flat facets
	for t in idx:
		st.add_vertex(verts[t])
	st.generate_normals()
	return st.commit()


## Hexagonal crystal prism with a pointed tip, base at y = 0, growing up +Y.
static func crystal_prism(rad: float, hgt: float, sides := 6, tip := 0.26) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var shoulder := hgt * (1.0 - tip)
	var top := Vector3(0.0, hgt, 0.0)
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var b0 := Vector3(cos(a0) * rad, 0.0, sin(a0) * rad)
		var b1 := Vector3(cos(a1) * rad, 0.0, sin(a1) * rad)
		var s0 := Vector3(b0.x * 0.94, shoulder, b0.z * 0.94)
		var s1 := Vector3(b1.x * 0.94, shoulder, b1.z * 0.94)
		for v in [b0, s0, s1, b0, s1, b1, s0, top, s1]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()


## A loose piece of crystal, whole on every side: two points round a crooked belt.
static func splinter(rad: float, hgt: float, sides := 5, belt := 0.36) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var foot := Vector3(rad * 0.3, -hgt * belt, 0.0)
	var head := Vector3(-rad * 0.2, hgt * (1.0 - belt), 0.0)
	var ring: Array[Vector3] = []
	for i in sides:
		var a := TAU * float(i) / float(sides)
		ring.append(Vector3(cos(a), sin(float(i) * 2.4) * 0.35, sin(a)) * rad)
	for i in sides:
		var s0 := ring[i]
		var s1 := ring[(i + 1) % sides]
		for v in [foot, s0, s1, s0, head, s1]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()


## Translucent crystal material that reads against the dark cave without blowing out.
static func crystal_material(col: Color, glow := 0.45, alpha := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	# Colours may be HDR (>1); keep the body itself dark so only the glow is bright.
	var mx := maxf(col.r, maxf(col.g, col.b))
	var base := Color(col.r / mx, col.g / mx, col.b / mx)
	m.albedo_color = Color(base.r * 0.12, base.g * 0.22, base.b * 0.28, alpha)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if alpha < 1.0 else BaseMaterial3D.TRANSPARENCY_DISABLED
	m.emission_enabled = true
	m.emission = base
	m.emission_energy_multiplier = glow
	m.roughness = 0.24
	m.metallic = 0.1
	m.rim_enabled = true
	m.rim = 0.45
	m.rim_tint = 0.9
	return m

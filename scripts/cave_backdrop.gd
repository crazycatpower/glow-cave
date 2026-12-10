@tool
class_name CaveBackdrop
extends Node3D
## Procedural 3D cavern depth environment:
## - Sculpted atmospheric back cavern vault wall (biome-reactive aerial perspective)
## - Multi-depth fluted rock columns + sweeping subterranean cathedral arches
## - Distant bioluminescent shelf-fungi, crystal silhouettes, and swaying glow-tendrils
## - Softly swaying out-of-focus foreground ceiling vines for 2.5D parallax depth

const BACKDROP_SHADER := preload("res://shaders/backdrop_3d.gdshader")
const SOFT_MOTE_SHADER := preload("res://shaders/soft_mote.gdshader")

@export var level_width := 155.0
@export var level_height := 60.0
@export var backdrop_seed := 42

var _layer_mats: Array[ShaderMaterial] = []


func _ready() -> void:
	add_to_group("cave_backdrop")
	_rebuild()
	# Terrain nodes come after the backdrop in the tree; build the framing once they exist.
	_build_foreground.call_deferred()


func set_biome_atmosphere(fog_col: Color, amb_col: Color) -> void:
	for m in _layer_mats:
		if m:
			m.set_shader_parameter("fog_tint", fog_col)
			m.set_shader_parameter("ambient_tint", amb_col)


func _make_backdrop_mat(base_col: Color, haze: float, rim: float, sway := 0.0, cull_off := false) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = BACKDROP_SHADER
	sm.set_shader_parameter("base_tint", base_col)
	sm.set_shader_parameter("fog_tint", Color(0.115, 0.215, 0.305))
	sm.set_shader_parameter("ambient_tint", Color(0.24, 0.38, 0.50))
	sm.set_shader_parameter("layer_haze", haze)
	sm.set_shader_parameter("rim_strength", rim)
	sm.set_shader_parameter("sway_amount", sway)
	if cull_off:
		# Tendril ribbons are two-sided; columns stay back-culled.
		pass
	_layer_mats.append(sm)
	return sm


func _rebuild() -> void:
	for c in get_children():
		c.queue_free()
	_layer_mats.clear()

	var rng := RandomNumberGenerator.new()
	rng.seed = backdrop_seed

	# 1. Deep cavern back vault wall (Z = -25) spanning the entire 4-biome world.
	var back_wall := MeshInstance3D.new()
	var wall_mesh := BoxMesh.new()
	wall_mesh.size = Vector3(level_width + 200.0, level_height + 140.0, 2.0)
	wall_mesh.subdivide_width = 24
	wall_mesh.subdivide_height = 16
	var back_mat := _make_backdrop_mat(Color(0.035, 0.062, 0.098), 0.78, 0.15)
	back_wall.mesh = wall_mesh
	back_wall.material_override = back_mat
	back_wall.position = Vector3(level_width * 0.5, level_height * 0.5, -25.0)
	back_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(back_wall)

	# 2. Mid-depth & far-depth 3D cavern pillars + sweeping vault arches.
	var pillar_mat_mid := _make_backdrop_mat(Color(0.042, 0.072, 0.112), 0.30, 0.58)
	var pillar_mat_far := _make_backdrop_mat(Color(0.052, 0.088, 0.135), 0.58, 0.38)

	# Soft radial glowing bioluminescent spore specks (no harsh polygon edges!).
	var glow_dot_mat := ShaderMaterial.new()
	glow_dot_mat.shader = SOFT_MOTE_SHADER
	glow_dot_mat.set_shader_parameter("tint", Color(0.42, 1.05, 1.18, 0.82))
	glow_dot_mat.set_shader_parameter("core_sharpness", 4.8)
	glow_dot_mat.set_shader_parameter("halo_strength", 0.75)

	var warm_dot_mat := ShaderMaterial.new()
	warm_dot_mat.shader = SOFT_MOTE_SHADER
	warm_dot_mat.set_shader_parameter("tint", Color(1.18, 0.88, 0.42, 0.78))
	warm_dot_mat.set_shader_parameter("core_sharpness", 4.8)
	warm_dot_mat.set_shader_parameter("halo_strength", 0.75)

	var dot_quad := QuadMesh.new()
	dot_quad.size = Vector2(0.42, 0.42)

	# Distant glowing shelf-fungi material for mid-background pillars.
	var shelf_mat := StandardMaterial3D.new()
	shelf_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shelf_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shelf_mat.albedo_color = Color(0.28, 0.82, 0.88, 0.52)

	var shelf_warm_mat := StandardMaterial3D.new()
	shelf_warm_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shelf_warm_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shelf_warm_mat.albedo_color = Color(0.86, 0.62, 0.96, 0.46)

	var shelf_mesh := CylinderMesh.new()
	shelf_mesh.top_radius = 0.52
	shelf_mesh.bottom_radius = 0.18
	shelf_mesh.height = 0.10
	shelf_mesh.radial_segments = 10

	var col_mesh := _make_organic_column()
	var arch_mesh := _make_cavern_arch()
	var stal_mesh := _make_craggy_stalactite()
	var full_h := level_height + 46.0

	for layer in 2:
		var z_min := -8.8 if layer == 0 else -15.5
		var z_max := -12.8 if layer == 0 else -21.0
		var mat := pillar_mat_mid if layer == 0 else pillar_mat_far
		var pillar_count := maxi(18, int(level_width * 0.085)) if layer == 0 else maxi(24, int(level_width * 0.115))
		var prev_x := -999.0
		var prev_z := -12.0

		# Sort X positions so adjacent columns can be bridged by sweeping stone vault arches!
		var xs: Array[float] = []
		for i in pillar_count:
			xs.append(rng.randf_range(-18.0, level_width + 18.0))
		xs.sort()

		for i in pillar_count:
			var x := xs[i]
			var z := rng.randf_range(z_min, z_max)
			var rad := rng.randf_range(1.5, 3.8) if layer == 0 else rng.randf_range(2.2, 5.0)
			var mi := MeshInstance3D.new()
			mi.mesh = col_mesh
			mi.material_override = mat
			mi.position = Vector3(x, level_height * 0.5, z)
			mi.scale = Vector3(rad, full_h, rad * rng.randf_range(0.85, 1.2))
			mi.rotation = Vector3(rng.randf_range(-0.03, 0.03), rng.randf_range(0, TAU), rng.randf_range(-0.045, 0.045))
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)

			# Span a sweeping stone cavern rib/arch to the previous column when spacing is natural.
			var span := x - prev_x
			if i > 0 and span > 7.5 and span < 26.0 and rng.randf() < 0.68:
				var arch := MeshInstance3D.new()
				arch.mesh = arch_mesh
				arch.material_override = mat
				var arch_y := rng.randf_range(level_height * 0.34, level_height * 0.82)
				arch.position = Vector3((prev_x + x) * 0.5, arch_y, (prev_z + z) * 0.5 - 0.5)
				arch.scale = Vector3(span * 0.54, rng.randf_range(3.2, 7.2), rng.randf_range(1.2, 2.4))
				arch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(arch)
			prev_x = x
			prev_z = z

			# Soft radial bioluminescent spore clusters clinging to background pillars.
			for k in rng.randi_range(2, 5):
				var dot := MeshInstance3D.new()
				dot.mesh = dot_quad
				dot.material_override = warm_dot_mat if rng.randf() < 0.24 else glow_dot_mat
				dot.position = Vector3(
					x + rng.randf_range(-rad * 0.6, rad * 0.6),
					rng.randf_range(6.0, level_height - 6.0),
					z + rad * 0.88
				)
				dot.scale = Vector3.ONE * rng.randf_range(0.45, 1.25)
				dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(dot)

			# Clustered glowing shelf-fungi silhouettes on mid-depth pillars.
			if layer == 0 and rng.randf() < 0.65:
				var cluster_y := rng.randf_range(12.0, level_height - 14.0)
				var side := -1.0 if rng.randf() < 0.5 else 1.0
				var use_warm := (position.x + x) > 60.0  # violet tint in fungal / spore-shaft regions
				for s_idx in rng.randi_range(2, 4):
					var sh := MeshInstance3D.new()
					sh.mesh = shelf_mesh
					sh.material_override = shelf_warm_mat if use_warm else shelf_mat
					var sc := rng.randf_range(0.55, 1.25)
					sh.scale = Vector3(sc * 1.3, sc * 0.8, sc)
					sh.position = Vector3(
						x + side * rad * rng.randf_range(0.55, 0.82),
						cluster_y + s_idx * 0.42,
						z + rad * 0.55
					)
					sh.rotation = Vector3(0.12, 0.0, -side * 0.18)
					sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					add_child(sh)

		# Organic craggy background stalactites & stalagmites framing upper/lower vaults.
		for i in maxi(26, int(level_width * 0.12)):
			var x := rng.randf_range(-10.0, level_width + 10.0)
			var z := rng.randf_range(z_min, z_max)
			var length := rng.randf_range(5.5, 16.0)
			var rad := rng.randf_range(0.9, 2.4)
			var mi := MeshInstance3D.new()
			mi.mesh = stal_mesh
			mi.material_override = mat
			mi.position = Vector3(x, level_height + 2.0 - length * 0.45, z)
			mi.scale = Vector3(rad, length, rad)
			mi.rotation.y = rng.randf_range(0.0, TAU)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)

	# 2b. Gracefully curving & swaying bioluminescent hanging tendrils in mid-background.
	var tendril_mat := StandardMaterial3D.new()
	tendril_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tendril_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tendril_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	tendril_mat.albedo_color = Color(0.24, 0.68, 0.74, 0.26)
	var vine_mesh := _make_curved_tendril()
	for i in maxi(28, int(level_width * 0.13)):
		var tx := rng.randf_range(-6.0, level_width + 6.0)
		var tz := rng.randf_range(-10.8, -5.8)
		var tlen := rng.randf_range(5.0, 13.0)
		var top_y := rng.randf_range(16.0, level_height - 5.0)
		var curve_sign := -1.0 if rng.randf() < 0.5 else 1.0
		var curve_amp := rng.randf_range(0.35, 0.95) * curve_sign
		var s := MeshInstance3D.new()
		s.mesh = vine_mesh
		s.material_override = tendril_mat
		s.scale = Vector3(curve_amp, tlen, 1.0)
		s.position = Vector3(tx, top_y, tz)
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(s)
		# Delicate soft-halo glow buds along the curving vine.
		for k in rng.randi_range(2, 4):
			var frac := clampf(rng.randf_range(0.22, 0.96), 0.15, 0.98)
			var cx := sin(frac * PI * 1.15) * 0.55 * curve_amp
			var bead := MeshInstance3D.new()
			bead.mesh = dot_quad
			bead.material_override = warm_dot_mat if rng.randf() < 0.25 else glow_dot_mat
			bead.position = Vector3(tx + cx, top_y - tlen * frac, tz)
			bead.scale = Vector3.ONE * rng.randf_range(0.38, 0.85)
			bead.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(bead)


## Builds a unit-height organic fluted hourglass stalactite-stalagmite column mesh.
func _make_organic_column() -> ArrayMesh:
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 1.0
	cyl.radial_segments = 14
	cyl.rings = 16
	var arr := cyl.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		var v := verts[i]
		var t := v.y * 2.0  # -1..+1
		var flare := 0.54 + 0.68 * (t * t)
		var angle := atan2(v.z, v.x)
		var ridge := 1.0 + 0.16 * sin(angle * 3.0 + t * 2.4) + 0.10 * cos(angle * 5.0 - t * 3.2) + 0.05 * sin(angle * 7.0)
		v.x *= flare * ridge
		v.z *= flare * ridge
		verts[i] = v
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TANGENT] = null
	var st := SurfaceTool.new()
	var tmp := ArrayMesh.new()
	tmp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	st.create_from(tmp, 0)
	st.generate_normals()
	return st.commit()


## Builds a sweeping organic stone arch spanning x = -1..+1 and rising y = 0..+1.
func _make_cavern_arch() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 14
	var sides := 8
	for i in segs:
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		var a0 := lerpf(-PI * 0.48, PI * 0.48, u0)
		var a1 := lerpf(-PI * 0.48, PI * 0.48, u1)
		var c0 := Vector3(sin(a0), cos(a0) - 0.15, 0.0)
		var c1 := Vector3(sin(a1), cos(a1) - 0.15, 0.0)
		var t0 := Vector3(cos(a0), -sin(a0), 0.0).normalized()
		var t1 := Vector3(cos(a1), -sin(a1), 0.0).normalized()
		var n0 := Vector3(-t0.y, t0.x, 0.0)
		var n1 := Vector3(-t1.y, t1.x, 0.0)
		# Thicker haunches at the pillars, sleek crown at the apex.
		var r0 := 0.22 + 0.24 * pow(absf(u0 * 2.0 - 1.0), 1.6)
		var r1 := 0.22 + 0.24 * pow(absf(u1 * 2.0 - 1.0), 1.6)
		for k in sides:
			var p0 := TAU * float(k) / float(sides)
			var p1 := TAU * float(k + 1) / float(sides)
			var cr0 := 1.0 + 0.14 * sin(p0 * 3.0 + u0 * 6.0)
			var cr1 := 1.0 + 0.14 * sin(p1 * 3.0 + u0 * 6.0)
			var cr2 := 1.0 + 0.14 * sin(p0 * 3.0 + u1 * 6.0)
			var cr3 := 1.0 + 0.14 * sin(p1 * 3.0 + u1 * 6.0)
			var v00 := c0 + (n0 * cos(p0) + Vector3.BACK * sin(p0)) * (r0 * cr0)
			var v01 := c0 + (n0 * cos(p1) + Vector3.BACK * sin(p1)) * (r0 * cr1)
			var v10 := c1 + (n1 * cos(p0) + Vector3.BACK * sin(p0)) * (r1 * cr2)
			var v11 := c1 + (n1 * cos(p1) + Vector3.BACK * sin(p1)) * (r1 * cr3)
			st.add_vertex(v00); st.add_vertex(v10); st.add_vertex(v11)
			st.add_vertex(v00); st.add_vertex(v11); st.add_vertex(v01)
	st.generate_normals()
	return st.commit()


## Unit-height craggy tapered stalactite mesh.
func _make_craggy_stalactite() -> ArrayMesh:
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 0.04
	cyl.height = 1.0
	cyl.radial_segments = 10
	cyl.rings = 8
	var arr := cyl.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		var v := verts[i]
		var t := v.y + 0.5  # 0 at tip, 1 at root
		var angle := atan2(v.z, v.x)
		var crag := (1.0 + 0.22 * sin(angle * 3.0 + t * 5.0) * t + 0.10 * cos(angle * 5.0 - t * 4.0)) * pow(t, 0.25)
		v.x *= crag
		v.z *= crag
		verts[i] = v
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TANGENT] = null
	var st := SurfaceTool.new()
	var tmp := ArrayMesh.new()
	tmp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	st.create_from(tmp, 0)
	st.generate_normals()
	return st.commit()


## Gracefully curving unit-length hanging tendril ribbon (extends from y = 0 down to y = -1).
func _make_curved_tendril() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 10
	for i in segs:
		var t0 := float(i) / float(segs)
		var t1 := float(i + 1) / float(segs)
		var x0 := sin(t0 * PI * 1.15) * 0.55
		var x1 := sin(t1 * PI * 1.15) * 0.55
		var w0 := lerpf(0.030, 0.006, t0)
		var w1 := lerpf(0.030, 0.006, t1)
		st.set_normal(Vector3(0, 0, 1))
		st.add_vertex(Vector3(x0 - w0, -t0, 0.0))
		st.add_vertex(Vector3(x0 + w0, -t0, 0.0))
		st.add_vertex(Vector3(x1 + w1, -t1, 0.0))
		st.add_vertex(Vector3(x0 - w0, -t0, 0.0))
		st.add_vertex(Vector3(x1 + w1, -t1, 0.0))
		st.add_vertex(Vector3(x1 - w1, -t1, 0.0))
	return st.commit()


## Dark, out-of-focus foreground framing vines hanging gently from high ceilings.
func _build_foreground() -> void:
	var terrain := get_node_or_null("../Level/Terrain")
	if terrain == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = backdrop_seed + 7
	var fg := Node3D.new()
	fg.top_level = true
	add_child(fg)

	var fg_mat := StandardMaterial3D.new()
	fg_mat.albedo_color = Color(0.012, 0.022, 0.034)
	fg_mat.roughness = 0.94
	fg_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	fg_mat.rim_enabled = true
	fg_mat.rim = 0.35
	fg_mat.rim_tint = 0.25

	var vine := _make_curved_tendril()
	var leaf := SphereMesh.new()
	leaf.radius = 0.17
	leaf.height = 0.12
	leaf.radial_segments = 8
	leaf.rings = 4

	for body in terrain.get_children():
		if not (body is Node3D) or body.get("size") == null:
			continue
		var sz: Vector3 = body.get("size")
		var pos: Vector3 = body.position
		var bottom := pos.y - sz.y * 0.5
		if body.get("stalactites") and int(body.get("stalactites")) > 0:
			var count := maxi(1, int(sz.x / 15.0))
			for i in count:
				var vx := rng.randf_range(pos.x - sz.x * 0.45, pos.x + sz.x * 0.45)
				var vlen := rng.randf_range(4.0, 8.0)
				var vz := rng.randf_range(7.5, 9.5)
				var curve_amp := rng.randf_range(0.3, 0.75) * (-1.0 if rng.randf() < 0.5 else 1.0)
				var m := MeshInstance3D.new()
				m.mesh = vine
				m.material_override = fg_mat
				m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				m.scale = Vector3(curve_amp, vlen, 1.0)
				m.position = Vector3(vx, bottom + 0.5, vz)
				fg.add_child(m)
				for k in rng.randi_range(3, 5):
					var frac := rng.randf_range(0.2, 0.90)
					var cx := sin(frac * PI * 1.15) * 0.55 * curve_amp
					var l := MeshInstance3D.new()
					l.mesh = leaf
					l.material_override = fg_mat
					l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					l.position = Vector3(vx + cx + rng.randf_range(-0.12, 0.12), bottom + 0.5 - frac * vlen, vz)
					l.rotation.z = rng.randf_range(-1.0, 1.0)
					l.scale = Vector3(rng.randf_range(0.8, 1.45), 0.75, 0.6)
					fg.add_child(l)

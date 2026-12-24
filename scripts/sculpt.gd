class_name Sculpt
extends RefCounted
## Smooth procedural shapes for the stage relics: worn stones, twisting roots and
## stone petals. Vertex colour feeds shrine_stone.gdshader (r = glowing seam,
## g = worn edge).

const SHADER := preload("res://shaders/shrine_stone.gdshader")
const HIDE := preload("res://shaders/hide.gdshader")
const FACET := preload("res://shaders/crystal_gate.gdshader")
const EMBER := preload("res://shaders/heart_ember.gdshader")


static func material(params := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	for key: String in params:
		m.set_shader_parameter(key, params[key])
	return m


static func bark(params := {}) -> ShaderMaterial:
	var base := {"stone_dark": Color("17222b"), "stone_light": Color("4d6468"), "moss": 0.85,
		"detail": 2.2, "grain_stretch": 4.0}
	base.merge(params, true)
	return material(base)


## Skin of the shadow creatures: chitin, horn, torn veils.
static func hide(params := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = HIDE
	for key: String in params:
		m.set_shader_parameter(key, params[key])
	return m


## Faceted crystal, dark at the root and lit at the tip; `top` is the height of the tips.
static func facet(tint: Color, top := 1.0, root := 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = FACET
	m.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	m.set_shader_parameter("root", root)
	m.set_shader_parameter("top", top)
	return m


## A part of a relic painted like the plants around it, with `glow` of its own light.
static func lit(tint: Color, glow := 0.6, lean := 0.2, dark := 0.45) -> ShaderMaterial:
	var m := CaveLevel.flora_mat(tint, glow, lean, dark)
	m.set_shader_parameter("follow", 0.0)
	return m


static func ember(tint: Color, heat := 0.4) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = EMBER
	m.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	m.set_shader_parameter("heat", heat)
	return m


## A free surface: `at` and `shade` take (u, v), both 0..1. `loop` closes it along v.
static func sheet(nu: int, nv: int, at: Callable, shade: Callable, loop := false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in nu + 1:
		for j in nv + 1:
			var u := float(i) / nu
			var v := float(j % nv if loop else j) / nv
			st.set_color(shade.call(u, v))
			st.add_vertex(at.call(u, v))
	for i in nu:
		for j in nv:
			var a := i * (nv + 1) + j
			var b := a + nv + 1
			for k: int in [a, a + 1, b, a + 1, b + 1, b]:
				st.add_index(k)
	st.generate_normals()
	return st.commit()


static func part(parent: Node3D, mesh: Mesh, mat: Material, pos := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	m.rotation = rot
	parent.add_child(m)
	return m


## A water-worn stone: between a box and a ball, dented by noise. `softness` 0 = block.
static func stone(size: Vector3, seed_val: int, softness := 0.45, dent := 0.1) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed_val
	noise.frequency = 0.55
	var n := 9
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face in 6:
		var axis := face / 2
		var sgn := 1.0 if face % 2 == 0 else -1.0
		for i in n:
			for j in n:
				var q: Array[Vector3] = []
				for k: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
					var a := (i + k.x) * 2.0 / n - 1.0
					var b := (j + k.y) * 2.0 / n - 1.0
					var v := Vector3.ZERO
					v[axis] = sgn
					v[(axis + 1) % 3] = a
					v[(axis + 2) % 3] = b
					q.append(v)
				if sgn < 0.0:
					q.reverse()
				for t: int in [0, 2, 1, 0, 3, 2]:
					var v := q[t]
					var ball := v.normalized()
					var box := v * 0.86
					var p := box.lerp(ball, softness)
					p += ball * noise.get_noise_3dv(ball * 2.6 + Vector3.ONE * seed_val) * dent * 2.0
					var corner := smoothstep(1.15, 1.6, v.length())
					st.set_color(Color(0.0, corner, 0.0))
					st.add_vertex(p * size * 0.5)
	st.generate_normals()
	return st.commit()


## A root or vine through `pts` (smoothed), `radii` sampled along it, lightly fluted.
## With a `pace` (0..1) every vertex also knows the middle of the root (UV, UV2.x) and that
## pace (UV2.y), so a shader can let it grow out to a point.
static func tube(pts: Array[Vector3], radii: Array[float], seed_val := 1, sides := 9, step := 0.13, pace := -1.0) -> ArrayMesh:
	var curve := Curve3D.new()
	curve.bake_interval = 0.05
	for i in pts.size():
		var a := pts[maxi(i - 1, 0)]
		var b := pts[mini(i + 1, pts.size() - 1)]
		var h := (b - a) / 6.0
		curve.add_point(pts[i], -h, h)
	var length := curve.get_baked_length()
	var rows := maxi(3, int(length / step))
	var noise := FastNoiseLite.new()
	noise.seed = seed_val
	noise.frequency = 0.9
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side := Vector3.ZERO
	for i in rows + 1:
		var t := float(i) / rows
		var at := curve.sample_baked(t * length, true)
		var ahead := curve.sample_baked(minf(t * length + 0.06, length), true)
		var behind := curve.sample_baked(maxf(t * length - 0.06, 0.0), true)
		var dir := (ahead - behind).normalized()
		if side == Vector3.ZERO:
			side = dir.cross(Vector3.BACK if absf(dir.z) < 0.9 else Vector3.UP).normalized()
		side = (side - dir * side.dot(dir)).normalized()
		var up := dir.cross(side)
		var f := t * (radii.size() - 1)
		var k := mini(int(f), radii.size() - 2)
		var rad := lerpf(radii[k], radii[k + 1], f - k)
		for s in sides + 1:
			var ang := TAU * (s % sides) / sides
			var bump := 1.0 + 0.16 * sin(ang * 3.0 + t * length * 2.2) + 0.3 * noise.get_noise_2d(t * length * 2.0, ang * 0.7)
			var out := side * cos(ang) + up * sin(ang)
			st.set_color(Color(0.0, maxf(0.0, sin(ang * 3.0 + t * length * 2.2)) * 0.35, 0.0))
			if pace >= 0.0:
				st.set_uv(Vector2(at.x, at.y))
				st.set_uv2(Vector2(at.z, pace))
			st.add_vertex(at + out * rad * bump)
	for i in rows:
		for s in sides:
			var a := i * (sides + 1) + s
			var b := a + sides + 1
			for v: int in [a, b, a + 1, a + 1, b, b + 1]:
				st.add_index(v)
	st.generate_normals()
	return st.commit()


## A thick petal hinged at the origin: grows up +Y, bellies out to +Z and closes over
## at the tip. Rotating it by +x opens it. Its rim is a glowing seam.
static func petal(length: float, width: float, belly := 0.42, thick := 0.09, seed_val := 1) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed_val
	noise.frequency = 1.3
	var nu := 14
	var nv := 10
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pos := func(i: int, j: int, outer: bool) -> Vector3:
		var u := float(i) / nu
		var v := float(j) / nv * 2.0 - 1.0
		var half := width * 0.5 * (0.42 + 0.58 * sin(PI * minf(u * 0.95 + 0.08, 1.0))) * pow(1.0 - pow(u, 5.0), 0.7)
		var y := length * u
		var z := belly * sin(PI * (u * 0.93 + 0.04)) - belly * 0.35 * u * u
		var arch := half * 0.62 * (1.0 - v * v)
		var body := thick * sqrt(maxf(0.0, 1.0 - v * v * v * v)) * (1.0 - 0.6 * u)
		z += arch - half * 0.3 + (body if outer else -body)
		if outer:
			z += maxf(0.0, 1.0 - absf(v) * 5.0) * 0.045 * (1.0 - u)  # midrib
			z += noise.get_noise_2d(u * 3.0, v * 1.6) * 0.05 * (1.0 - absf(v))
		return Vector3(half * v, y, z)
	for outer: bool in [true, false]:
		for i in nu:
			for j in nv:
				var ids: Array[Vector2i] = [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)]
				var order: Array[int] = [0, 1, 2, 0, 2, 3]
				if not outer:
					order = [0, 2, 1, 0, 3, 2]
				for t in order:
					var c := ids[t]
					var v := absf(float(c.y) / nv * 2.0 - 1.0)
					var u := float(c.x) / nu
					var rim := smoothstep(0.72, 1.0, maxf(v, smoothstep(0.86, 1.0, u)))
					st.set_color(Color(maxf(rim, 0.0 if outer else 0.32 * (1.0 - u)), 0.4 if outer and v < 0.15 else 0.0, 0.0))
					st.add_vertex(pos.call(c.x, c.y, outer))
	st.generate_normals()
	return st.commit()


## A cut gem standing on its lower point, centred on the origin.
static func gem(rad: float, hgt: float, sides := 7) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var rows := [[-0.5, 0.0], [-0.1, 0.86], [0.12, 1.0], [0.34, 0.6], [0.5, 0.0]]
	for i in rows.size() - 1:
		for s in sides:
			var q: Array[Vector3] = []
			for k: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var a := TAU * (s + k.y + 0.5 * ((i + k.x) % 2)) / sides
				var r: float = rows[i + k.x][1] * rad
				q.append(Vector3(cos(a) * r, rows[i + k.x][0] * hgt, sin(a) * r))
			for t: int in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(q[t])
	st.generate_normals()
	return st.commit()


## Roots grown together across a way of `size`, old thick ones and thin young ones.
static func root_wall(parent: Node3D, size: Vector3, seed_val: int) -> void:
	var skin := bark({"moss": 0.7})
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var half := size * 0.5
	var trunks := maxi(6, int(size.x / 0.24))
	for i in trunks:
		var x := lerpf(-half.x, half.x, (i + 0.5) / trunks) * 0.92
		var z := half.z * (0.45 if i % 2 == 0 else 0.75) - (half.z * 0.7 if i % 3 == 1 else 0.0)
		var pts: Array[Vector3] = []
		var steps := maxi(4, int(size.y / 1.3))
		for k in steps + 1:
			pts.append(Vector3(clampf(x + rng.randf_range(-0.3, 0.3), -half.x * 0.9, half.x * 0.9),
				lerpf(-half.y - 0.15, half.y + 0.15, float(k) / steps), z + rng.randf_range(-0.2, 0.2)))
		var fat := rng.randf_range(0.20, 0.33)
		var radii: Array[float] = [fat * 1.35, fat, fat * 0.9, fat * 1.05, fat * 1.3]
		part(parent, tube(pts, radii, seed_val + i, 9, 0.2), skin)
	for i in int(size.y / 1.2):
		var y := -half.y + 0.7 + i * 1.15
		var front := half.z * 0.75
		var pts: Array[Vector3] = [Vector3(-half.x * 0.95, y, front), Vector3(-half.x * 0.3, y + 0.45, front + 0.42),
			Vector3(half.x * 0.4, y + 0.2, front + 0.36), Vector3(half.x * 0.95, y + 0.8, front - 0.1)]
		var radii: Array[float] = [0.05, 0.10, 0.09, 0.04]
		part(parent, tube(pts, radii, seed_val + 40 + i, 7, 0.16), skin)


## A vine curled into a ring, its end tucked over.
static func curl(radius: float, thick: float) -> ArrayMesh:
	var pts: Array[Vector3] = [Vector3(radius * 0.5, radius * 2.1, -0.25), Vector3(radius * 0.75, radius * 1.35, -0.05)]
	for i in 11:
		var a := 0.9 - i * 0.62
		pts.append(Vector3(cos(a), sin(a), 0.0) * radius * (1.0 - i * 0.012) + Vector3(0, 0, i * 0.012))
	var radii: Array[float] = [thick * 0.6, thick, thick * 1.1, thick, thick * 0.35]
	return tube(pts, radii, 5, 9, 0.05)


## A thin wreath in the XY plane that never quite closes.
static func wreath(radius: float, thick: float, seed_val := 3) -> ArrayMesh:
	var pts: Array[Vector3] = []
	for i in 19:
		var a := i * 0.365
		pts.append(Vector3(cos(a), sin(a), 0.10 * sin(a * 3.0)) * (radius * (1.0 + 0.05 * sin(a * 2.0 + seed_val) + i * 0.004)))
	var radii: Array[float] = [thick * 0.2, thick, thick * 0.8, thick, thick * 0.2]
	return tube(pts, radii, seed_val, 7, 0.07)


## A soft round glow that always faces the camera.
static func halo(parent: Node3D, pos: Vector3, size: float, color: Color) -> MeshInstance3D:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/soft_mote.gdshader")
	mat.set_shader_parameter("tint", color)
	mat.set_shader_parameter("core_sharpness", 3.0)
	mat.set_shader_parameter("halo_strength", 0.9)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	var m := part(parent, quad, mat, pos)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


## A round body: `profile` holds (radius, height) from bottom to top. `shades` (optional,
## one per profile point) becomes the vertex colour.
static func lathe(profile: Array[Vector2], sides := 14, shades: Array[Color] = [], flute := 0.0, folds := 0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in profile.size():
		for s in sides + 1:
			var a := TAU * (s % sides) / sides
			var r := profile[i].x * (1.0 + flute * cos(a * folds))
			st.set_color(shades[i] if shades.size() > i else Color.BLACK)
			st.add_vertex(Vector3(cos(a) * r, profile[i].y, sin(a) * r))
	for i in profile.size() - 1:
		for s in sides:
			var a := i * (sides + 1) + s
			var b := a + sides + 1
			for v: int in [a, b, a + 1, a + 1, b, b + 1]:
				st.add_index(v)
	st.generate_normals()
	return st.commit()


## A flat wing or fin: a fan from `root` around `rim`, shaded from `inner` to `outer`.
static func fan(root: Vector2, rim: Array[Vector2], inner: Color, outer: Color) -> ArrayMesh:
	var curve := Curve2D.new()
	for i in rim.size():
		var h := (rim[mini(i + 1, rim.size() - 1)] - rim[maxi(i - 1, 0)]) / 6.0
		curve.add_point(rim[i], -h, h)
	var pts := curve.tessellate(3, 6.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var a0 := root.lerp(a, 0.55)
		var b0 := root.lerp(b, 0.55)
		var mid := inner.lerp(outer, 0.35)
		for v: Array in [[root, inner], [a0, mid], [b0, mid], [a0, mid], [a, outer], [b, outer], [a0, mid], [b, outer], [b0, mid]]:
			st.set_normal(Vector3.BACK)
			st.set_color(v[1])
			st.add_vertex(Vector3(v[0].x, v[0].y, 0.0))
	return st.commit()


## Unlit, see-through and coloured by its vertices: wings, fins, jelly.
static func gauze() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

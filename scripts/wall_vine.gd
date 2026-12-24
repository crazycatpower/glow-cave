class_name WallVine
extends RefCounted
## 壁藤: the climber on every rock wall the slime can hold on to (never on slick crystal).
## Leaves lift and flowers open as it passes, so a wall says by itself "here you can climb".

const TALLEST := 5      # cells one plant can reach
const SHADER := preload("res://shaders/wall_vine.gdshader")

static var _kinds := {}
static var _mat: ShaderMaterial


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = SHADER
	return _mat


## A plant against the wall plane x = 0, the rock on -X, rooted at y = 0, `cells` tall.
static func mesh(cells: int, kind: int) -> ArrayMesh:
	var key := cells * 10 + kind
	if not _kinds.has(key):
		_kinds[key] = _grow(cells * CaveLevel.CELL, 501 + key * 17)
	return _kinds[key]


static func _grow(tall: float, seed_val: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var st := SurfaceTool.new()
	var green := SurfaceTool.new()  # apart: the stems come with an index, these without
	green.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stems := 2 if tall < 5.0 else 3
	for s in stems:
		var high := tall * (rng.randf_range(0.95, 1.02) if s == 0 else rng.randf_range(0.5, 0.92))
		var pts: Array[Vector3] = []
		var n := maxi(3, int(high / 0.55))
		var home := -0.10 - 0.20 * s
		var swing := rng.randf_range(0.0, TAU)
		for k in n + 1:
			var u := float(k) / n
			pts.append(Vector3(home + 0.13 * sin(u * high * 1.35 + swing) - 0.05 * sin(u * high * 3.1 + swing * 2.0), u * high - 0.12, 0.03 * sin(u * 9.0 + s)))
		var fat := 0.050 - 0.010 * s
		st.append_from(_tag(Sculpt.tube(pts, [fat, fat * 0.8, fat * 0.55, 0.008] as Array[float], seed_val + s, 5, 0.22)), 0, Transform3D())
		var y := rng.randf_range(0.15, 0.4)
		var side := 1.0
		while y < high - 0.1:
			var f := clampf((y + 0.12) / high, 0.0, 0.999) * n
			var at := pts[int(f)].lerp(pts[int(f) + 1], f - int(f))
			var young := 1.0 - 0.45 * y / high
			# Leaves in small sprays with bare stem between them, never a regular ladder.
			for k in rng.randi_range(1, 3):
				side = -side
				var turn := side * rng.randf_range(0.55, 1.25)
				if side > 0.0:
					turn *= 0.8  # out into the air, and up toward the light
				_leaf(green, at + Vector3(0.0, k * 0.05, 0.0), turn, rng.randf_range(0.20, 0.36) * young, rng)
			if rng.randf() < 0.34:
				_flower(green, at + Vector3(rng.randf_range(-0.10, 0.12), rng.randf_range(0.0, 0.12), 0.09), rng.randf_range(0.085, 0.135), rng)
			y += rng.randf_range(0.16, 0.30) if rng.randf() < 0.72 else rng.randf_range(0.5, 0.95)
	green.index()
	st.append_from(green.commit(), 0, Transform3D())
	return st.commit()


static func _tag(tube: ArrayMesh) -> ArrayMesh:
	var arr := tube.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var col := PackedColorArray()
	for p in v:
		uv.append(Vector2(p.x, p.y))
		uv2.append(Vector2(p.z, 0.0))
		col.append(Color(0.0, 0.0, 0.3))
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_COLOR] = col
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out


## A pointed leaf, folded along its middle. `turn` leans it away from straight up.
static func _leaf(st: SurfaceTool, at: Vector3, turn: float, size: float, rng: RandomNumberGenerator) -> void:
	var own := rng.randf()
	var b := Basis(Vector3.BACK, -turn) * Basis(Vector3.UP, rng.randf_range(-0.5, 0.5)) * Basis(Vector3.RIGHT, rng.randf_range(-0.1, 0.5))
	const OUTLINE: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.20, 0.24), Vector2(0.27, 0.46), Vector2(0.15, 0.74), Vector2(0.0, 1.0)]
	for half: float in [-1.0, 1.0]:
		var n := (b * Vector3(half * 0.55, 0.12, 0.82)).normalized()
		for i in 4:
			var p := OUTLINE[i]
			var q := OUTLINE[i + 1]
			var quad := [Vector3(0.0, p.y, 0.0), Vector3(half * p.x, p.y, -p.x * 0.5), Vector3(half * q.x, q.y, -q.x * 0.5), Vector3(0.0, q.y, 0.0)]
			for k: int in [0, 1, 2, 0, 2, 3]:
				var w: Vector3 = quad[k]
				_put(st, at, b * (w * size) + Vector3(0.0, 0.0, 0.03), n, Color(w.y, 0.5, own))


static func _flower(st: SurfaceTool, at: Vector3, size: float, rng: RandomNumberGenerator) -> void:
	var own := rng.randf()
	var first := rng.randf_range(0.0, TAU)
	for i in 5:
		var a := first + TAU * i / 5.0
		var out := Vector3(cos(a), sin(a), 0.0)
		var side := Vector3(-sin(a), cos(a), 0.0)
		var tip := out * size
		var mid := out * size * 0.62
		for tri: Array in [[Vector3.ZERO, mid - side * size * 0.30, mid + side * size * 0.30], [mid - side * size * 0.30, tip, mid + side * size * 0.30]]:
			for w: Vector3 in tri:
				_put(st, at, w, (Vector3.BACK + out * 0.4).normalized(), Color(clampf(w.length() / size, 0.0, 1.0), 1.0, own))


static func _put(st: SurfaceTool, pin: Vector3, arm: Vector3, n: Vector3, col: Color) -> void:
	st.set_color(col)
	st.set_normal(n)
	st.set_uv(Vector2(pin.x, pin.y))
	st.set_uv2(Vector2(pin.z, 0.0))
	st.add_vertex(pin + arm)


## Plants on the open rock walls of the map.
static func dress(cave: CaveLevel, seed_val: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	for side: int in [-1, 1]:
		for c in cave.cols():
			var r := cave.rows() - 1
			while r >= 0:
				var tall := 0
				while tall < TALLEST and _wall(cave, c, r - tall, side):
					tall += 1
				if tall < 2 or rng.randf() < 0.07:
					r -= maxi(tall, 1)
					continue
				var m := MeshInstance3D.new()
				m.mesh = mesh(tall, rng.randi() % 2)
				m.material_override = material()
				m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				m.position = Vector3(cave.cell_center(c, r).x + side * CaveLevel.CELL * 0.5, CaveLevel.Y_TOP - (r + 1) * CaveLevel.CELL, CaveLevel.ROCK_DEPTH * 0.5 + 0.03)
				m.scale = Vector3(side, 1.0, 1.0)
				cave.add_child(m)
				r -= tall


static func _wall(cave: CaveLevel, c: int, r: int, side: int) -> bool:
	return cave.ch(c, r) == "#" and cave.is_air(c + side, r) and c + side >= 0 and c + side < cave.cols() and r >= 0

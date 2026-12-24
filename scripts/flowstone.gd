class_name Flowstone
extends RefCounted
## The body of the slick "=" walls: flowstone, poured down in smooth folds and always wet.
## Where ivy grows one can climb; where water runs, one slides.
##
## The surface never leaves the box of the collision: folds are cut inward, and close to the
## path (z = 0) they are almost flat. It is shaped in world space, so neighbouring pieces run
## on into each other. COLOR: r crown of the fold (0 = crease), g one number per fold,
## b lip of a tier, a nearness to the air. UV: metres along the outline, world height.
## UV2.x: metres below the open top (99 where rock covers it): the last pour ran down from there.

const STEP_X := 0.17
const STEP_Y := 0.30
const ROUND := 0.75
const CORNER := 0.42


static func _hash(n: float) -> float:
	return fposmod(sin(n * 12.9898) * 43758.5453, 1.0)


## x: crown of the fold, y: its own number, z: lip of the tier, w: how deep the surface lies (0..1).
static func fold(c: float, y: float) -> Vector4:
	var u := c * 0.72 + 0.55 * sin(c * 0.37 + 1.3) + 0.22 * sin(c * 0.91 + 2.0) + 0.10 * sin(y * 0.5 + c * 0.6) + 0.05 * sin(y * 1.3 + c)
	var lane := floorf(u)
	var own := _hash(lane + 3.0)
	var crown := pow(maxf(sin(PI * (u - lane)), 0.0), 0.62)
	var t := y * (0.22 + 0.16 * own) + own * 7.0 + 0.10 * sin(c * 1.7)
	var fr := t - floorf(t)
	var lip := pow(1.0 - fr, 1.6) * smoothstep(0.0, 0.12, fr)
	return Vector4(crown, own, lip, 1.0 - clampf(crown * (0.82 - 0.34 * own) + 0.24 * lip * crown, 0.0, 1.0))


## `open` and `held` (rock grips it there): left, right, top, bottom. `gaps`: clear cells under
## each column, the first of which starts at local `first_x`.
static func build(at: Vector3, sz: Vector3, open: Array, held: Array, gaps: Array, first_x: float, cell: float) -> ArrayMesh:
	var h := sz * 0.5
	var st := {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "uv": PackedVector2Array(), "uv2": PackedVector2Array(), "top": 99.0 if not open[2] else h.y, "i": PackedInt32Array()}
	# The outline seen from above, from the back on the left round the front to the back on the right.
	var ring: Array = []  # [x, z, normal x, normal z, metres along]
	var arc := ROUND * PI * 0.5
	var flank := h.z * 2.0 - ROUND
	for i in range(8, -1, -1):
		var d := flank * i / 8.0
		ring.append([-h.x, h.z - ROUND - d, -1.0, 0.0, at.x - h.x + ROUND - arc - d])
	for i in range(1, 5):
		var a := PI * 0.5 * i / 5.0
		ring.append([-h.x + ROUND - ROUND * cos(a), h.z - ROUND + ROUND * sin(a), -cos(a), sin(a), at.x - h.x + ROUND - arc + ROUND * a])
	var wide := sz.x - ROUND * 2.0
	var nx := maxi(2, int(ceilf(wide / STEP_X)))
	for i in nx + 1:
		var x := -h.x + ROUND + wide * i / nx
		ring.append([x, h.z, 0.0, 1.0, at.x + x])
	for i in range(4, 0, -1):
		var a := PI * 0.5 * i / 5.0
		ring.append([h.x - ROUND + ROUND * cos(a), h.z - ROUND + ROUND * sin(a), cos(a), sin(a), at.x + h.x - ROUND + arc - ROUND * a])
	for i in 9:
		var d := flank * i / 8.0
		ring.append([h.x, h.z - ROUND - d, 1.0, 0.0, at.x + h.x - ROUND + arc + d])

	var low := -h.y - (0.55 if held[3] else 0.0)
	var top := h.y + (0.55 if held[2] else 0.0)
	var levels: Array[float] = []
	var count := maxi(3, int(ceilf((top - low) / STEP_Y)))
	for j in count + 1:
		levels.append(lerpf(low, top, float(j) / count))
	for near: float in [0.02, 0.06, 0.13, 0.22, 0.32]:  # closer together where it curves over
		if open[2]: levels.append(top - near)
		if open[3]: levels.append(low + near)
	levels.sort()
	var grid: Array = []
	var tint: Array = []
	for y in levels:
		var line := PackedVector3Array()
		var tone := PackedColorArray()
		for r: Array in ring:
			var f := fold(r[4], at.y + y)
			var front := smoothstep(0.9, 2.3, r[1])
			var d := f.w * lerpf(0.05, 0.62, front)
			var yy := y
			if open[2]:  # a soft lip where it pours over
				var k := clampf(1.0 - (h.y - y) / 0.55, 0.0, 1.0)
				d += 0.42 * front * (1.0 - sqrt(1.0 - k * k * 0.92))
			if open[3]:  # drawn in underneath, the hem hanging in scallops
				var k := clampf(1.0 - (y + h.y) / 0.6, 0.0, 1.0)
				d += 0.50 * front * (1.0 - sqrt(1.0 - k * k * 0.92))
				yy += k * 0.24 * front * (1.0 - f.x)
			# Where rock grips it, it dives under the face of the rock.
			var dive := 0.0
			if held[0]: dive = maxf(dive, smoothstep(0.8, 0.0, r[0] + h.x - 0.35 * f.y))
			if held[1]: dive = maxf(dive, smoothstep(0.8, 0.0, h.x - r[0] - 0.35 * f.y))
			if held[2]: dive = maxf(dive, smoothstep(0.9, 0.0, top - y - 0.35 * f.y))
			if held[3]: dive = maxf(dive, smoothstep(0.55, 0.0, y - low - 0.25 * f.y))
			d += dive * 1.3 * front
			if held[3]:  # spreading where it runs out over the floor
				d -= 0.30 * front * (0.4 + 0.6 * f.x) * exp(-maxf(y + h.y - 0.35, 0.0) * 1.6) * (1.0 - dive)
			if open[2]:  # between two folds it starts to run a little lower
				yy -= 0.40 * front * (1.0 - f.x) * pow(clampf(1.0 - (h.y - y) / 0.5, 0.0, 1.0), 2.0)
			# Water leaves no sharp corners.
			var round_off := 0.0
			for end in 2:
				var edge := (h.y - y) if end == 0 else (y + h.y)
				if open[2 + end] and edge < CORNER:
					round_off = maxf(round_off, CORNER - sqrt(maxf(CORNER * CORNER - (CORNER - edge) * (CORNER - edge), 0.0)))
			var px: float = r[0] - r[2] * d
			if open[0]: px = maxf(px, -h.x + round_off)
			if open[1]: px = minf(px, h.x - round_off)
			line.append(Vector3(px, yy, r[1] - r[3] * d))
			tone.append(Color(f.x, f.y, f.z, _near(h, open, r[0], y)))
		grid.append(line)
		tint.append(tone)
	_sheet(st, grid, tint, ring.map(func(r: Array) -> float: return r[4]), at.y, false)

	# Caps: level on the path, running over into the lip in front.
	for end in 2:
		if not open[2 + end]:
			continue
		var y := h.y if end == 0 else -h.y
		var line_a: PackedVector3Array = grid[-1] if end == 0 else grid[0]
		var tone_a: PackedColorArray = tint[-1] if end == 0 else tint[0]
		var cap: Array = []
		var shade: Array = []
		var n := line_a.size()
		for j in 5:
			var k: float = [0.0, 0.12, 0.35, 0.65, 1.0][j]
			var line := PackedVector3Array()
			var tone := PackedColorArray()
			for i in range(13, n - 13 + 1) if n > 28 else range(n):
				var p := line_a[i]
				line.append(Vector3(p.x, lerpf(p.y, y, smoothstep(0.0, 0.35, k)), lerpf(p.z, -h.z, k)))
				tone.append(Color(lerpf(tone_a[i].r, 0.7, minf(k * 3.0, 1.0)), tone_a[i].g, 0.0, tone_a[i].a))
			cap.append(line)
			shade.append(tone)
		_sheet(st, cap, shade, [], at.y, end == 1)

	st.top = 99.0
	if open[3]:
		_curtain(st, at, h, gaps, first_x, cell)

	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = st.v
	out[Mesh.ARRAY_NORMAL] = st.n
	out[Mesh.ARRAY_COLOR] = st.c
	out[Mesh.ARRAY_TEX_UV] = st.uv
	out[Mesh.ARRAY_TEX_UV2] = st.uv2
	out[Mesh.ARRAY_INDEX] = st.i
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	return mesh


## Draperies hanging from the underside, behind the path: every fold runs out into a drop.
static func _curtain(st: Dictionary, at: Vector3, h: Vector3, gaps: Array, first_x: float, cell: float) -> void:
	for sheet in 2:
		var z := -1.25 - sheet * 1.1
		var from := -h.x + 0.25
		var to := h.x - 0.25
		var n := maxi(2, int((to - from) / 0.13))
		var grid: Array = []
		var tint: Array = []
		var along: Array = []
		for j in 8:
			grid.append(PackedVector3Array())
			tint.append(PackedColorArray())
		for i in n + 1:
			var x := lerpf(from, to, float(i) / n)
			var c := at.x + x + sheet * 41.0
			along.append(c)
			var f := fold(c * 1.35, at.y - h.y)
			var gap: int = gaps[clampi(int(floorf((x - first_x) / cell)), 0, gaps.size() - 1)]
			var ends := smoothstep(0.0, 0.7, minf(x - from, to - x))
			var long := 0.04 + minf(1.9, gap * 0.45) * pow(f.y, 1.2) * pow(f.x, 2.2) * ends
			for j in 8:
				var k := j / 7.0
				var zz := z + 0.30 * sin(c * 1.9 + sheet) * (1.0 - 0.5 * k) + 0.22 * f.x
				grid[j].append(Vector3(x, -h.y + 0.25 - (long + 0.25) * k, zz))
				tint[j].append(Color(f.x, f.y, k * 0.6, 0.55 + 0.45 * k))
		_sheet(st, grid, tint, along, at.y, true)


static func _near(h: Vector3, open: Array, x: float, y: float) -> float:
	var d := 9.0
	if open[0]: d = minf(d, x + h.x)
	if open[1]: d = minf(d, h.x - x)
	if open[2]: d = minf(d, h.y - y)
	if open[3]: d = minf(d, y + h.y)
	return exp(-maxf(d, 0.0) * 0.55)


## Adds a grid of points as a smooth surface.
static func _sheet(st: Dictionary, grid: Array, tint: Array, along: Array, world_y: float, flip: bool) -> void:
	var base: int = st.v.size()
	var nj := grid.size()
	var ni: int = grid[0].size()
	for j in nj:
		for i in ni:
			var p: Vector3 = grid[j][i]
			var du: Vector3 = grid[j][mini(i + 1, ni - 1)] - grid[j][maxi(i - 1, 0)]
			var dv: Vector3 = grid[mini(j + 1, nj - 1)][i] - grid[maxi(j - 1, 0)][i]
			var nrm := du.cross(dv)
			nrm = nrm.normalized() if nrm.length_squared() > 1e-10 else Vector3.BACK
			st.v.append(p)
			st.n.append(-nrm if flip else nrm)
			st.c.append(tint[j][i])
			st.uv.append(Vector2(along[i] if along.size() == ni else p.x, world_y + p.y))
			st.uv2.append(Vector2(99.0 if st.top > 90.0 else maxf(st.top - p.y, 0.0), 0.0))
	for j in nj - 1:
		for i in ni - 1:
			var a := base + j * ni + i
			for v: int in [a, a + ni, a + 1, a + 1, a + ni, a + ni + 1]:
				st.i.append(v)

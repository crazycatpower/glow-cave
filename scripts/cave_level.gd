class_name CaveLevel
extends Node3D
## Builds the whole cave from the ASCII map in levels/cave_map.txt
## (one character = one 2 x 2 m cell; see tools/gen_cave_map.py for the legend).
##
## - Rock: merged into rectangles, each drawn as a sculpted CaveRock (visual only).
## - Collision: one seamless outline traced around all rock and rounded at the
##   corners, so the slime can crawl over floors, walls and ceilings without
##   snagging on seams. Slick crystal rock ("=") gets its own body in group "slick".
## - Slopes ("/" and "\"): half-rock cells cut along the diagonal (45 degrees). The
##   rock half follows the neighbours: rock below makes a floor ramp, rock above a
##   ceiling slope. Their faces get their own body in group "slope", where the
##   elastic and hardened slime roll downhill.
## - Markers become props (springs, orbs, relics, gates, ...), snapped to the
##   floor or ceiling next to them.
## Named "Terrain" in main.tscn so CaveBackdrop's foreground framing finds the rocks.

const CaveRockScript := preload("res://scripts/cave_rock.gd")
const SLICK_SHADER := preload("res://shaders/slick_crystal.gdshader")
const MOTE_SHADER := preload("res://shaders/soft_mote.gdshader")
const MIST_SHADER := preload("res://shaders/cave_mist.gdshader")
const CELL := 2.0
const X0 := -124.0
const Y_TOP := 100.0
const ROCK_DEPTH := 6.0
const COLLISION_HALF_Z := 1.8

@export_file("*.txt") var map_path := "res://levels/cave_map.txt"
@export var props_path := NodePath("../Props")
@export var player_path := NodePath("../Player")

var _rows: PackedStringArray = []
var _w := 0
var _h := 0
var _props: Node3D


func _ready() -> void:
	add_to_group("cave_level")
	var f := FileAccess.open(map_path, FileAccess.READ)
	if f == null:
		push_error("CaveLevel: cannot open %s" % map_path)
		return
	for line in f.get_as_text().split("\n"):
		var l := line.strip_edges(false, true)
		if l.length() > 0:
			_rows.append(l)
	_h = _rows.size()
	for l in _rows:
		_w = maxi(_w, l.length())

	_props = get_node_or_null(props_path) as Node3D
	if _props == null:
		_props = Node3D.new()
		_props.name = "Props"
		get_parent().add_child.call_deferred(_props)
	_map_mass()
	_build_rocks("#")
	_build_rocks("=")
	_build_slopes()
	_build_collision()
	_build_props()
	_decorate()
	if map_path == "res://levels/cave_map.txt":
		_build_wayposts()
		_guide_lights([Vector2i(53,36),Vector2i(53,30),Vector2i(53,26)], Color("ffc858"))
		_guide_lights([Vector2i(35,32),Vector2i(32,31),Vector2i(28,31)], Color("68ffea"))
		_guide_lights([Vector2i(85,36),Vector2i(87,32),Vector2i(91,29)], Color("ffa0da"))
		_guide_lights([Vector2i(64,45),Vector2i(64,51),Vector2i(64,56)], Color("ffdf92"))
	_configure_distance_fades.call_deferred()


func light_return(id: String, color: Color) -> void:
	# These streams run from each shrine through its own sluice to the spring.
	match id:
		"elastic":
			_guide_lights([Vector2i(12,45),Vector2i(26,43),Vector2i(36,45),Vector2i(43,44),Vector2i(53,45),Vector2i(62,45)],color,true)
		"ceiling":
			_guide_lights([Vector2i(114,38),Vector2i(116,41),Vector2i(115,45),Vector2i(109,44),Vector2i(101,45),Vector2i(89,43),Vector2i(75,45),Vector2i(66,45)],color,true)
		"assimilate":
			_guide_lights([Vector2i(71,11),Vector2i(75,12),Vector2i(75,27),Vector2i(68,28),Vector2i(65,32),Vector2i(64,37)],color,true)


func _guide_lights(cells: Array[Vector2i], color: Color, flowing := false) -> void:
	# A drift of motes on slow air, not a ruled line: the path bends round its corners, swells
	# up and down as it goes, and the smaller lights stray from it.
	var path := Curve3D.new()
	for i in cells.size():
		var here := cell_center(cells[i].x, cells[i].y)
		var before := cell_center(cells[maxi(i - 1, 0)].x, cells[maxi(i - 1, 0)].y)
		var after := cell_center(cells[mini(i + 1, cells.size() - 1)].x, cells[mini(i + 1, cells.size() - 1)].y)
		var lean := (after - before).normalized() * minf(here.distance_to(before), here.distance_to(after)) * 0.36
		path.add_point(here + Vector3(0, 0, -1.0), -lean, lean)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5 + cells[0].x * 31 + cells[0].y
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE * 0.64
	var trail := MultiMesh.new()
	trail.transform_format = MultiMesh.TRANSFORM_3D
	trail.use_colors = true
	trail.use_custom_data = flowing
	trail.mesh = mesh
	var long := path.get_baked_length()
	trail.instance_count = ceili(long / 0.36)
	for i in trail.instance_count:
		var at := clampf((i + rng.randf_range(-0.45, 0.45)) * 0.36, 0.0, long)
		var point := path.sample_baked(at)
		var ahead := (path.sample_baked(minf(at + 0.3, long)) - path.sample_baked(maxf(at - 0.3, 0.0))).normalized()
		var across := Vector3(-ahead.y, ahead.x, 0.0)
		var ends := smoothstep(0.0, 3.0, at) * smoothstep(0.0, 3.0, long - at)
		point += across * ends * (0.52 * sin(at * 0.42) + 0.24 * sin(at * 0.97 + 1.3))
		var big := i % 9 == 0
		var stray := 0.05 if big else rng.randf() * rng.randf() * 0.62
		point += across * stray * (1.0 if rng.randf() < 0.5 else -1.0)
		point.z += rng.randf_range(-0.6, 0.3)
		var scale_factor := rng.randf_range(0.80, 1.0) if big else rng.randf_range(0.18, 0.46)
		if flowing:
			scale_factor *= 1.25
		trail.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * scale_factor), point))
		trail.set_instance_color(i, Color.WHITE)
		if flowing:
			trail.set_instance_custom_data(i, Color(fposmod(at / 0.72, 18.0) / 18.0, 0, 0))
	var mat := ShaderMaterial.new()
	mat.shader = MOTE_SHADER
	mat.set_shader_parameter("tint", color)
	mat.set_shader_parameter("flowing", flowing)
	mat.set_shader_parameter("drift", 0.16)
	if flowing:
		mat.set_shader_parameter("lean", 0.0)
	var swarm := MultiMeshInstance3D.new()
	swarm.multimesh = trail
	swarm.material_override = mat
	swarm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(swarm)


# ------------------------------------------------------------------ grid

func ch(c: int, r: int) -> String:
	if c < 0 or r < 0 or r >= _h or c >= _rows[r].length():
		return "#"
	return _rows[r][c]


func cols() -> int:
	return _w


func rows() -> int:
	return _h


func solid(c: int, r: int) -> bool:
	var k := ch(c, r)
	return k == "#" or k == "="


func is_slope(c: int, r: int) -> bool:
	var k := ch(c, r)
	return k == "/" or k == "\\"


## Which corner of cell (c, r) is cut away: -2 = no rock, -1 = whole cell is rock,
## 0..3 = the open corner of a slope (0 top-left, 1 top-right, 2 bottom-right,
## 3 bottom-left). "/" is a floor ramp (rock lower-right) unless the rock sits
## above / to the left of it; "\" likewise with rock lower-left / upper-right.
func cut_corner(c: int, r: int) -> int:
	var k := ch(c, r)
	if k == "#" or k == "=":
		return -1
	if k == "/":
		var floor_score := int(solid(c, r + 1)) + int(solid(c + 1, r))
		var ceil_score := int(solid(c, r - 1)) + int(solid(c - 1, r))
		return 2 if ceil_score > floor_score else 0
	if k == "\\":
		var floor_score := int(solid(c, r + 1)) + int(solid(c - 1, r))
		var ceil_score := int(solid(c, r - 1)) + int(solid(c + 1, r))
		return 3 if ceil_score > floor_score else 1
	return -2


## Is side `side` (0 top, 1 right, 2 bottom, 3 left) of cell (c, r) rock along its whole length?
func side_full(c: int, r: int, side: int) -> bool:
	var cut := cut_corner(c, r)
	if cut == -2:
		return false
	if cut == -1:
		return true
	return side != cut and (side + 1) % 4 != cut


func cell_center(c: int, r: int) -> Vector3:
	return Vector3(X0 + (c + 0.5) * CELL, Y_TOP - (r + 0.5) * CELL, 0.0)


## World height of the floor under cell (c, r) (top of the first rock below; the
## middle of the ramp when that is a slope).
func floor_y(c: int, r: int) -> float:
	var rr := r
	while rr < _h and not solid(c, rr + 1) and not is_slope(c, rr + 1):
		rr += 1
	if is_slope(c, rr + 1):
		return Y_TOP - (rr + 1.5) * CELL
	return Y_TOP - (rr + 1) * CELL


func ceiling_y(c: int, r: int) -> float:
	var rr := r
	while rr > 0 and not solid(c, rr - 1) and not is_slope(c, rr - 1):
		rr -= 1
	if is_slope(c, rr - 1):
		return Y_TOP - (rr - 0.5) * CELL
	return Y_TOP - rr * CELL


# ------------------------------------------------------------------ rock visuals

## Tells the rock shader how far every spot of rock is from open cave, so big masses
## sink into darkness and only their edges carry detail.
func _map_mass() -> void:
	const FINE := 3
	var w := _w * FINE
	var h := _h * FINE
	var d := PackedFloat32Array()
	d.resize(w * h)
	for y in h:
		for x in w:
			d[y * w + x] = 99.0 if solid(floori(x / float(FINE)), floori(y / float(FINE))) else 0.0
	var step := CELL / FINE
	for back in [false, true]:  # two sweeps of a chamfer distance transform
		var s := -1 if back else 1
		for yy in h:
			var y := h - 1 - yy if back else yy
			for xx in w:
				var x := w - 1 - xx if back else xx
				var best := d[y * w + x]
				if best == 0.0:
					continue
				for o: Vector2i in [Vector2i(-s, 0), Vector2i(0, -s), Vector2i(-s, -s), Vector2i(s, -s)]:
					var q := Vector2i(x, y) + o
					if q.x >= 0 and q.y >= 0 and q.x < w and q.y < h:
						best = minf(best, d[q.y * w + q.x] + step * (1.0 if o.x == 0 or o.y == 0 else 1.414))
				d[y * w + x] = best
	var img := Image.create(w, h, false, Image.FORMAT_RF)
	for y in h:
		for x in w:
			img.set_pixel(x, y, Color(minf(d[y * w + x], 12.0), 0.0, 0.0))
	ROCK_MAT.set_shader_parameter("mass_map", ImageTexture.create_from_image(img))
	ROCK_MAT.set_shader_parameter("mass_rect", Vector4(X0, Y_TOP, _w * CELL, _h * CELL))


func _build_rocks(kind: String) -> void:
	var used := PackedByteArray()
	used.resize(_w * _h)
	var n := 0
	for r in _h:
		for c in _w:
			if ch(c, r) != kind or used[r * _w + c]:
				continue
			var cw := 1
			while c + cw < _w and ch(c + cw, r) == kind and not used[r * _w + c + cw]:
				cw += 1
			var rh := 1
			while r + rh < _h:
				var ok := true
				for k in cw:
					if ch(c + k, r + rh) != kind or used[(r + rh) * _w + c + k]:
						ok = false
						break
				if not ok:
					break
				rh += 1
			for rr in rh:
				for k in cw:
					used[(r + rr) * _w + c + k] = 1
			_add_rock_rect(kind, c, r, cw, rh, n)
			n += 1


func _side_open(c0: int, c1: int, r0: int, r1: int) -> bool:
	for r in range(r0, r1 + 1):
		for c in range(c0, c1 + 1):
			if not solid(c, r):
				return true
	return false


func _same_neighbor(kind: String, c0: int, c1: int, r0: int, r1: int) -> bool:
	for r in range(r0, r1 + 1):
		for c in range(c0, c1 + 1):
			if ch(c, r) != kind:
				return false
	return true


func _add_rock_rect(kind: String, c: int, r: int, cw: int, rh: int, idx: int) -> void:
	var x0 := X0 + c * CELL
	var x1 := x0 + cw * CELL
	var y1 := Y_TOP - r * CELL
	var y0 := y1 - rh * CELL
	# Grow deeply into same-material rock (hiding seams), and gently into '#' <-> '='
	# boundaries so dark stone never slices jaggedly across the front of slick crystal!
	var grow := 1.0
	if not _side_open(c - 1, c - 1, r, r + rh - 1):
		x0 -= grow if _same_neighbor(kind, c - 1, c - 1, r, r + rh - 1) else (0.35 if kind == "=" else 0.15)
	if not _side_open(c + cw, c + cw, r, r + rh - 1):
		x1 += grow if _same_neighbor(kind, c + cw, c + cw, r, r + rh - 1) else (0.35 if kind == "=" else 0.15)
	var open_top := _side_open(c, c + cw - 1, r - 1, r - 1)
	var open_bottom := _side_open(c, c + cw - 1, r + rh, r + rh)
	if not open_top:
		y1 += grow if _same_neighbor(kind, c, c + cw - 1, r - 1, r - 1) else (0.35 if kind == "=" else 0.15)
	if not open_bottom:
		y0 -= grow if _same_neighbor(kind, c, c + cw - 1, r + rh, r + rh) else (0.35 if kind == "=" else 0.15)
	var depth := ROCK_DEPTH + (0.08 if kind == "=" else 0.0)
	var sz := Vector3(x1 - x0, y1 - y0, depth)
	var pos := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, 0.0)

	if kind == "=":
		var m := MeshInstance3D.new()
		var open := [_side_open(c - 1, c - 1, r, r + rh - 1), _side_open(c + cw, c + cw, r, r + rh - 1), open_top, open_bottom]
		var held := [not open[0] and not _same_neighbor(kind, c - 1, c - 1, r, r + rh - 1),
			not open[1] and not _same_neighbor(kind, c + cw, c + cw, r, r + rh - 1),
			not open[2] and not _same_neighbor(kind, c, c + cw - 1, r - 1, r - 1),
			not open[3] and not _same_neighbor(kind, c, c + cw - 1, r + rh, r + rh)]
		m.mesh = Flowstone.build(pos, sz, open, held,
			range(cw).map(func(k: int) -> int: return _air_below(c + k, r + rh, 1)), X0 + c * CELL - pos.x, CELL)
		m.material_override = _slick_material()
		m.position = pos
		add_child(m)
		return

	var rock := CaveRockScript.new()
	rock.collide = false
	rock.size = sz
	rock.position = pos
	rock.rock_seed = 1000 + idx * 7
	rock.moss = open_top and sz.x >= 2.0
	rock.hanging_roots = clampi(int(cw / 2), 0, 6) if open_bottom else 0
	add_child(rock)


var _slick_mat: ShaderMaterial


## Slick crystal rock: dark, glassy, refractive mineral slab with internal Voronoi veins,
## reading cleanly as "slippery crystal wall" without harsh flat-triangle flashes.
func _slick_material() -> ShaderMaterial:
	if _slick_mat == null:
		_slick_mat = ShaderMaterial.new()
		_slick_mat.shader = SLICK_SHADER
		_look_through.call_deferred()
	return _slick_mat


func _look_through() -> void:
	var view := get_tree().get_first_node_in_group("cave_backdrop") if is_inside_tree() else null
	if view:
		view.lend(_slick_mat)


## Smallest clear height (in cells) under a row segment.
func _air_below(c: int, r: int, cw: int) -> int:
	var best := 999
	for k in cw:
		var d := 0
		while r + d < _h and not solid(c + k, r + d):
			d += 1
		best = mini(best, d)
	return best


# ------------------------------------------------------------------ slope visuals

const ROCK_MAT := preload("res://materials/rock_material.tres")
const SIDE_STEP: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
const CORNER: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]


func _build_slopes() -> void:
	var n := 0
	var done := {}
	for r in _h:
		for c in _w:
			var cut := cut_corner(c, r)
			if cut >= 0 and not done.has(Vector2i(c, r)):
				# A flight of slope cells held by rock on its inner side is one long ramp.
				var run := _slope_run(c, r, cut)
				if _ramp_held(run, cut):
					for at in run:
						done[at] = true
					_add_ramp(run, cut)
					continue
				_add_slope_rock(c, r, cut, n)
				n += 1


## Does the cell across side `side` of (c, r) present a full rock face to it?
func _neighbor_full(c: int, r: int, side: int) -> bool:
	var nb := Vector2i(c, r) + SIDE_STEP[side]
	return side_full(nb.x, nb.y, (side + 2) % 4)


## All slope cells of one diagonal through (c, r), from the foot (canonically) to the crest.
func _slope_run(c: int, r: int, cut: int) -> Array[Vector2i]:
	var up := Vector2i(-1 if cut == 1 or cut == 2 else 1, 1 if cut == 2 or cut == 3 else -1)
	var at := Vector2i(c, r)
	while cut_corner(at.x - up.x, at.y - up.y) == cut:
		at -= up
	var run: Array[Vector2i] = []
	while cut_corner(at.x, at.y) == cut:
		run.append(at)
		at += up
	return run


func _ramp_held(run: Array[Vector2i], cut: int) -> bool:
	for at in run:
		if not _neighbor_full(at.x, at.y, 3 if cut == 1 or cut == 2 else 1) or not _neighbor_full(at.x, at.y, 0 if cut == 2 or cut == 3 else 2):
			return false
	return true


## One ramp in one piece. Canonically it climbs to the right along y = x; its skin runs from
## the back over the path and round the front edge, and then sinks behind the face of the rock
## that holds it, so no edge of it is ever seen.
func _add_ramp(run: Array[Vector2i], cut: int) -> void:
	var flip_x := cut == 1 or cut == 2
	var flip_y := cut == 2 or cut == 3
	var long := run.size() * CELL
	var foot := Vector2(X0 + (run[0].x + (1 if flip_x else 0)) * CELL, Y_TOP - (run[0].y + (0 if flip_y else 1)) * CELL)
	var way := Vector3(-1.0 if flip_x else 1.0, -1.0 if flip_y else 1.0, 1.0)
	var noise := FastNoiseLite.new()
	noise.seed = 7000
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.22
	noise.fractal_octaves = 3
	var hd := ROCK_DEPTH * 0.5
	var rad := 0.6
	var knee := 0.5
	# Across: how far in under the surface, z, and the way the skin faces there.
	var across: Array = []
	for k in 9:
		across.append([lerpf(3.0, rad, k / 8.0), hd + 0.22, 0.0])
	for k in range(1, 6):
		var a := PI * 0.5 * k / 6.0
		across.append([rad * (1.0 - sin(a)), hd + 0.22 - rad * (1.0 - cos(a)), a / (PI * 0.5)])
	for k in 13:
		across.append([0.0, lerpf(hd + 0.22 - rad, -hd, k / 12.0), 1.0])
	var inward := Vector3(0.7071, -0.7071, 0.0)
	# At a free corner there is no ground to run out over: the skin goes on round the corner and
	# down the side of the rock below.
	var free := not solid(run[0].x - int(way.x), run[0].y + int(way.y))
	var from := -1.5 if free else -1.2
	var n_long := int((long + 1.2 - from) / 0.30)
	var verts := PackedVector3Array()
	for i in n_long + 1:
		var x := lerpf(from, long + 1.2, float(i) / n_long)
		var y := maxf(x, -0.10)
		if x > long + knee:
			y = long
		elif x > long - knee:
			y = long - pow(long + knee - x, 2.0) / (4.0 * knee)
		y -= 0.10 * smoothstep(long + 0.2, long + 0.9, x)
		var ends := maxf(smoothstep(-0.7, -1.4, x) if free else smoothstep(0.1, -0.9, x), smoothstep(long + 0.2, long + 1.1, x))
		var along := x
		if free and x < knee:
			inward = Vector3(1.0, 0.0, 0.0).slerp(Vector3(0.7071, -0.7071, 0.0), smoothstep(-knee, knee, x))
			y = x
			along = -0.05 + 0.14 * smoothstep(-0.7, -1.4, x)
			if x > -knee:  # round the corner
				along = lerpf(-0.05, knee, pow((x + knee) / (2.0 * knee), 2.0))
		else:
			inward = Vector3(0.7071, -0.7071, 0.0)
		for a: Array in across:
			var p: Vector3 = Vector3(along, y, a[1]) + inward * float(a[0])
			var w := Vector3(foot.x + p.x * way.x, foot.y + p.y * way.y, p.z)
			var off := smoothstep(1.0, 2.2, absf(p.z))
			var rough := noise.get_noise_3d(w.x, w.y, w.z) * 0.75 + noise.get_noise_3d(w.x * 2.7 + 41.0, w.y * 2.7, w.z * 2.7) * 0.25
			var faces: Vector3 = (Vector3(0, 0, 1) * (1.0 - float(a[2])) - inward * float(a[2])).normalized()
			p += faces * rough * lerpf(0.014, 0.62, off)
			if a[2] > 0.5:  # in front of the path the edge only ever crumbles down
				p += inward * off * absf(noise.get_noise_2d(w.x * 1.7, w.y * 1.7)) * 0.55
			# Under the rock at both ends and further in, along a ragged line.
			var sink := clampf(ends + smoothstep(1.5, 2.6, a[0] + rough * 1.6), 0.0, 1.0)
			p.z -= sink * 1.5 * smoothstep(0.8, 2.4, p.z)
			verts.append(p * way)
	var ni := across.size()
	var normals := PackedVector3Array()
	var index := PackedInt32Array()
	var turned := -1.0 if flip_x != flip_y else 1.0
	for i in n_long + 1:
		for j in ni:
			var du := verts[mini(i + 1, n_long) * ni + j] - verts[maxi(i - 1, 0) * ni + j]
			var dv := verts[i * ni + mini(j + 1, ni - 1)] - verts[i * ni + maxi(j - 1, 0)]
			normals.append((du.cross(dv) * turned).normalized())
			if i < n_long and j < ni - 1:
				var v := i * ni + j
				for t: Array in [[v, v + ni, v + 1], [v + 1, v + ni, v + ni + 1]]:
					index.append_array(PackedInt32Array(t if turned < 0.0 else [t[0], t[2], t[1]]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.name = "Ramp_%d_%d" % [run[0].x, run[0].y]
	mi.mesh = mesh
	mi.material_override = ROCK_MAT
	mi.position = Vector3(foot.x, foot.y, 0.0)
	add_child(mi)


## A sculpted rock wedge for one slope cell. Built as the canonical floor ramp "/"
## (rock in the lower-right half, surface y = x) and then mirrored into place. It
## reaches a little into the rock beside and under it so the rounded corners of
## the neighbouring slabs don't show a seam.
func _add_slope_rock(c: int, r: int, cut: int, idx: int) -> void:
	var flip_x := cut == 1 or cut == 2
	var flip_y := cut == 2 or cut == 3
	# The canonical ramp's right and bottom faces, as real sides of the cell.
	var side_r := 3 if flip_x else 1
	var side_b := 0 if flip_y else 2
	# Reach halfway into solid neighbours, so two ramps around one rock cell ("/#\")
	# meet in its middle.
	var pad_r := 1.05 if _neighbor_full(c, r, side_r) else 0.0
	var pad_b := 1.05 if _neighbor_full(c, r, side_b) else 0.1
	var w := CELL + pad_r
	var hgt := CELL + pad_b
	var rad := 0.55

	var box := BoxMesh.new()
	box.size = Vector3(w, hgt, ROCK_DEPTH)
	box.subdivide_width = 8
	box.subdivide_height = 7
	box.subdivide_depth = 10
	var arrays := box.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx_arr: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var noise := FastNoiseLite.new()
	noise.seed = 7000 + idx * 11
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.22
	noise.fractal_octaves = 3
	var half := box.size * 0.5
	# No rounding on the ends buried in neighbouring rock: they must stay full height.
	var inner_max := half - Vector3(0.0 if pad_r > 0.0 else rad, rad, rad)
	var inner_min := -half + Vector3(rad, 0.0 if pad_b > 0.5 else rad, rad)
	var slope_n := Vector3(-1.0, 1.0, 0.0).normalized()
	var knee := 0.5  # the crest is rounded off like the collision outline
	var ref_n := PackedVector3Array()
	ref_n.resize(verts.size())
	for i in verts.size():
		# Round the box like CaveRock, then shear it into the wedge.
		var v := verts[i]
		var cl := v.clamp(inner_min, inner_max)
		var dv := v - cl
		var n := dv.normalized() if dv.length_squared() > 0.000001 else Vector3.UP
		v = cl + n * minf(rad, dv.length()) if dv.length_squared() > 0.000001 else cl
		var x := v.x + half.x
		var t := (v.y + half.y) / hgt
		var top := clampf(x, 0.0, CELL)
		if absf(x - CELL) < knee:
			top = CELL - pow(CELL + knee - x, 2.0) / (4.0 * knee)
		var p := Vector3(x, lerpf(-pad_b, top, t), v.z)
		# Displace along a rough normal: the walkway near z = 0 stays smooth.
		var dn := n
		if n.y > 0.5:
			dn = (slope_n if x < CELL else Vector3.UP).lerp(Vector3(0.0, 0.0, signf(n.z)), absf(n.z)).normalized()
		var off_track := smoothstep(1.0, 2.2, absf(p.z))
		var nz := noise.get_noise_3d(p.x + c * 2.0, p.y + r * 2.0, p.z)
		var weight := lerpf(0.04 if n.y > 0.5 else 0.3, 1.6, off_track)
		p += dn * nz * 0.34 * weight
		if p.y < 0.0 and pad_b > 0.5:
			# The part buried in the rock below tucks back behind that rock's face.
			p.z *= lerpf(1.0, 0.8, clampf(-p.y / 0.5, 0.0, 1.0))
		# Mirror into the real orientation (cell-local, y up, origin at bottom-left).
		if flip_x:
			p.x = CELL - p.x
			dn.x = -dn.x
		if flip_y:
			p.y = CELL - p.y
			dn.y = -dn.y
		verts[i] = p
		ref_n[i] = dn
	if flip_x != flip_y:
		# One mirror turns the triangles inside out: restore their winding.
		for k in range(0, idx_arr.size(), 3):
			var tmp := idx_arr[k + 1]
			idx_arr[k + 1] = idx_arr[k + 2]
			idx_arr[k + 2] = tmp
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = idx_arr
	arrays[Mesh.ARRAY_NORMAL] = _welded_normals(verts, idx_arr, ref_n)
	arrays[Mesh.ARRAY_TANGENT] = null
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.name = "Slope_%d_%d" % [c, r]
	mi.mesh = mesh
	mi.material_override = ROCK_MAT
	mi.position = Vector3(X0 + c * CELL, Y_TOP - (r + 1) * CELL, 0.0)
	add_child(mi)


## Smooth vertex normals, welded across the box's face seams by position and
## turned to face the same way as `ref_n` (a rough outward normal per vertex).
static func _welded_normals(verts: PackedVector3Array, idx_arr: PackedInt32Array, ref_n: PackedVector3Array) -> PackedVector3Array:
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	for t in range(0, idx_arr.size(), 3):
		var ia := idx_arr[t]
		var ib := idx_arr[t + 1]
		var ic := idx_arr[t + 2]
		var fn := (verts[ib] - verts[ia]).cross(verts[ic] - verts[ia])
		normals[ia] += fn
		normals[ib] += fn
		normals[ic] += fn
	var weld := {}
	for i in verts.size():
		var key := Vector3i((verts[i] * 256.0).round())
		weld[key] = weld.get(key, Vector3.ZERO) + normals[i] * (1.0 if normals[i].dot(ref_n[i]) >= 0.0 else -1.0)
	for i in verts.size():
		var wn: Vector3 = weld[Vector3i((verts[i] * 256.0).round())]
		normals[i] = wn.normalized() if wn.length_squared() > 0.0 else ref_n[i]
	return normals


# ------------------------------------------------------------------ collision

func _build_collision() -> void:
	# Directed boundary edges between rock and air, rock on the right-hand side
	# (world y up), in grid-corner coordinates (x right, rows down). Each cell's rock
	# is its corners in order TL, TR, BR, BL (a slope drops its open corner); a cell
	# side is an edge unless the neighbour's facing side is rock too, and a slope's
	# diagonal always is.
	var out := {}  # Vector2i start -> Array[Vector2i] ends
	for r in _h:
		for c in _w:
			var cut := cut_corner(c, r)
			if cut == -2:
				continue
			var corners: Array[int] = []
			for i in 4:
				if i != cut:
					corners.append(i)
			var base := Vector2i(c, r)
			for j in corners.size():
				var i0 := corners[j]
				var i1 := corners[(j + 1) % corners.size()]
				if i1 == (i0 + 1) % 4 and _neighbor_full(c, r, i0):
					continue
				_edge(out, base + CORNER[i0], base + CORNER[i1])

	var faces := PackedVector3Array()
	var slick_faces := PackedVector3Array()
	var slope_faces := PackedVector3Array()
	while not out.is_empty():
		var start: Vector2i = out.keys()[0]
		var loop: Array[Vector2] = []
		var cur := start
		while true:
			var ends: Array = out.get(cur, [])
			if ends.is_empty():
				break
			var nxt: Vector2i = ends.pop_back()
			if ends.is_empty():
				out.erase(cur)
			loop.append(_corner_world(cur))
			cur = nxt
			if cur == start:
				break
		if loop.size() < 3:
			continue
		var pts := _chaikin(_chaikin(loop))
		for i in pts.size():
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[(i + 1) % pts.size()]
			var mid := (a + b) * 0.5
			var d := (b - a).normalized()
			var into_rock := Vector2(d.y, -d.x)
			var is_slick := false
			var probe_pts: Array[Vector2] = [mid + into_rock * 0.6]
			if absf(d.x) > 0.12 and absf(d.y) > 0.12:
				# Any angled corner bevel touching a slick wall, floor, or ceiling must also be slick.
				probe_pts.append(a + into_rock * 0.55)
				probe_pts.append(b + into_rock * 0.55)
				probe_pts.append(mid + Vector2(signf(into_rock.x) * 0.6, 0.0))
				probe_pts.append(mid + Vector2(0.0, signf(into_rock.y) * 0.6))
			for pt in probe_pts:
				var cc := int(floor((pt.x - X0) / CELL))
				var rr := int(floor((Y_TOP - pt.y) / CELL))
				if ch(cc, rr) == "=":
					is_slick = true
					break
			var target := slick_faces if is_slick else faces
			if not is_slick and absf(d.x) > 0.05 and absf(d.y) > 0.05:
				# Smoothing rounds a ramp into a curve: every angled face on or next to a
				# slope cell belongs to the ramp (bevels on plain rock corners don't).
				for pt in [mid, mid + into_rock * 0.3, mid - into_rock * 0.3, mid + d * 0.3, mid - d * 0.3]:
					if is_slope(int(floor((pt.x - X0) / CELL)), int(floor((Y_TOP - pt.y) / CELL))):
						target = slope_faces
						break
			var a0 := Vector3(a.x, a.y, -COLLISION_HALF_Z)
			var a1 := Vector3(a.x, a.y, COLLISION_HALF_Z)
			var b0 := Vector3(b.x, b.y, -COLLISION_HALF_Z)
			var b1 := Vector3(b.x, b.y, COLLISION_HALF_Z)
			target.append_array([a0, b0, b1, a0, b1, a1])

	_add_static("TerrainCollision", faces, "")
	_add_static("SlickCollision", slick_faces, "slick")
	_add_static("SlopeCollision", slope_faces, "slope")


func _edge(out: Dictionary, a: Vector2i, b: Vector2i) -> void:
	if not out.has(a):
		out[a] = []
	out[a].append(b)


func _corner_world(p: Vector2i) -> Vector2:
	return Vector2(X0 + p.x * CELL, Y_TOP - p.y * CELL)


## One round of corner cutting on a closed polyline.
static func _chaikin(pts: Array[Vector2]) -> Array[Vector2]:
	var res: Array[Vector2] = []
	var n := pts.size()
	for i in n:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		res.append(a.lerp(b, 0.25))
		res.append(a.lerp(b, 0.75))
	return res


func _add_static(node_name: String, faces: PackedVector3Array, group: String) -> void:
	if faces.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = node_name
	if group != "":
		body.add_to_group(group)
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	add_child(body)


# ------------------------------------------------------------------ props

# Each marker stands on a solid landing, one row above its supporting cell.
# Every stem is [direction in degrees, colour of the firefly or heart it leads to].
const WAYPOSTS := {
	Vector2i(62,38): [[180.0, "63ebff"], [135.0, "ffdb85"], [0.0, "ca9aff"]],
	Vector2i(51,38): [[45.0, "ffdb85"]],
	Vector2i(68,46): [[225.0, "ffb454"]],
}


## Way-finders: a tuft whose stems each lean toward a place worth going to and end in a bud
## of that place's colour. Pollen drifts off the bud, the same way.
func _build_wayposts() -> void:
	var bark := Sculpt.bark({"stone_light": Color("4f7a66"), "moss": 0.9})
	var leaf := flora_mat(Color(0.05, 0.17, 0.12), 0.18)
	for cell: Vector2i in WAYPOSTS:
		var post := Node3D.new()
		post.position = cell_center(cell.x, cell.y) + Vector3(0, -CELL * 0.5, -1.0)
		_add(post)
		for k in 7:
			var a := k * TAU / 7.0 + 0.4
			var blade := Sculpt.part(post, Sculpt.petal(0.75 + 0.2 * (k % 3), 0.20, 0.10, 0.03, k), leaf, Vector3(0, 0.02, 0))
			blade.basis = Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.75 + 0.2 * (k % 2))
		var stems: Array = WAYPOSTS[cell]
		for i in stems.size():
			var tint := Color(String(stems[i][1]))
			var way := Vector3.RIGHT.rotated(Vector3.BACK, deg_to_rad(stems[i][0]))
			var tall := 1.35 + 0.25 * (i % 2)
			var tip := Vector3(way.x * 1.75, tall + way.y * 1.05, 0.25 + 0.1 * i)
			var bow: Array[Vector3] = [Vector3(0.10 * (i - 1), 0.0, 0.0), Vector3(way.x * 0.10, tall * 0.55, 0.05 * i), Vector3(way.x * 0.55, tall + 0.12, 0.12),
				Vector3(way.x * 1.20, tall + 0.10 + way.y * 0.55, 0.2), tip]
			var girth: Array[float] = [0.085, 0.06, 0.045, 0.035, 0.05]
			Sculpt.part(post, Sculpt.tube(bow, girth, cell.x + i, 8, 0.10), bark)
			var bud := SphereMesh.new()
			bud.radius = 0.19
			bud.height = 0.50
			var heart := Sculpt.part(post, bud, Sculpt.lit(tint * tint, 0.9, 0.05, 0.8), tip + way * 0.16)
			heart.rotation.z = deg_to_rad(float(stems[i][0]) - 90.0)
			for k in 4:  # the calyx it sits in
				var cup := Sculpt.part(post, Sculpt.petal(0.24, 0.12, 0.10, 0.03, k), leaf, tip - way * 0.14)
				cup.basis = Basis(Vector3.BACK, deg_to_rad(float(stems[i][0]) - 90.0)) * Basis(Vector3.UP, k * TAU / 4.0) * Basis(Vector3.RIGHT, 0.55)
			var halo := Sculpt.halo(post, tip + way * 0.16, 1.9, Color(tint * tint, 0.55))
			(halo.material_override as ShaderMaterial).set_shader_parameter("lean", 0.0)
			post.add_child(_pollen_stream(tip + way * 0.25, way, tint))


func _pollen_stream(from: Vector3, way: Vector3, tint: Color) -> CPUParticles3D:
	var stream := CPUParticles3D.new()
	stream.position = from
	stream.amount = 9
	stream.lifetime = 3.0
	stream.preprocess = 3.0
	stream.direction = way
	stream.spread = 9.0
	stream.gravity = Vector3.ZERO
	stream.initial_velocity_min = 0.7
	stream.initial_velocity_max = 1.15
	stream.scale_amount_min = 0.12
	stream.scale_amount_max = 0.24
	var fade := Curve.new()
	fade.add_point(Vector2(0.0, 0.0))
	fade.add_point(Vector2(0.15, 1.0))
	fade.add_point(Vector2(1.0, 0.0))
	stream.scale_amount_curve = fade
	var mote := ShaderMaterial.new()
	mote.shader = preload("res://shaders/soft_mote.gdshader")
	mote.set_shader_parameter("tint", Color(tint * tint, 0.95))
	mote.set_shader_parameter("lean", 0.1)
	var dot := QuadMesh.new()
	dot.material = mote
	stream.mesh = dot
	stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return stream


const RELICS := {
	"1": {"id": "ceiling", "color": Color(0.78, 0.48, 1.45)},
	"2": {"id": "elastic", "color": Color(0.35, 1.4, 1.55)},
	"3": {"id": "assimilate", "color": Color(1.4, 1.25, 0.55)},
}

# What each stone of the big cave tells, in Glyphs pictures. Colours name the fireflies:
# 63ebff the boats' (west), ffdb85 the lamp's (north), ca9aff the mushrooms' (east).
const TABLETS := {
	Vector2i(68,38): ["@boat#63ebff", "@lamp#ffdb85", "@drum#ca9aff", ">", "@heart#ffb454"],
	Vector2i(60,46): ["@firefly", ">", "@gate", ">", "@wave"],
	Vector2i(59,62): ["@firefly#63ebff", "@firefly#ffdb85", "@firefly#ca9aff", ">", "@heart#ffb454"],
	Vector2i(72,62): ["=12", "@orb", ">", "@life"],
	Vector2i(56,10): ["@bell", "@bell", "@bell", ">", "@lamp#ffdb85"],
	Vector2i(41,20): ["@firefly#ffdb85", ">", "@lamp", "@orb", "@orb"],
	Vector2i(78,12): ["up", "@lamp#ffdb85", ">", "@gate", "down"],
	Vector2i(44,38): ["@boat", ">", "@grip"],
	Vector2i(8,45): ["@boat", ">", "@drop", "@firefly#63ebff"],
	Vector2i(32,53): ["@boat", ">", "down", "@orb", "@orb"],
	Vector2i(80,38): ["@drum", "up", ">", "@grip", "@ceiling"],
	Vector2i(110,39): ["@firefly#ca9aff", "@ceiling", ">", "@life"],
	Vector2i(108,54): ["@seed", "@seed", ">", "@orb", "@orb"],
}


func _build_props() -> void:
	var done := {}
	var in_stage := map_path.contains("/stage_")
	for r in _h:
		for c in _w:
			var k := ch(c, r)
			if k == "#" or k == "=" or k == "." or done.has(Vector2i(c, r)):
				continue
			var p := cell_center(c, r)
			var zone := WorldZone.zone_at(p)
			match k:
				"P":
					var pl := get_node_or_null(player_path) as Node3D
					if pl:
						pl.position = Vector3(p.x, floor_y(c, r) + 0.02, 0.0)
				"B":
					var b := RestBench.new()
					b.bench_id = "bench_%d_%d" % [c, r]
					b.name = b.bench_id
					b.bench_name = String(zone.name).replace(" ", "")
					b.position = Vector3(p.x, floor_y(c, r), 0.0)
					_add(b)
				"o":
					var o := CollectibleOrb.new()
					o.name = "Orb_%d_%d" % [c, r]
					var zid_o := String(zone.id)
					if zid_o == "amber_wells":
						o.orb_color = Color(1.38, 1.08, 0.45)
					elif zid_o == "fungal" or zid_o == "spore_shaft" or zid_o == "void_sanctum":
						o.orb_color = Color(0.95, 0.72, 1.45)
					elif zid_o == "star_dome" or zid_o == "frost_tower":
						o.orb_color = Color(0.68, 1.25, 1.52)
					o.position = p
					_add(o)
				"m":
					var m := BounceMushroom.new()
					m.position = Vector3(p.x, floor_y(c, r), 0.0)
					m.cap_color = zone.map_color.lightened(0.3)
					_add(m)
				"c":
					var gc := GlowCrystal.new()
					gc.position = Vector3(p.x, floor_y(c, r), -0.9)
					var zid_c := String(zone.id)
					gc.crystal_color = Color(0.78, 0.50, 1.05) if (zid_c == "fungal" or zid_c == "spore_shaft" or zid_c == "void_sanctum") else (Color(1.05, 0.66, 0.26) if zid_c == "amber_wells" else Color(0.35, 0.85, 1.0))
					gc.crystal_seed = c * 31 + r
					gc.crystal_scale = 1.0 + float((c + r) % 3) * 0.15
					gc.add_to_group("absorbable")
					_add(gc)
				"k":
					var dc := DashCrystal.new()
					dc.position = p
					_add(dc)
				"L":
					var top := ceiling_y(c, r)
					var lan := Lantern.new()
					lan.position = Vector3(p.x, top, -1.2)
					lan.chain_length = maxf(1.2, top - p.y - 0.5)
					_add(lan)
				"1", "2", "3":
					var spec: Dictionary = RELICS[k]
					var sh := RelicShrine.new()
					sh.name = "Relic_%s" % spec.id
					sh.ability_id = spec.id
					sh.relic_color = spec.color
					sh.position = Vector3(p.x, floor_y(c, r), 0.0)
					_add(sh)
				"g", "d", "R":
					var r1 := r
					while ch(c, r1 + 1) == k:
						r1 += 1
						done[Vector2i(c, r1)] = true
					var gate := ShortcutGate.new()
					gate.gate_id = "gate_%d_%d" % [c, r]
					gate.name = gate.gate_id
					gate.kind = "impact" if k == "g" else "absorb"
					if k == "R":
						gate.kind = "return"
						gate.keeper = {53:"elastic",71:"assimilate",75:"ceiling"}[c]
						gate.gate_color = {53:Color("63ebff"),71:Color("ffdb85"),75:Color("ca9aff")}[c]
					var hgt := (r1 - r + 1) * CELL
					gate.size = Vector3(1.6, hgt, 4.4)
					gate.position = Vector3(p.x, Y_TOP - r * CELL - hgt * 0.5, 0.0)
					_add(gate)
				"^":
					var c1 := c
					while ch(c1 + 1, r) == "^":
						c1 += 1
						done[Vector2i(c1, r)] = true
					var hz := HazardBramble.new()
					hz.width = (c1 - c + 1) * CELL - 0.4
					hz.thorn_seed = c
					hz.position = Vector3((cell_center(c, r).x + cell_center(c1, r).x) * 0.5, floor_y(c, r), 0.0)
					_add(hz)
				"w":
					var wi := Wisp.new()
					var zid_w := String(zone.id)
					if zid_w == "amber_wells":
						wi.color = Color(1.45, 1.12, 0.48)
					elif zid_w == "fungal" or zid_w == "spore_shaft" or zid_w == "void_sanctum":
						wi.color = Color(1.18, 0.68, 1.48)
					elif zid_w == "star_dome" or zid_w == "frost_tower":
						wi.color = Color(0.75, 1.32, 1.55)
					wi.position = p + Vector3(0.0, 0.0, -0.6)
					_add(wi)
				"r":
					var dr := CaveDrip.new()
					dr.position = Vector3(p.x, ceiling_y(c, r) - 0.05, 0.0)
					_add(dr)
				"f":
					_add(_fireflies(p))
				"~":
					_add_water(c, r, done)
				"_":
					var c1 := c
					while ch(c1 + 1, r) == "_":
						c1 += 1
						done[Vector2i(c1, r)] = true
					var cp := CrumblePlatform.new()
					var span_w := (c1 - c + 1) * CELL - 0.16
					cp.size = Vector3(maxf(span_w, 1.8), 0.88, 3.6)
					if in_stage:
						cp.lip = 0.55
						cp.crumble_delay = 0.95
					var zid_p := String(zone.id)
					cp.platform_color = Color(0.95, 0.72, 0.32) if zid_p == "amber_wells" else (Color(0.72, 0.48, 1.0) if (zid_p == "fungal" or zid_p == "spore_shaft") else Color(0.36, 0.88, 1.02))
					cp.position = Vector3((cell_center(c, r).x + cell_center(c1, r).x) * 0.5, Y_TOP - r * CELL - 0.45, 0.0)
					# An end that no rock holds is carried by roots let down from the roof.
					if not solid(c - 1, r) and not is_slope(c - 1, r):
						cp.hang_left = clampf(ceiling_y(c, r) - cp.position.y, 0.0, 16.0)
					if not solid(c1 + 1, r) and not is_slope(c1 + 1, r):
						cp.hang_right = clampf(ceiling_y(c1, r) - cp.position.y, 0.0, 16.0)
					_add(cp)
				"-":
					var mp_h := MovingPlatform.new()
					mp_h.size = Vector3(4.4, 1.0, 3.8)
					mp_h.position = p
					if in_stage:
						# In a stage the ferry crosses the whole gap it is drawn in, flush
						# with the banks.
						var c0 := c
						var c1 := c
						while not solid(c0 - 1, r):
							c0 -= 1
						while not solid(c1 + 1, r):
							c1 += 1
						mp_h.position = Vector3(X0 + (c0 + c1 + 1) * 0.5 * CELL, p.y + CELL * 0.5 - mp_h.size.y * 0.5, 0.0)
						mp_h.travel.x = ((c1 - c0 + 1) * CELL - mp_h.size.x) * 0.5 - 0.2
						mp_h.speed = 4.0 / mp_h.travel.x
						mp_h.phase_offset = -PI * 0.5
					else:
						mp_h.travel.x = 6.8 if map_path == "res://levels/cave_map.txt" else 5.2
						mp_h.phase_offset = float((c * 3 + r) % 6) * 1.05
					mp_h.hang = minf(ceiling_y(c, r) - mp_h.position.y - 0.35, 12.0)
					_add(mp_h)
				"|":
					var mp_v := MovingPlatform.new()
					mp_v.size = Vector3(4.2, 1.0, 3.8)
					mp_v.position = p
					var top := ceiling_y(c, r)
					if in_stage:
						# A run of | is the ride: the slab's top stops flush with the bottom
						# of the run's first and last cell.
						var r1 := r
						while ch(c, r1 + 1) == "|":
							r1 += 1
							done[Vector2i(c, r1)] = true
						mp_v.travel = Vector3(0.0, (r1 - r) * CELL * 0.5, 0.0)
						mp_v.position = Vector3(p.x, Y_TOP - ((r + r1) * 0.5 + 1.0) * CELL - mp_v.size.y * 0.5, 0.0)
						mp_v.waits = true
					else:
						var lift := map_path == "res://levels/cave_map.txt"
						mp_v.travel = Vector3(0.0, 22.75 if lift else 5.6, 0.0)
						mp_v.speed = 0.39 if lift else 0.84
						mp_v.phase_offset = -PI * 0.5 if lift else float((c + r * 3) % 6) * 1.05
					mp_v.hang = top - mp_v.position.y + 0.3
					_add(mp_v)
				"t":
					var tab := LoreTablet.new()
					var zid_t := String(zone.id)
					tab.tablet_id = "lore_%s_%d_%d" % [zid_t, c, r]
					tab.name = tab.tablet_id
					if map_path == "res://levels/cave_map.txt" and TABLETS.has(Vector2i(c, r)):
						tab.pictures = TABLETS[Vector2i(c, r)]
					var mcol: Color = zone.map_color
					tab.rune_color = mcol.lightened(0.38)
					tab.position = Vector3(p.x, floor_y(c, r), 0.0)
					_add(tab)
				"e":
					# 影爬蟲 patrols the flat floor it stands on.
					var c0 := c
					while _patrol_cell(c0 - 1, r):
						c0 -= 1
					var c1 := c
					while _patrol_cell(c1 + 1, r):
						c1 += 1
					var cr := ShadeEnemy.new()
					cr.kind = ShadeEnemy.Kind.CRAWLER
					cr.x_min = X0 + c0 * CELL
					cr.x_max = X0 + (c1 + 1) * CELL
					cr.position = Vector3(p.x, floor_y(c, r), 0.0)
					_add(cr)
				"v":
					var bat := ShadeEnemy.new()
					bat.kind = ShadeEnemy.Kind.BAT
					bat.position = Vector3(p.x, ceiling_y(c, r) - 0.45, 0.0)
					_add(bat)
				"T":
					var chest := TreasureChest.new()
					chest.name = "TreasureChest"
					chest.position = Vector3(p.x, floor_y(c, r), -0.9)
					_add(chest)
				"X":
					var portal := ExitPortal.new()
					portal.name = "ExitPortal"
					portal.position = Vector3(p.x, floor_y(c, r), -0.6)
					_add(portal)
				"Z":
					var spawn := Marker3D.new()
					spawn.name = "BossSpawn"
					spawn.add_to_group("boss_spawn")
					spawn.position = Vector3(p.x, floor_y(c, r), 0.0)
					_add(spawn)
				"S", "G":
					var r1 := r
					while ch(c, r1 + 1) == k:
						r1 += 1
						done[Vector2i(c, r1)] = true
					var bar := StageBarrier.new()
					bar.mode = "seal" if k == "S" else "arena"
					var hgt := (r1 - r + 1) * CELL
					bar.size = Vector3(CELL, hgt, 4.4)
					bar.position = Vector3(p.x, Y_TOP - r * CELL - hgt * 0.5, 0.0)
					_add(bar)
				"H":
					var heart := LeylineHeart.new()
					heart.name = "LeylineHeart"
					heart.position = Vector3(p.x, floor_y(c, r), 0.0)
					_add(heart)


## Floor a crawler can walk on: open, rock below, no gate or membrane in the way.
func _patrol_cell(c: int, r: int) -> bool:
	return is_air(c, r) and solid(c, r + 1) and ch(c, r) != "g" and ch(c, r) != "d"


func _add(n: Node3D) -> void:
	_props.add_child(n)


func _add_water(c: int, r: int, done: Dictionary) -> void:
	var c1 := c
	while ch(c1 + 1, r) == "~":
		c1 += 1
	var r1 := r
	while ch(c, r1 + 1) == "~":
		r1 += 1
	for rr in range(r, r1 + 1):
		for cc in range(c, c1 + 1):
			done[Vector2i(cc, rr)] = true
	var x0 := X0 + c * CELL
	var x1 := X0 + (c1 + 1) * CELL
	var y_top := Y_TOP - r * CELL - 0.3
	var y_bot := Y_TOP - (r1 + 1) * CELL
	var wp := WaterPool.new()
	wp.add_to_group("water_pool")
	wp.size = Vector3(x1 - x0, y_top - y_bot, 4.6)
	wp.position = Vector3((x0 + x1) * 0.5, (y_top + y_bot) * 0.5, 0.0)
	wp.lilies = String(WorldZone.zone_at(wp.position).id) in ["grotto", "ruins", "crossroads", "fungal", "spore_shaft"] and is_air((c + c1) / 2, r - 1)
	_add(wp)


## A loose swarm of yellow-green fireflies with soft radial halos (warm accent against the blue cave).
func _fireflies(p: Vector3) -> CPUParticles3D:
	var fx := CPUParticles3D.new()
	var mat := ShaderMaterial.new()
	mat.shader = MOTE_SHADER
	mat.set_shader_parameter("tint", Color(1.0, 1.0, 1.0, 0.95))
	mat.set_shader_parameter("core_sharpness", 4.6)
	mat.set_shader_parameter("halo_strength", 0.85)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.28, 0.28)
	fx.mesh = quad
	fx.material_override = mat
	fx.amount = 22
	fx.lifetime = 6.5
	fx.preprocess = 6.5
	fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	fx.emission_box_extents = Vector3(3.8, 2.4, 2.5)
	fx.direction = Vector3(0.0, 1.0, 0.0)
	fx.spread = 180.0
	fx.gravity = Vector3.ZERO
	fx.initial_velocity_min = 0.14
	fx.initial_velocity_max = 0.42
	fx.scale_amount_min = 0.65
	fx.scale_amount_max = 1.45
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.2, 0.45, 0.6, 0.85, 1.0])
	grad.colors = PackedColorArray([
		Color(1.05, 1.45, 0.35, 0.0), Color(1.25, 1.65, 0.42, 1.0), Color(0.65, 0.95, 0.25, 0.22),
		Color(1.25, 1.65, 0.42, 1.0), Color(1.0, 1.38, 0.32, 0.65), Color(1.0, 1.35, 0.3, 0.0)])
	fx.color_ramp = grad
	fx.position = p + Vector3(0.0, 0.0, 0.8)
	var light := OmniLight3D.new()
	light.light_color = Color(0.78, 1.0, 0.38)
	light.light_energy = 0.72
	light.omni_range = 5.5
	fx.add_child(light)
	return fx


# ------------------------------------------------------------------ set dressing
# Ori-like lushness inside the dark-blue palette: fern clumps along floors (behind
# and a few in front of the play line), moss cushions spilling over ledge lips with
# hanging strands, mossy fallen logs, and root curtains under ceilings. All of it
# comes from the grid, so it follows the map when the map is edited.

const GRASS_MAT := preload("res://materials/grass_material.tres")


## Open air the slime moves through (not rock, slope, water or a platform).
func is_air(c: int, r: int) -> bool:
	return _air(c, r)


func _air(c: int, r: int) -> bool:
	var k := ch(c, r)
	return not solid(c, r) and k != "~" and k != "_" and k != "-" and k != "|" and k != "/" and k != "\\" \
		and k != "S" and k != "G"


func _decorate() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var fronds: Array[Transform3D] = []
	var frond_glow: Array[float] = []
	var strands: Array[Transform3D] = []
	var roots: Array[Transform3D] = []
	var moss_mat := _moss_material()
	var cushion := SphereMesh.new()
	cushion.radial_segments = 16
	cushion.rings = 8

	for r in _h:
		for c in _w:
			if not _air(c, r):
				continue
			var p := cell_center(c, r)
			# Floors.
			if solid(c, r + 1):
				var fy := Y_TOP - (r + 1) * CELL
				# Fern clumps behind the play line, sometimes in front.
				for k in 2:
					if rng.randf() < 0.55:
						var front := rng.randf() < 0.18
						var z := rng.randf_range(2.1, 2.7) if front else rng.randf_range(-2.6, -1.1)
						var size := rng.randf_range(0.5, 0.8) if front else rng.randf_range(0.7, 1.5)
						_clump(fronds, frond_glow, rng, Vector3(p.x + rng.randf_range(-0.9, 0.9), fy, z), size)
				# Ledge lips: moss spills over the edge and hangs down the wall.
				for side in [-1, 1]:
					if _air(c + side, r) and _air(c + side, r + 1):
						var lip := Vector3(p.x + side * CELL * 0.5, fy, 0.0)
						var m := MeshInstance3D.new()
						m.mesh = cushion
						m.material_override = moss_mat
						m.scale = Vector3(rng.randf_range(0.65, 0.92), rng.randf_range(0.18, 0.26), 2.5)
						m.position = lip + Vector3(-side * 0.52, -0.04, 0.0)
						m.rotation.z = side * -0.32
						m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						add_child(m)
						var drop := 0
						while drop < 4 and _air(c + side, r + 1 + drop):
							drop += 1
						for k in rng.randi_range(3, 6):
							var lng := rng.randf_range(0.6, minf(3.2, drop * CELL - 0.3))
							var b := Basis().scaled(Vector3(float(side) * rng.randf_range(0.7, 1.2), lng, 1.0))
							strands.append(Transform3D(b, lip + Vector3(side * 0.04, 0.02,
								rng.randf_range(-2.4, -0.85))))
			# Ceilings: curtains of organically curving fine roots, a few ending in glowing bulbs.
			if solid(c, r - 1) and rng.randf() < 0.52:
				var cy := Y_TOP - r * CELL
				var gap := 0
				while gap < 5 and _air(c, r + gap):
					gap += 1
				for k in rng.randi_range(2, 4):
					var lng := rng.randf_range(0.6, minf(3.2, gap * CELL * 0.55))
					var bend_sign := -1.0 if rng.randf() < 0.5 else 1.0
					var b := Basis().rotated(Vector3.FORWARD, rng.randf_range(-0.18, 0.18)).scaled(Vector3(bend_sign * rng.randf_range(0.7, 1.3), lng, 1.0))
					roots.append(Transform3D(b, Vector3(p.x + rng.randf_range(-0.95, 0.95), cy + 0.05,
						rng.randf_range(-2.5, -0.9))))

	_add_logs(rng, moss_mat, fronds, frond_glow)
	_add_bell_flowers(rng)
	_add_biome_flora(rng)
	_add_rock_detail(rng)
	var flora := ZoneFlora.new()
	flora.name = "ZoneFlora"
	add_child(flora)
	flora.build(self)
	var fauna := Fauna.new()
	fauna.name = "Fauna"
	add_child(fauna)
	fauna.build(self)
	var life := FormLife.new()
	life.name = "FormLife"
	add_child(life)
	life.build(self)
	_add_cave_mist()
	_add_light_shafts()
	_multimesh(_frond_mesh(), GRASS_MAT, fronds, frond_glow)
	var strand_mesh := _curved_root_mesh(0.030, 0.010, 0.08)
	_multimesh(strand_mesh, moss_mat, strands, [])
	var root_mesh := _curved_root_mesh(0.042, 0.010, 0.12)
	var root_mat := flora_mat(Color(0.030, 0.045, 0.048), 0.1, 0.5, 0.25)
	_multimesh(root_mesh, root_mat, roots, [])
	# Glowing bulbs on some root tips.
	var bulbs: Array[Transform3D] = []
	for i in range(0, roots.size(), 7):
		var t := roots[i]
		var tip := t * Vector3(0.12, -1.0, 0.0)
		bulbs.append(Transform3D(Basis().scaled(Vector3.ONE * rng.randf_range(0.055, 0.095)), tip))
	var bulb := SphereMesh.new()
	bulb.radius = 1.0
	bulb.height = 2.0
	bulb.radial_segments = 8
	bulb.rings = 4
	var bulb_mat := flora_mat(Color(0.45, 0.95, 0.90), 1.1, 0.3, 0.8)
	_multimesh(bulb, bulb_mat, bulbs, [])


const FLORA := preload("res://shaders/flora.gdshader")


static func flora_mat(tint: Color, glow := 0.0, lean := 0.45, dark := 0.35) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = FLORA
	m.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	m.set_shader_parameter("glow", glow)
	m.set_shader_parameter("lean", lean)
	m.set_shader_parameter("dark", dark)
	return m


func _moss_material() -> ShaderMaterial:
	return flora_mat(Color(0.050, 0.150, 0.110), 0.25, 0.4, 0.3)


## Gracefully curving, tapering hanging root / moss strand (extends from y = 0 down to y = -1).
func _curved_root_mesh(r_top: float, r_bot: float, curve_x: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var at := func(t: float) -> Vector3:
		return Vector3(sin(t * PI * 0.85) * curve_x * 0.6 + t * t * curve_x + sin(t * 9.0) * 0.022, -t, 0.0)
	var strip := func(p: Array[Vector3], w0: float, w1: float) -> void:
		for i in p.size() - 1:
			var a := Vector3(lerpf(w0, w1, i / (p.size() - 1.0)), 0, 0)
			var b := Vector3(lerpf(w0, w1, (i + 1) / (p.size() - 1.0)), 0, 0)
			for v: Vector3 in [p[i] - a, p[i] + a, p[i + 1] + b, p[i] - a, p[i + 1] + b, p[i + 1] - b]:
				st.set_normal(Vector3(0, 0, 1))
				st.add_vertex(v)
	var main: Array[Vector3] = []
	for i in 13:
		main.append(at.call(i / 12.0))
	strip.call(main, r_top, r_bot * 0.4)
	for k in 5:  # finer rootlets part from it on both sides
		var t := 0.14 + k * 0.15
		var side := 1.0 if k % 2 == 0 else -1.0
		var twig: Array[Vector3] = []
		for i in 5:
			var s := i / 4.0
			twig.append((at.call(t) as Vector3) + Vector3(side * sin(s * 1.9) * (0.17 - t * 0.09), -s * (0.26 - t * 0.12), 0.0))
		strip.call(twig, lerpf(r_top, r_bot, t) * 0.55, 0.002)
	return st.commit()


func _clump(out: Array[Transform3D], glow: Array[float], rng: RandomNumberGenerator, root: Vector3, size: float) -> void:
	var n := rng.randi_range(4, 8)
	var lit := 1.0 if rng.randf() < 0.1 else 0.0
	for i in n:
		var yaw := rng.randf_range(0.0, TAU)
		var lean := rng.randf_range(0.25, 0.85)
		var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, lean)
		b = b.scaled(Vector3.ONE * size * rng.randf_range(0.7, 1.15))
		out.append(Transform3D(b, root))
		glow.append(lit)


## One fern frond: an arching midrib with a row of narrow leaflets down each side, like the
## painted ferns. UV.y = 1 at the root, 0 at the tip (what the grass shader expects).
func _frond_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var at := func(t: float) -> Vector3:
		return Vector3(0.0, sin(t * 1.25) * 0.75, (1.0 - cos(t * 1.25)) * 0.75 + t * 0.25)
	var tri := func(a: Vector3, b: Vector3, c: Vector3, ua: float, ub: float, uc: float) -> void:
		st.set_uv(Vector2(0.5, ua)); st.add_vertex(a)
		st.set_uv(Vector2(0.5, ub)); st.add_vertex(b)
		st.set_uv(Vector2(0.5, uc)); st.add_vertex(c)
	var pairs := 11
	for i in 7:
		var t0 := i / 7.0
		var t1 := (i + 1) / 7.0
		var a: Vector3 = at.call(t0)
		var b: Vector3 = at.call(t1)
		var w0 := Vector3(0.016 * (1.0 - t0), 0, 0)
		var w1 := Vector3(0.016 * (1.0 - t1), 0, 0)
		tri.call(a - w0, a + w0, b + w1, 1.0 - t0, 1.0 - t0, 1.0 - t1)
		tri.call(a - w0, b + w1, b - w1, 1.0 - t0, 1.0 - t1, 1.0 - t1)
	for i in pairs:
		var t := 0.12 + 0.86 * i / (pairs - 1.0)
		var a: Vector3 = at.call(t)
		var along: Vector3 = ((at.call(t + 0.02) as Vector3) - a).normalized()
		var reach := 0.27 * pow(sin(PI * (0.12 + 0.86 * t)), 0.8) + 0.015
		for side in [-1.0, 1.0]:
			var out := Vector3(side, 0.0, 0.0)
			var tip := a + out * reach + along * reach * 0.55 - Vector3.UP * reach * 0.12
			var mid := a.lerp(tip, 0.45)
			var half := along * (0.030 + 0.05 * reach)
			tri.call(a, mid + half, mid - half, 1.0 - t, 1.0 - t, 1.0 - t)
			tri.call(mid + half, tip, mid - half, 1.0 - t, maxf(0.0, 0.86 - t), 1.0 - t)
	st.generate_normals()
	return st.commit()


func _multimesh(mesh: Mesh, mat: Material, xf: Array[Transform3D], glow: Array) -> void:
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
			mm.set_instance_color(i, Color(glow[i], 0.0, 0.0, 1.0))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


## Ground detail that breaks up the slabs' long straight edges: rubble piled at the
## foot of walls, pebbles on open floor, stalagmites behind the play line where the
## cave is tall. The rock's own edges are dressed by _add_rim_stones.
func _add_rock_detail(rng: RandomNumberGenerator) -> void:
	var rocks: Array = [[], [], []]  # transforms per boulder shape
	var mites: Array[Transform3D] = []
	for r in _h:
		for c in _w:
			if not (_air(c, r) and solid(c, r + 1)):
				continue
			var p := cell_center(c, r)
			var fy := Y_TOP - (r + 1) * CELL
			for side in [-1, 1]:
				if solid(c + side, r):
					for k in rng.randi_range(3, 6):
						var front := rng.randf() < 0.3
						var z := rng.randf_range(1.7, 2.7) if front else rng.randf_range(-2.7, -1.3)
						var x: float = p.x + side * (CELL * 0.5 - rng.randf_range(0.05, 0.7))
						_put_rock(rocks, rng, Vector3(x, fy, z), rng.randf_range(0.12, 0.42))
			if rng.randf() < 0.4:
				_put_rock(rocks, rng, Vector3(p.x + rng.randf_range(-0.9, 0.9), fy, rng.randf_range(-2.7, -1.4)),
					rng.randf_range(0.08, 0.22))
			if rng.randf() < 0.14 and _air(c, r - 1) and _air(c, r - 2):
				for k in rng.randi_range(1, 3):
					var hgt := rng.randf_range(0.6, 2.2)
					var rad := rng.randf_range(0.18, 0.45) * (0.6 + hgt * 0.25)
					var b := Basis().rotated(Vector3.UP, rng.randf_range(0.0, TAU)).rotated(Vector3.FORWARD, rng.randf_range(-0.08, 0.08))
					mites.append(Transform3D(b.scaled(Vector3(rad, hgt, rad)),
						Vector3(p.x + rng.randf_range(-0.85, 0.85), fy - 0.05, rng.randf_range(-2.8, -1.6))))
	# Loose rocks catch less light than the slabs they sit on: lift their palette a
	# little so they read as stones, not holes.
	var loose_mat := ROCK_MAT.duplicate() as ShaderMaterial
	loose_mat.set_shader_parameter("rock_dark", Color(0.13, 0.19, 0.26))
	loose_mat.set_shader_parameter("rock_mid", Color(0.27, 0.36, 0.46))
	loose_mat.set_shader_parameter("rock_warm", Color(0.26, 0.29, 0.36))
	for i in rocks.size():
		var xf: Array[Transform3D] = []
		xf.assign(rocks[i])
		_multimesh(_boulder_mesh(91 + i * 17), loose_mat, xf, [])
	var drip_mat := ROCK_MAT.duplicate() as ShaderMaterial
	drip_mat.set_shader_parameter("recede", 0.45)
	var drops: Array[Transform3D] = []
	_hang_dripstones(mites, drops)
	mites = mites.filter(func(m: Transform3D) -> bool:
		return not _logs.any(func(l: Vector3) -> bool:
			return absf(m.origin.y - l.z) < 0.4 and m.origin.x > l.x and m.origin.x < l.y))
	_multimesh(_stalagmite_mesh(), drip_mat, mites, [])
	var dew := ShaderMaterial.new()
	dew.shader = preload("res://shaders/soft_mote.gdshader")
	dew.set_shader_parameter("tint", Color(0.55, 1.05, 1.15, 0.75))
	dew.set_shader_parameter("core_sharpness", 4.2)
	dew.set_shader_parameter("halo_strength", 0.7)
	var bead := QuadMesh.new()
	bead.size = Vector2.ONE * 0.34
	_multimesh(bead, dew, drops, [])
	_add_rim_stones(rng)
	WallVine.dress(self, 911)
	_anchor_islands(rng)


## Dripstones under high ceilings, in families: one long, its young around it, a bead of
## light at some of the tips. All behind the play line.
func _hang_dripstones(mites: Array[Transform3D], drops: Array[Transform3D]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _w * 131 + _h
	for r in _h:
		var last := -9
		for c in range(1, _w - 1):
			if not (_air(c, r) and ch(c, r - 1) == "#" and ch(c - 1, r - 1) == "#" and ch(c + 1, r - 1) == "#"):
				continue
			if c - last < 4 or rng.randf() > 0.30:
				continue
			var room := _air_below(c, r, 1)
			if room < 4:
				continue
			last = c
			var at := Vector3(cell_center(c, r).x + rng.randf_range(-0.6, 0.6), Y_TOP - r * CELL + 0.30, rng.randf_range(-2.5, -1.7))
			var tall := rng.randf_range(1.5, minf(3.4, room * CELL * 0.32))
			for k in rng.randi_range(3, 6):
				var near := 0.0 if k == 0 else rng.randf_range(0.3, 1.25) * (1.0 if rng.randf() < 0.5 else -1.0)
				var hgt := tall * (1.0 if k == 0 else rng.randf_range(0.22, 0.62) * (1.25 - absf(near) * 0.5))
				var rad := 0.15 + hgt * rng.randf_range(0.10, 0.14)
				var b := Basis(Vector3.RIGHT, PI).rotated(Vector3.UP, rng.randf_range(0.0, TAU))
				var foot := at + Vector3(near, 0.0, rng.randf_range(-0.4, 0.3))
				var xf := Transform3D(b.scaled(Vector3(rad, hgt, rad)), foot)
				mites.append(xf)
				if k == 0 or rng.randf() < 0.3:
					var tip := xf * Vector3(0.16 * sin(3.6), 1.0, 0.0)
					drops.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * (1.0 if k == 0 else 0.6)), tip))


## The mountain shows at its edges: bulges of the same stone, sunk deep into the front
## face and overlapping along every rim, with roots creeping down over the lips. They
## share the slab's material, whose strata run on across them, and stay inside the
## rock's outline so they never cover open cave.
func _add_rim_stones(rng: RandomNumberGenerator) -> void:
	var bulges: Array = [[], [], []]
	var roots: Array = [[], [], [], [], []]
	var face := ROCK_DEPTH * 0.5
	for r in _h:
		for c in _w:
			if ch(c, r) != "#":
				continue
			var p := cell_center(c, r)
			for d: Vector2i in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
				if not _air(c + d.x, r + d.y) or c + d.x < 0 or c + d.x >= _w:
					continue
				var out := Vector2(d.x, -d.y)
				var along := out.orthogonal()
				var rim := Vector2(p.x, p.y) + out * CELL * 0.5
				# Is there more rock behind and beside this cell, or only a thin shelf?
				var thick := solid(c - d.x, r - d.y)
				var closed := [solid(c + int(along.x), r - int(along.y)), solid(c - int(along.x), r + int(along.y))]
				for k in 1 if rng.randf() < 0.7 else 0:
					var half := Vector2(rng.randf_range(0.7, 1.3), rng.randf_range(0.36, 0.75 if thick else 0.6))
					if thick and rng.randf() < 0.28:  # now and then a whole shoulder of rock
						half = Vector2(rng.randf_range(1.4, 1.9), rng.randf_range(0.95, 1.35))
					var slide := rng.randf_range(-0.95, 0.95)
					if not (closed[0] and closed[1]):
						half.x = minf(half.x, 1.05)
					if not closed[0]:
						slide = minf(slide, 0.95 - half.x)
					if not closed[1]:
						slide = maxf(slide, half.x - 0.95)
					_bed(bulges, rng, rim + along * slide - out * (half.y * 0.96 + 0.04), along, half, face, 0.34 if d.x == 0 else 0.10)  # beside a wall they lie almost flush
				if d == Vector2i(0, -1) and thick and rng.randf() < 0.42:
					var length := rng.randf_range(0.5, 1.0) * (1.6 if solid(c, r + 2) else 0.85)
					var b := Basis.from_scale(Vector3(length * (1.0 if rng.randf() < 0.5 else -1.0), length, 1.0))
					(roots[rng.randi() % roots.size()] as Array).append(Transform3D(b, Vector3(p.x + rng.randf_range(-0.8, 0.8), rim.y - 0.06, face)))
	for i in 3:
		_multimesh_tiles(_bulge_mesh(311 + i * 7), ROCK_MAT, bulges[i])
	var bark := ROCK_MAT.duplicate() as ShaderMaterial
	bark.set_shader_parameter("rock_dark", Color("0d1719"))
	bark.set_shader_parameter("rock_mid", Color("1f3532"))
	bark.set_shader_parameter("rock_warm", Color("2f3029"))
	for i in roots.size():
		_multimesh_tiles(_creeper_mesh(i), bark, roots[i])


func _bed(sets: Array, rng: RandomNumberGenerator, at: Vector2, along: Vector2, half: Vector2, face: float, proud: float) -> void:
	var deep := rng.randf_range(0.8, 1.2)
	var tilt := along.angle() + rng.randf_range(-0.12, 0.12)
	var b := Basis(Vector3.BACK, tilt) * Basis.from_scale(Vector3(half.x, half.y, deep) * 2.0)
	(sets[rng.randi() % sets.size()] as Array).append(Transform3D(b, Vector3(at.x, at.y, face - deep + proud * rng.randf_range(0.7, 1.2))))


## A unit bulge: a ball cut by a few flat breaks, so it catches light like split stone.
static func _bulge_mesh(seed_val: int) -> ArrayMesh:
	var sph := SphereMesh.new()
	sph.radius = 0.5
	sph.height = 1.0
	sph.radial_segments = 18
	sph.rings = 10
	var arr := sph.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var cuts: Array[Plane] = []
	for i in 14:
		cuts.append(Plane(Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(0.1, 1.2)).normalized(), rng.randf_range(0.30, 0.44)))
	for i in verts.size():
		var v := verts[i]
		for cut in cuts:
			var over := cut.distance_to(v)
			if over > 0.0:
				v -= cut.normal * over * 0.96
		verts[i] = v
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = null
	arr[Mesh.ARRAY_TANGENT] = null
	arr[Mesh.ARRAY_TEX_UV] = null  # welds the seam
	var tmp := ArrayMesh.new()
	tmp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var st := SurfaceTool.new()
	st.create_from(tmp, 0)
	st.index()
	st.generate_normals()
	return st.commit()


## Roots along a lip: a runner half sunk in the edge of the rock, and fine rootlets that
## feel their way down the face from it, no two alike, forking as they thin out.
static func _creeper_mesh(kind: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77 + kind * 13
	var st := SurfaceTool.new()
	var runner: Array[Vector3] = []
	var half := rng.randf_range(0.9, 1.4)
	for k in 7:
		var u := k / 6.0 * 2.0 - 1.0
		runner.append(Vector3(u * half, -0.05 - 0.10 * u * u + rng.randf_range(-0.05, 0.05), 0.02 - 0.22 * pow(absf(u), 3.0)))
	st.append_from(Sculpt.tube(runner, [0.012, 0.045, 0.062, 0.070, 0.058, 0.040, 0.010] as Array[float], kind * 5, 6, 0.2), 0, Transform3D())
	var drift := rng.randf_range(-0.25, 0.25)
	for i in 5 + kind % 2:
		var from: Vector3 = runner[rng.randi_range(1, 5)] + Vector3(rng.randf_range(-0.18, 0.18), 0.0, 0.0)
		var length := rng.randf_range(0.35, 0.9) if i > 1 else rng.randf_range(1.2, 2.0)
		var thick := 0.020 + 0.016 * length
		var pts: Array[Vector3] = [from]
		var swing := rng.randf_range(0.0, TAU)
		for k in 5:
			var u := (k + 1) / 5.0
			pts.append(from + Vector3(drift * u * length + sin(u * 4.5 + swing) * 0.11 * length * u + rng.randf_range(-0.04, 0.04), -length * u, 0.03 - 0.07 * u))
		st.append_from(Sculpt.tube(pts, [thick, thick * 0.85, thick * 0.6, thick * 0.35, 0.006] as Array[float], kind * 7 + i, 5, 0.16), 0, Transform3D())
		if length > 0.6:
			var at := pts[rng.randi_range(2, 3)]
			var way := 1.0 if rng.randf() < 0.5 else -1.0
			var fork: Array[Vector3] = [at]
			for k in 3:
				var u := (k + 1) / 3.0
				fork.append(at + Vector3(way * (0.16 * u + 0.08 * sin(u * 3.0)), -0.42 * u * length, -0.03 * u))
			st.append_from(Sculpt.tube(fork, [thick * 0.6, thick * 0.4, 0.005] as Array[float], kind * 11 + i, 5, 0.16), 0, Transform3D())
	return st.commit()


## Same as _multimesh, in 40 m tiles so rock off the screen is not drawn.
func _multimesh_tiles(mesh: Mesh, mat: Material, all: Array) -> void:
	var tiles := {}
	for xf: Transform3D in all:
		var key := Vector2i((Vector2(xf.origin.x, xf.origin.y) / 40.0).floor())
		if not tiles.has(key):
			tiles[key] = [] as Array[Transform3D]
		tiles[key].append(xf)
	for key: Vector2i in tiles:
		_multimesh(mesh, mat, tiles[key], [])


## Rock that touches no wall of the cave would seem to hover. Behind the play line,
## worn columns and roots carry it down to the floor, or up to the roof if that is nearer.
func _anchor_islands(rng: RandomNumberGenerator) -> void:
	var seen := {}
	var columns: Array[Transform3D] = []
	var tall: Array[Transform3D] = []
	var grips: Array = [[], [], []]
	for r in _h:
		for c in _w:
			if not solid(c, r) or seen.has(Vector2i(c, r)):
				continue
			var island: Array[Vector2i] = [Vector2i(c, r)]
			var held := false
			seen[island[0]] = true
			var i := 0
			while i < island.size():
				var cell := island[i]
				i += 1
				held = held or cell.x <= 0 or cell.y <= 0 or cell.x >= _w - 1 or cell.y >= _h - 1
				for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var q := cell + d
					if q.x >= 0 and q.y >= 0 and q.x < _w and q.y < _h and solid(q.x, q.y) and not seen.has(q):
						seen[q] = true
						island.append(q)
			if not held:
				_carry(island, columns, rng, grips)
	if columns.is_empty():
		return
	var far := ROCK_MAT.duplicate() as ShaderMaterial
	for key: String in ["rock_dark", "rock_mid", "rock_warm"]:  # it stands back in the haze
		var tint: Color = {"rock_dark": Color("0a1a26"), "rock_mid": Color("1d3646"), "rock_warm": Color("223544")}[key]
		far.set_shader_parameter(key, tint)
	far.set_shader_parameter("rim_tint", Color("2b5a6e"))
	far.set_shader_parameter("recede", 1.0)
	for i in range(columns.size() - 1, -1, -1):
		if columns[i].basis.y.length() > 7.5:
			tall.append(columns[i])
			columns.remove_at(i)
	_multimesh_tiles(_column_mesh(), far, columns)
	_multimesh_tiles(_column_mesh(true), far, tall)
	for i in grips.size():
		_multimesh_tiles(_grip_mesh(i), far, grips[i])


func _carry(island: Array[Vector2i], columns: Array[Transform3D], rng: RandomNumberGenerator, grips: Array) -> void:
	var spots: Array[Dictionary] = []
	for down in [true, false]:
		var s := 1 if down else -1
		for cell in island:
			if solid(cell.x, cell.y + s):
				continue
			var gap := 1
			while gap < 16 and cell.y + s * gap > 0 and cell.y + s * gap < _h - 1 and not solid(cell.x, cell.y + s * gap):
				gap += 1
			if gap < 16 and solid(cell.x, cell.y + s * gap):
				spots.append({"c": cell.x, "r": cell.y, "gap": gap - 1, "s": s, "cost": gap + (0 if down else 4)})
	if spots.is_empty():
		return
	spots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.cost < b.cost)
	var cheapest: int = spots[0].cost
	var taken: Array[int] = []
	for spot in spots:
		if spot.cost > cheapest + 3 or taken.size() >= 4:
			break
		if taken.any(func(x: int) -> bool: return absi(x - int(spot.c)) < 6):
			continue
		taken.append(spot.c)
		var length := (int(spot.gap) + 1.3) * CELL
		var from := cell_center(spot.c, spot.r)
		var mid := from.y - int(spot.s) * (CELL * 0.5 + int(spot.gap) * CELL * 0.5)
		var wide := clampf(0.9 + length * 0.07, 1.1, 2.3) * rng.randf_range(0.9, 1.15)
		# No wider at the top than the rock it carries.
		var run := Vector2i(spot.c, spot.c)
		while run.x > spot.c - 3 and island.has(Vector2i(run.x - 1, spot.r)):
			run.x -= 1
		while run.y < spot.c + 3 and island.has(Vector2i(run.y + 1, spot.r)):
			run.y += 1
		wide = minf(wide, (run.y - run.x + 1) * CELL * 0.5 / 1.42)
		from.x = cell_center(roundi((run.x + run.y) * 0.5), spot.r).x if run.y - run.x < 3 else from.x
		var b := Basis(Vector3.BACK, rng.randf_range(-0.02, 0.02)) * Basis(Vector3.UP, rng.randf_range(0.0, TAU)) * Basis.from_scale(Vector3(wide, length, wide * 0.8))
		columns.append(Transform3D(b, Vector3(from.x + rng.randf_range(-0.1, 0.1), mid, -1.7 - wide)))
		# The roots do not stop under the rock: they reach round and hold it.
		var hold := Basis(Vector3.BACK, 0.0 if spot.s > 0 else PI) * Basis.from_scale(Vector3(clampf((run.y - run.x + 1) * 0.75, 0.9, 1.7), rng.randf_range(0.9, 1.15), 1.0))
		(grips[columns.size() % grips.size()] as Array).append(Transform3D(hold, Vector3(from.x, from.y - int(spot.s) * CELL * 0.5, ROCK_DEPTH * 0.5 + 0.52)))


## The upper end of such a trunk: fingers of root that come from behind under the rock, turn
## up round its edge and creep over its face, forking and thinning out.
static func _grip_mesh(kind: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 401 + kind * 19
	var st := SurfaceTool.new()
	for i in 6:
		var x := (i - 2.5) * 0.22 + rng.randf_range(-0.07, 0.07)
		var tall := rng.randf_range(1.1, 2.5) * (1.0 - 0.12 * absf(i - 2.5))
		var thick := rng.randf_range(0.13, 0.22)
		var swing := rng.randf_range(0.0, TAU)
		var pts: Array[Vector3] = [Vector3(x * 0.8, 0.05, -4.6), Vector3(x, 0.02, -2.2), Vector3(x * 1.15, 0.03, -0.75), Vector3(x * 1.3, 0.24, -0.10)]
		for k in 4:
			var u := (k + 1) / 4.0
			pts.append(Vector3(x * (1.3 + 0.55 * u) + 0.16 * sin(u * 4.0 + swing) * u, 0.24 + tall * u, 0.04 - 0.08 * u))
		st.append_from(Sculpt.tube(pts, [thick, thick, thick * 1.05, thick, thick * 0.8, thick * 0.55, thick * 0.32, 0.008] as Array[float], 60 + kind * 7 + i, 7, 0.16), 0, Transform3D())
		var at := pts[5]
		var way := 1.0 if rng.randf() < 0.5 else -1.0
		var fork: Array[Vector3] = [at]
		for k in 3:
			var u := (k + 1) / 3.0
			fork.append(at + Vector3(way * (0.26 * u + 0.05 * sin(u * 5.0)), 0.40 * tall * u, -0.03 * u))
		st.append_from(Sculpt.tube(fork, [thick * 0.55, thick * 0.40, thick * 0.22, 0.006] as Array[float], 90 + kind * 7 + i, 5, 0.16), 0, Transform3D())
	return st.commit()



## A unit column (height 1, centred): great roots grown down to the floor, winding round
## each other, apart at the waist and spread out where they grip the rock.
## `tall`: for long drops, where a plain stretch would pull them straight as cables. These
## sway from side to side, part, cross over and swell on the way.
static func _column_mesh(tall := false) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 64 if tall else 30
	var sides := 9
	var base := 0
	for i in 9:
		var thick := i < 5
		var turn := TAU * i / 5.0 + rng.randf_range(-0.3, 0.3)
		var wind := (2.6 if thick else -3.6) + rng.randf_range(-0.5, 0.5)
		var wander := rng.randf_range(2.0, 4.0)
		var fat := rng.randf_range(0.26, 0.36) if thick else rng.randf_range(0.07, 0.12)
		for n in rows + 1:
			var u := 2.0 * n / rows - 1.0
			var a := turn + wind * u * 0.5 + 0.25 * sin(u * wander + i)
			var into := 1.0 - 0.7 * smoothstep(0.84, 1.0, absf(u))  # the ends go into the rock, never past it
			var away := ((0.36 if thick else 0.62) + 0.46 * pow(absf(u), 2.8) + 0.07 * sin(u * wander * 1.7 + i * 2.0)) * into
			var mid := Vector3(cos(a) * away, u * 0.5, sin(a) * away)
			var rad := fat * (0.86 + 0.30 * u * u + 0.10 * sin(u * 11.0 + i * 1.3)) * into
			if tall:
				var free := 1.0 - pow(absf(u), 3.0)
				a += (3.4 if thick else -4.6) * u + 0.7 * sin(u * 6.0 + i * 2.1)
				away *= 1.0 + free * (0.35 + 0.65 * sin(u * 5.2 + i * 1.9))
				mid = Vector3(cos(a) * away + free * (0.55 * sin(u * 4.3 + 0.6) + 0.22 * sin(u * 9.7)), u * 0.5, sin(a) * away + free * 0.4 * sin(u * 3.7 + 2.0))
				rad *= 0.80 + 0.32 * sin(u * 7.3 + i * 2.7) * free + 0.25 * u * u
			for s in sides + 1:
				var b := TAU * (s % sides) / sides
				var out := Vector3(cos(b), 0.0, sin(b))
				st.set_normal(out)
				st.add_vertex(mid + out * rad * (1.0 + 0.12 * sin(b * 3.0 + u * 6.0)))
		for n in rows:
			for s in sides:
				var p := base + n * (sides + 1) + s
				var q := p + sides + 1
				for v: int in [p, p + 1, q, p + 1, q + 1, q]:
					st.add_index(v)
		base += (rows + 1) * (sides + 1)
	return st.commit()


func _put_rock(sets: Array, rng: RandomNumberGenerator, base: Vector3, s: float) -> void:
	var sc := Vector3(s * rng.randf_range(0.9, 1.5), s * rng.randf_range(0.55, 0.95), s * rng.randf_range(0.9, 1.4))
	var b := Basis().rotated(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(sc)
	(sets[rng.randi() % sets.size()] as Array).append(Transform3D(b, base + Vector3(0.0, sc.y * 0.22, 0.0)))


## A lumpy unit boulder (about 1 m across), flattened underneath.
static func _boulder_mesh(seed_val: int) -> ArrayMesh:
	var sph := SphereMesh.new()
	sph.radius = 0.5
	sph.height = 1.0
	sph.radial_segments = 12
	sph.rings = 7
	var arr := sph.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var noise := FastNoiseLite.new()
	noise.seed = seed_val
	noise.frequency = 1.6
	for i in verts.size():
		var v := verts[i]
		var n := v.normalized()
		v += n * noise.get_noise_3dv(n * 2.0) * 0.16
		v.y = maxf(v.y, -0.22)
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


## A unit stalagmite (base radius 1, height 1, base at y = 0), fluted like the stalactites.
static func _stalagmite_mesh() -> ArrayMesh:
	# Dripstone: it grew in tiers, each spilling a little over the one below.
	return Sculpt.sheet(30, 22, func(u: float, v: float) -> Vector3:
		var ang := v * TAU
		var tier := fposmod(u * 2.6 + 0.22 * sin(ang + 0.7) + 0.10 * sin(ang * 3.0), 1.0)
		var r := (0.70 * pow(1.0 - u, 0.72) + 0.42 * pow(1.0 - u, 5.0)) * 0.80
		r *= 0.93 + 0.11 * smoothstep(0.0, 0.55, tier) - 0.10 * smoothstep(0.72, 1.0, tier)
		r *= 1.0 + (0.12 * sin(ang * 3.0 + u * 3.0) + 0.10 * sin(ang * 7.0 + u * 2.0)) * (1.0 - u * 0.5)
		return Vector3(cos(ang) * r + 0.16 * sin(u * 3.6) * u, u, sin(ang) * r),
		func(_u: float, _v: float) -> Color: return Color.WHITE, true)


## Where fallen trunks lie, as (left end, right end, floor): no dripstone grows through them.
var _logs: Array[Vector3] = []


## Gnarled mossy fallen root-logs lying behind the play line on flat floors, with glowing shelf-fungi.
func _add_logs(rng: RandomNumberGenerator, moss_mat: Material, fronds: Array[Transform3D], glow: Array[float]) -> void:
	var bark := Sculpt.hide({"dark": Color("131c28"), "light": Color("46586a"), "sheen": Color("6d9cb4"),
		"gloss": 0.12, "detail": 1.5, "moss": 0.95})

	var conk_mat := flora_mat(Color(0.20, 0.34, 0.34), 0.35, 0.4, 0.3)

	var conk_mesh := CylinderMesh.new()
	conk_mesh.top_radius = 0.15
	conk_mesh.bottom_radius = 0.06
	conk_mesh.height = 0.045
	conk_mesh.radial_segments = 8

	for r in _h:
		var c := 0
		while c < _w:
			if not (_air(c, r) and solid(c, r + 1)):
				c += 1
				continue
			var c0 := c
			while c < _w and _air(c, r) and solid(c, r + 1) and _air(c, r - 1):
				c += 1
			var run := c - c0
			c += 1
			if run < 4 or rng.randf() > 0.4:
				continue
			var fy := Y_TOP - (r + 1) * CELL
			var lng := minf(run * CELL - 1.2, rng.randf_range(3.4, 6.2))
			var rad := rng.randf_range(0.36, 0.56)
			var x := X0 + (c0 + run * 0.5) * CELL + rng.randf_range(-1.0, 1.0)
			var log_node := Node3D.new()
			log_node.position = Vector3(x, fy + rad * 0.62, rng.randf_range(-2.35, -1.65))
			log_node.rotation = Vector3(0.0, rng.randf_range(-0.22, 0.22), rng.randf_range(-0.05, 0.05))
			var trunk := MeshInstance3D.new()
			trunk.mesh = _make_gnarled_log(rad, lng, x)
			trunk.material_override = bark
			trunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			log_node.add_child(trunk)

			# Tiny glowing shelf-fungi brackets clinging to the camera-facing side of the bark!
			for f_i in rng.randi_range(2, 4):
				var fk := MeshInstance3D.new()
				fk.mesh = conk_mesh
				fk.material_override = conk_mat
				var sc := rng.randf_range(0.75, 1.35)
				fk.scale = Vector3(sc * 1.25, sc, sc * 0.85)
				fk.position = Vector3(rng.randf_range(-lng * 0.36, lng * 0.36), rng.randf_range(-rad * 0.1, rad * 0.35), rad * 0.82)
				fk.rotation = Vector3(0.18, rng.randf_range(-0.3, 0.3), rng.randf_range(-0.15, 0.15))
				fk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				log_node.add_child(fk)

			add_child(log_node)
			_logs.append(Vector3(x - lng * 0.5 - 0.3, x + lng * 0.5 + 0.3, fy))
			for k in 3:
				_clump(fronds, glow, rng, log_node.position + Vector3(rng.randf_range(-lng * 0.4, lng * 0.4), rad * 0.78, 0.0), rng.randf_range(0.5, 0.85))


## A fallen trunk along x: bowed and swollen at the root end, torn at both ends, with
## broken limbs.
func _make_gnarled_log(rad: float, lng: float, salt: float) -> ArrayMesh:
	var rnd := RandomNumberGenerator.new()
	rnd.seed = int(salt * 97.0)
	var pts: Array[Vector3] = []
	var radii: Array[float] = []
	for i in 9:
		var u := i / 8.0
		pts.append(Vector3((u - 0.5) * lng, rad * (0.16 * sin(u * 5.0 + salt) - 0.10 * sin(u * PI)), 0.12 * sin(u * 4.4 + salt)))
	for i in 17:
		var u := i / 16.0
		var body := lerpf(1.18, 0.74, u) + 0.09 * sin(u * 17.0 + salt)
		radii.append(rad * body * (0.42 if i == 0 or i == 16 else 1.0))
	var st := SurfaceTool.new()
	st.append_from(Sculpt.tube(pts, radii, int(absf(salt)) + 3, 16, 0.12), 0, Transform3D())
	# Splinters where it tore.
	for k in 12:
		var side := -1.0 if k % 2 == 0 else 1.0
		var end := pts[0] if side < 0.0 else pts[8]
		var ang := k * 1.05 + rnd.randf() * 0.5
		var r := rad * (0.86 if side < 0.0 else 0.56) * rnd.randf_range(0.45, 1.0)
		var at := end + Vector3(-side * 0.16, sin(ang) * r, cos(ang) * r)
		var out := Vector3(side * rnd.randf_range(0.28, 0.62), sin(ang) * 0.05, cos(ang) * 0.05)
		st.append_from(Sculpt.tube([at, at + out * 0.6, at + out], [rad * 0.24, rad * 0.15, 0.008], k + 1, 6, 0.09), 0, Transform3D())
	# Limbs snapped short.
	for k in 3:
		var u := rnd.randf_range(0.18, 0.86)
		var from := pts[int(u * 8.0)]
		var ang := rnd.randf_range(0.5, 2.4)
		var lean := rnd.randf_range(0.45, 1.05) * (-1.0 if rnd.randf() < 0.35 else 1.0)
		var out := Vector3(lean, sin(ang) * 0.85, cos(ang) * 0.6) * rad * rnd.randf_range(1.3, 1.9)
		var bent := from + out + Vector3(lean * 0.22, -0.05, 0.0)
		# Snapped, not grown to a point: thick to the end, with a splinter or two.
		st.append_from(Sculpt.tube([from, from + out * 0.55 + Vector3(0.0, 0.05, 0.0), bent], [rad * 0.36, rad * 0.23, rad * 0.17], k + 20, 8, 0.16), 0, Transform3D())
		st.append_from(Sculpt.tube([bent - out * 0.12, bent + out * 0.10, bent + out * 0.24], [rad * 0.14, rad * 0.07, 0.006], k + 40, 6, 0.10), 0, Transform3D())
	return st.commit()


## Delicate arching bioluminescent cave bell-flowers nestled behind the play line.
func _add_bell_flowers(rng: RandomNumberGenerator) -> void:
	var stems: Array[Transform3D] = []
	var bells_cyan: Array[Transform3D] = []
	var bells_violet: Array[Transform3D] = []
	for r in _h:
		for c in _w:
			if not (_air(c, r) and solid(c, r + 1)):
				continue
			if rng.randf() > 0.22:
				continue
			var p := cell_center(c, r)
			var fy := Y_TOP - (r + 1) * CELL
			var zone := WorldZone.zone_at(p)
			var use_violet: bool = String(zone.id) in ["fungal", "spore_shaft", "abyss", "void_sanctum"]
			var cluster_n := rng.randi_range(1, 3)
			var base_x := p.x + rng.randf_range(-0.75, 0.75)
			var base_z := rng.randf_range(-2.2, -1.05)
			for i in cluster_n:
				var h := rng.randf_range(0.48, 0.96)
				var dir_s := -1.0 if rng.randf() < 0.5 else 1.0
				var root := Vector3(base_x + rng.randf_range(-0.25, 0.25), fy - 0.02, base_z + rng.randf_range(-0.2, 0.2))
				var b_stem := Basis().rotated(Vector3.UP, rng.randf_range(-0.4, 0.4)).scaled(Vector3(dir_s * h * 0.55, h, h * 0.55))
				var xf := Transform3D(b_stem, root)
				stems.append(xf)
				# Three bells hang from the arch, smaller toward its end.
				var size := rng.randf_range(0.075, 0.115)
				for k in 3:
					var t := 0.58 + 0.21 * k
					var small := size * (1.0 - 0.2 * k)
					var b_bell := Basis().rotated(Vector3.FORWARD, -dir_s * (0.12 + 0.14 * k)).scaled(Vector3.ONE * small)
					var hang := Transform3D(b_bell, xf * _flower_arch(t) + Vector3(0.0, -small * 0.62, 0.02))
					if use_violet:
						bells_violet.append(hang)
					else:
						bells_cyan.append(hang)

	var stem_mat := flora_mat(Color(0.045, 0.14, 0.10), 0.2)
	_multimesh(_flower_stem_mesh(), stem_mat, stems, [])

	var bell_mesh := _flower_bell_mesh()
	var cyan_mat := flora_mat(Color(0.20, 0.52, 0.55), 0.75, 0.3)
	_multimesh(bell_mesh, cyan_mat, bells_cyan, [])

	var violet_mat := flora_mat(Color(0.42, 0.22, 0.62), 0.75, 0.3)
	_multimesh(bell_mesh, violet_mat, bells_violet, [])


## The line a bell-flower's stem follows, root to end.
func _flower_arch(t: float) -> Vector3:
	return Vector3(t * t * 0.65, sin(t * PI * 0.62) * 0.95 - t * t * 0.08, 0.0)


func _flower_stem_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 10
	for i in segs:
		var t0 := float(i) / float(segs)
		var t1 := float(i + 1) / float(segs)
		var p0 := _flower_arch(t0)
		var p1 := _flower_arch(t1)
		var w0 := lerpf(0.042, 0.016, t0)
		var w1 := lerpf(0.042, 0.016, t1)
		st.set_normal(Vector3.BACK)
		st.add_vertex(p0 + Vector3(-w0, 0, 0))
		st.add_vertex(p0 + Vector3(w0, 0, 0))
		st.add_vertex(p1 + Vector3(w1, 0, 0))
		st.add_vertex(p0 + Vector3(-w0, 0, 0))
		st.add_vertex(p1 + Vector3(w1, 0, 0))
		st.add_vertex(p1 + Vector3(-w1, 0, 0))
	st.generate_normals()
	return st.commit()


## A round little bell with a drawn-in waist and six petal tips curling outward.
func _flower_bell_mesh() -> ArrayMesh:
	return Sculpt.sheet(8, 18, func(u: float, v: float) -> Vector3:
		var a := v * TAU
		var lip := smoothstep(0.72, 1.0, u)
		var petal := 0.5 + 0.5 * cos(a * 6.0)
		var r := 0.78 * pow(sin(minf(u / 0.62, 1.0) * PI * 0.5), 0.62) - 0.07 * smoothstep(0.55, 0.8, u) + lip * (0.16 + 0.24 * petal)
		return Vector3(cos(a) * r, 0.62 - 1.25 * u + lip * 0.16 * petal, sin(a) * r),
		func(_u: float, _v: float) -> Color: return Color.WHITE, true)


## Purely decorative biome-signature flora (zero collision, always behind the play line).
func _add_biome_flora(rng: RandomNumberGenerator) -> void:
	var stems: Array[Transform3D] = []
	var caps_pink: Array[Transform3D] = []
	var caps_cyan: Array[Transform3D] = []
	var quartz: Array[Transform3D] = []
	for r in _h:
		for c in _w:
			if not (_air(c, r) and solid(c, r + 1)):
				continue
			var p := cell_center(c, r)
			var zid: String = String(WorldZone.zone_at(p).id)
			var fy := Y_TOP - (r + 1) * CELL
			if (zid == "fungal" or zid == "spore_shaft") and rng.randf() < 0.34:
				var bx := p.x + rng.randf_range(-0.8, 0.8)
				var bz := rng.randf_range(-2.3, -1.1)
				for i in rng.randi_range(3, 5):
					var sc := rng.randf_range(0.14, 0.34)
					var lean := rng.randf_range(-0.35, 0.35)
					var root := Vector3(bx + rng.randf_range(-0.32, 0.32), fy - 0.01, bz + rng.randf_range(-0.25, 0.25))
					var b := Basis().rotated(Vector3.FORWARD, lean).scaled(Vector3.ONE * sc * 2.4)
					stems.append(Transform3D(b, root))
					var cap_pos := root + b * Vector3(0.0, 0.62, 0.0)
					var cb := Basis().rotated(Vector3.FORWARD, lean).scaled(Vector3.ONE * sc * 2.4)
					if rng.randf() < 0.7:
						caps_pink.append(Transform3D(cb, cap_pos))
					else:
						caps_cyan.append(Transform3D(cb, cap_pos))
			elif (zid == "spire" or zid == "frost_tower" or zid == "prism" or zid == "star_dome") and rng.randf() < 0.30:
				for i in rng.randi_range(2, 4):
					var sc := rng.randf_range(0.5, 1.2)
					var root := Vector3(p.x + rng.randf_range(-0.9, 0.9), fy - 0.02, rng.randf_range(-2.3, -1.2))
					var b := Basis().rotated(Vector3.FORWARD, rng.randf_range(-0.45, 0.45)).scaled(Vector3(sc, sc, sc))
					quartz.append(Transform3D(b, root))

	var stem_mat := flora_mat(Color(0.12, 0.11, 0.20), 0.3, 0.45, 0.4)
	_multimesh(_mini_stem_mesh(), stem_mat, stems, [])

	var cap_mesh := _mini_cap_mesh()
	var pink_mat := flora_mat(Color(0.36, 0.13, 0.52), 0.6, 0.3)
	_multimesh(cap_mesh, pink_mat, caps_pink, [])
	var cyan_mat := flora_mat(Color(0.12, 0.30, 0.50), 0.6, 0.35)
	_multimesh(cap_mesh, cyan_mat, caps_cyan, [])

	var q_mat := Sculpt.facet(Color(0.42, 1.1, 1.35), 0.5)
	_multimesh(FX.crystal_prism(0.09, 0.55), q_mat, quartz, [])


func _mini_stem_mesh() -> ArrayMesh:
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.045
	cyl.bottom_radius = 0.08
	cyl.height = 0.6
	cyl.radial_segments = 6
	cyl.rings = 1
	var arr := cyl.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		var sv := verts[i]
		sv.y += 0.3
		verts[i] = sv
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TANGENT] = null
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _mini_cap_mesh() -> ArrayMesh:
	var sph := SphereMesh.new()
	sph.radius = 0.22
	sph.height = 0.26
	sph.radial_segments = 10
	sph.rings = 5
	var arr := sph.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		var v := verts[i]
		if v.y < 0.0:
			v.y *= 0.25
		var ang := atan2(v.z, v.x)
		var sc := 1.0 + 0.06 * sin(ang * 6.0)
		v.x *= sc
		v.z *= sc
		verts[i] = v
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TANGENT] = null
	var st := SurfaceTool.new()
	var tmp := ArrayMesh.new()
	tmp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	st.create_from(tmp, 0)
	st.generate_normals()
	return st.commit()


func _mist_ribbon(pos: Vector3, size: Vector2, col: Color, seed_off: float) -> void:
	var quad := QuadMesh.new()
	quad.size = size
	var mat := ShaderMaterial.new()
	mat.shader = MIST_SHADER
	mat.set_shader_parameter("mist_color", col)
	mat.set_shader_parameter("seed_offset", seed_off)
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Slow-drifting low-lying mist (decorative only, no collision).
func _add_cave_mist() -> void:
	var last_x := {"~": -999.0, "fungal": -999.0, "abyss": -999.0, "amber": -999.0, "frost": -999.0}
	for r in _h:
		for c in _w:
			var p := cell_center(c, r)
			var k := ch(c, r)
			if k == "~" and ch(c, r - 1) != "~":
				if absf(p.x - float(last_x["~"])) > 7.0:
					last_x["~"] = p.x
					_mist_ribbon(Vector3(p.x, p.y + 0.9, -1.1), Vector2(9.0, 2.6), Color(0.30, 0.82, 0.92, 0.14), p.x * 0.31)
					_mist_ribbon(Vector3(p.x + 1.5, p.y + 0.7, 0.9), Vector2(8.0, 2.2), Color(0.30, 0.82, 0.92, 0.10), p.x * 0.17)
			elif _air(c, r) and solid(c, r + 1):
				var zid: String = String(WorldZone.zone_at(p).id)
				var fy := Y_TOP - (r + 1) * CELL
				if (zid == "fungal" or zid == "spore_shaft") and absf(p.x - float(last_x["fungal"])) > 16.0:
					last_x["fungal"] = p.x
					_mist_ribbon(Vector3(p.x, fy + 1.3, -2.8), Vector2(14.0, 3.4), Color(0.62, 0.44, 0.95, 0.20), p.x * 0.23)
				elif (zid == "abyss" or zid == "void_sanctum") and absf(p.x - float(last_x["abyss"])) > 14.0:
					last_x["abyss"] = p.x
					_mist_ribbon(Vector3(p.x, fy + 1.4, -2.6), Vector2(14.0, 3.6), Color(0.28, 0.30, 0.78, 0.20), p.x * 0.19)
				elif zid == "amber_wells" and absf(p.x - float(last_x["amber"])) > 14.0:
					last_x["amber"] = p.x
					_mist_ribbon(Vector3(p.x, fy + 1.35, -2.6), Vector2(13.0, 3.2), Color(0.92, 0.68, 0.30, 0.16), p.x * 0.27)
				elif (zid == "frost_tower" or zid == "star_dome") and absf(p.x - float(last_x["frost"])) > 16.0:
					last_x["frost"] = p.x
					_mist_ribbon(Vector3(p.x, fy + 1.25, -2.6), Vector2(14.0, 3.0), Color(0.55, 0.88, 1.0, 0.14), p.x * 0.29)


## Volumetric diagonal cave ceiling light shafts streaming into sanctuaries & vaulted halls.
func _add_light_shafts() -> void:
	var placed_x: Array[float] = []
	# 1. Sanctuary shafts above Healing Springs (B), Relic Shrines (1/2/3), and Sunken Lakes (~).
	for r in _h:
		for c in _w:
			var k := ch(c, r)
			if k != "B" and k != "1" and k != "2" and k != "3" and k != "P" and k != "H":
				continue
			var p := cell_center(c, r)
			var too_close := false
			for px in placed_x:
				if absf(px - p.x) < 12.0:
					too_close = true
					break
			if too_close:
				continue
			placed_x.append(p.x)
			var cy := ceiling_y(c, r)
			var fy := floor_y(c, r)
			var span := maxf(cy - fy + 2.5, 10.0)
			var shaft := LightShaft.new()
			var zone := WorldZone.zone_at(p)
			var zid := String(zone.id)
			if k == "H":
				shaft.color = Color(0.88, 0.94, 0.64, 0.18)
			elif k == "B":
				shaft.color = Color(0.62, 0.96, 0.80, 0.13)
			elif k == "1" or k == "2" or k == "3":
				shaft.color = Color(0.55, 0.92, 1.05, 0.16)
			elif zid == "amber_wells":
				shaft.color = Color(1.0, 0.78, 0.38, 0.14)
			elif zid == "fungal" or zid == "spore_shaft":
				shaft.color = Color(0.76, 0.58, 1.05, 0.12)
			elif zid == "star_dome" or zid == "frost_tower":
				shaft.color = Color(0.66, 0.92, 1.08, 0.14)
			else:
				shaft.color = Color(0.48, 0.86, 1.0, 0.13)
			shaft.length = minf(span + 3.0, 28.0)
			shaft.top_width = 2.2
			shaft.bottom_width = 6.8
			shaft.tilt = 0.18
			shaft.position = Vector3(p.x - shaft.length * shaft.tilt * 0.72, cy + 0.8, -2.2)
			_add(shaft)

	# 2. Ambient background shafts in grand high-ceiling caverns.
	for c in range(6, _w - 6, 11):
		for r in range(3, _h - 4):
			if not (_air(c, r) and solid(c, r - 1)):
				continue
			var cy := Y_TOP - r * CELL
			var fy := floor_y(c, r)
			if cy - fy < 13.0:
				continue
			var p := cell_center(c, r)
			var too_close := false
			for px in placed_x:
				if absf(px - p.x) < 16.0:
					too_close = true
					break
			if too_close:
				continue
			placed_x.append(p.x)
			var zone := WorldZone.zone_at(p)
			var shaft := LightShaft.new()
			shaft.length = minf(cy - fy + 2.0, 26.0)
			shaft.top_width = 2.6
			shaft.bottom_width = 8.4
			shaft.tilt = 0.20
			shaft.motes = 12
			var zid2 := String(zone.id)
			if zid2 == "amber_wells":
				shaft.color = Color(0.98, 0.76, 0.38, 0.11)
			elif zid2 == "fungal" or zid2 == "spore_shaft":
				shaft.color = Color(0.72, 0.56, 1.02, 0.11)
			elif zid2 == "star_dome" or zid2 == "frost_tower":
				shaft.color = Color(0.62, 0.90, 1.08, 0.11)
			else:
				shaft.color = Color(0.46, 0.84, 0.98, 0.11)
			shaft.position = Vector3(p.x, cy + 0.6, -3.6)
			_add(shaft)
			break


func _configure_distance_fades() -> void:
	for root_node in [self, _props]:
		if root_node == null:
			continue
		_apply_light_fade_recursive(root_node)


func _apply_light_fade_recursive(n: Node) -> void:
	if n is OmniLight3D:
		var l := n as OmniLight3D
		l.distance_fade_enabled = true
		l.distance_fade_begin = 38.0
		l.distance_fade_length = 12.0
	for child in n.get_children():
		_apply_light_fade_recursive(child)

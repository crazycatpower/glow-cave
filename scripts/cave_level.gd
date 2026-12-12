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
	var path := Curve3D.new()
	for cell in cells:
		path.add_point(cell_center(cell.x, cell.y) + Vector3(0, 0, -1.0))
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE * 0.64
	var trail := MultiMesh.new()
	trail.transform_format = MultiMesh.TRANSFORM_3D
	trail.use_colors = true
	trail.use_custom_data = flowing
	trail.mesh = mesh
	trail.instance_count = ceili(path.get_baked_length() / 0.72)
	for i in trail.instance_count:
		var point := path.sample_baked(i * 0.72)
		point.x += sin(i * 0.43) * 0.33
		var scale_factor := 1.0 if i % 4 == 0 else 0.42
		if flowing:
			scale_factor *= 1.65
		trail.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * scale_factor), point))
		trail.set_instance_color(i, Color.WHITE)
		if flowing:
			trail.set_instance_custom_data(i,Color(float(i%18)/18.0,0,0))
	var mat := ShaderMaterial.new()
	mat.shader = MOTE_SHADER
	mat.set_shader_parameter("tint", color)
	mat.set_shader_parameter("flowing", flowing)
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
		m.mesh = _smooth_slick_slab(sz, 500 + idx)
		m.material_override = _slick_material()
		m.position = pos
		add_child(m)
		_decorate_slick_slab(m, sz, 500 + idx, open_top, open_bottom)
		return

	var rock := CaveRockScript.new()
	rock.collide = false
	rock.size = sz
	rock.position = pos
	rock.rock_seed = 1000 + idx * 7
	rock.moss = open_top and sz.x >= 2.0
	var gap := _air_below(c, r + rh, cw)
	rock.stalactites = clampi(int(cw / 4), 0, 4) if (open_bottom and gap >= 4) else 0
	rock.stalactite_length = Vector2(0.6, minf(2.4, gap * CELL * 0.3))
	rock.hanging_roots = clampi(int(cw / 2), 0, 6) if open_bottom else 0
	add_child(rock)


var _slick_mat: ShaderMaterial
var _slick_shard_mat: StandardMaterial3D


## Slick crystal rock: dark, glassy, refractive mineral slab with internal Voronoi veins,
## reading cleanly as "slippery crystal wall" without harsh flat-triangle flashes.
func _slick_material() -> ShaderMaterial:
	if _slick_mat == null:
		_slick_mat = ShaderMaterial.new()
		_slick_mat.shader = SLICK_SHADER
	return _slick_mat


func _smooth_slick_slab(sz: Vector3, seed_val: int) -> ArrayMesh:
	var box := BoxMesh.new()
	box.size = sz
	box.subdivide_width = clampi(int(sz.x / 0.8), 3, 28)
	box.subdivide_height = clampi(int(sz.y / 0.8), 3, 28)
	box.subdivide_depth = clampi(int(sz.z / 0.8), 3, 10)
	var arrays := box.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx_arr: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var h := sz * 0.5
	var r := minf(0.55, minf(sz.x, minf(sz.y, sz.z)) * 0.34)
	var inner := h - Vector3(r, r, r)
	var noise := FastNoiseLite.new()
	noise.seed = seed_val
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.28
	var rounded_n := PackedVector3Array()
	rounded_n.resize(verts.size())
	for i in verts.size():
		var v := verts[i]
		var cl := v.clamp(-inner, inner)
		var dv := v - cl
		var n := dv.normalized() if dv.length_squared() > 0.000001 else Vector3.UP
		v = cl + n * r
		rounded_n[i] = n
		var off_track := smoothstep(1.05, 2.2, absf(v.z))
		var und := noise.get_noise_3d(v.x, v.y, v.z) * 0.16 * lerpf(0.2, 1.0, off_track)
		if n.y > 0.6 and off_track < 0.2:
			und = 0.0
		verts[i] = v + n * und
	# Weld smooth normals across box face seams so Voronoi shader facets control shading cleanly.
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	for t in range(0, idx_arr.size(), 3):
		var ia := idx_arr[t]
		var ib := idx_arr[t + 1]
		var ic := idx_arr[t + 2]
		var fn := (verts[ib] - verts[ia]).cross(verts[ic] - verts[ia])
		normals[ia] += fn; normals[ib] += fn; normals[ic] += fn
	var weld := {}
	for i in verts.size():
		var key := Vector3i((verts[i] * 256.0).round())
		weld[key] = weld.get(key, Vector3.ZERO) + normals[i] * (1.0 if normals[i].dot(rounded_n[i]) >= 0.0 else -1.0)
	for i in verts.size():
		var wn: Vector3 = weld[Vector3i((verts[i] * 256.0).round())]
		normals[i] = wn.normalized() if wn.length_squared() > 0.0 else rounded_n[i]
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = null
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Decorative translucent ice-crystal prisms sprouting along the back edges of slick walls (strictly z < -1.3).
func _decorate_slick_slab(parent_mesh: MeshInstance3D, sz: Vector3, seed_val: int, open_top: bool, open_bottom: bool) -> void:
	if _slick_shard_mat == null:
		_slick_shard_mat = FX.crystal_material(Color(0.32, 0.90, 1.08), 0.36, 0.88)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val * 13
	var count := clampi(int((sz.x + sz.y) * 0.45), 2, 10)
	for i in count:
		var rad := rng.randf_range(0.12, 0.26)
		var hgt := rng.randf_range(0.45, 1.15)
		var sh := MeshInstance3D.new()
		sh.mesh = FX.crystal_prism(rad, hgt)
		sh.material_override = _slick_shard_mat
		sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var z_off := rng.randf_range(-2.3, -1.35)
		if sz.y >= sz.x:
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			sh.position = Vector3(side * (sz.x * 0.5 - 0.15), rng.randf_range(-sz.y * 0.42, sz.y * 0.42), z_off)
			sh.rotation = Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(0, TAU), -side * rng.randf_range(0.95, 1.35))
		elif open_top:
			sh.position = Vector3(rng.randf_range(-sz.x * 0.42, sz.x * 0.42), sz.y * 0.5 - 0.12, z_off)
			sh.rotation = Vector3(rng.randf_range(-0.25, 0.25), rng.randf_range(0, TAU), rng.randf_range(-0.35, 0.35))
		elif open_bottom:
			sh.position = Vector3(rng.randf_range(-sz.x * 0.42, sz.x * 0.42), -sz.y * 0.5 + 0.12, z_off)
			sh.rotation = Vector3(PI + rng.randf_range(-0.25, 0.25), rng.randf_range(0, TAU), rng.randf_range(-0.35, 0.35))
		else:
			continue
		parent_mesh.add_child(sh)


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
	for r in _h:
		for c in _w:
			var cut := cut_corner(c, r)
			if cut >= 0:
				_add_slope_rock(c, r, cut, n)
				n += 1


## Does the cell across side `side` of (c, r) present a full rock face to it?
func _neighbor_full(c: int, r: int, side: int) -> bool:
	var nb := Vector2i(c, r) + SIDE_STEP[side]
	return side_full(nb.x, nb.y, (side + 2) % 4)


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
const WAYPOSTS := {
	Vector2i(62,38): "← 小浪　↖ 燈芯　阿藤 →",
	Vector2i(51,38): "燈芯 ↗",
	Vector2i(68,46): "↙ 地脈之心",
}


func _build_wayposts() -> void:
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color("243442")
	var trim := StandardMaterial3D.new()
	trim.albedo_color = Color("b18750")
	trim.metallic = 0.45
	trim.emission_enabled = true
	trim.emission = Color("674624")
	for cell: Vector2i in WAYPOSTS:
		var post := Node3D.new()
		post.position = cell_center(cell.x,cell.y) + Vector3(0,-CELL*0.5,-0.85)
		_add(post)
		var label := Label3D.new()
		label.text = WAYPOSTS[cell]
		label.font_size = 48
		label.pixel_size = 0.012
		label.modulate = Color("ffdfa0")
		label.outline_size = 5
		label.position = Vector3(0,1.52,0.25)
		post.add_child(label)
		var w := label.text.length() * 0.59 + 0.48
		for part in [[0.32,1.55,0.3,0.59,stone],[0.87,0.44,0.64,0.15,stone],
				[w,1.06,0.34,1.52,trim],[w-0.12,0.92,0.44,1.52,stone]]:
			var piece := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(part[0],part[1],part[2])
			piece.mesh = box
			piece.position.y = part[3]
			piece.material_override = part[4]
			post.add_child(piece)

const RELICS := {
	"1": {"id": "ceiling", "title": "倒 掛 黏 附",
		"sub": "「當大地被深淵與荊棘吞沒，真正的行者學會向著穹頂行走。」\n黏液變得更濃稠：現在連天花板也能倒掛爬行", "color": Color(0.78, 0.48, 1.45)},
	"2": {"id": "elastic", "title": "彈 性 身 軀",
		"sub": "彈性型態（按 2 切換）：撞到東西會彈開；按住空白鍵貼上表面蓄力、放開彈射", "color": Color(0.35, 1.4, 1.55)},
	"3": {"id": "assimilate", "title": "同 化",
		"sub": "「欲驅散長夜，必先將星芒納入體內，親手消融阻擋前路的濁影。」\n靠近發光結晶或暗影膜按 J 吸收：結晶讓你發光，暗影膜會被溶解", "color": Color(1.4, 1.25, 0.55)},
}

# Several tablets share a biome. Use the stone's cell for each keeper's message.
const SPRING_NOTES := {
	Vector2i(68,38): "「以前，泉口能聽見三種聲音。西邊的槳，北邊的鐘，東邊的鼓。\n每響起一聲，井底就會回應一下。」",
	Vector2i(60,46): "「閘門只聽得懂泉螢的聲音。帶牠們回來，三條支流就又能流進這口井。」",
	Vector2i(59,62): "「地脈之心睡前請我答應牠一件事。\n『要是孩子們回來了，記得叫醒我。』」",
	Vector2i(72,62): "「我在井底數過三十六顆光點。每找回十二顆，胸口就多一聲心跳。」",
	Vector2i(56,10): "「敲三下，等一等。要是還有第四聲，\n那就是燈芯在東邊的鐘樓回答你。」",
	Vector2i(41,20): "「井裡的燈每熄一盞，燈芯就把自己的火分出去一點。\n最後兩盞，我替牠藏在這裡了。」",
	Vector2i(78,12): "「當年提燈人爬左井上班，從右井滑回家。\n燈芯會替最後離開的人開閘。」",
	Vector2i(44,38): "「渡船還會來的。等它靠岸，或用觸手抓住頭頂的石梁。」",
	Vector2i(8,45): "「最後一班船，小浪沒上去。牠說，還有一滴水不會游泳。」",
	Vector2i(32,53): "「船沉的時候，小浪把兩盞舷燈繫在一起。\n一盞照水底，一盞照回去的路。」",
	Vector2i(80,38): "「阿藤把菇傘當鼓。踩第一下，往上跳。\n踩第二下，伸手抓緊棘床上方的石頂。」",
	Vector2i(110,39): "「我倒掛著數經過的人。最後一個人走了好久，\n東邊的鼓還在響。原來是我自己的心跳。」",
	Vector2i(108,54): "「我把兩粒發光的種子埋在河床下。\n水回來的那一天，牠們會長成一對傘。」",
}


const LORE_BY_ZONE := {
	"crossroads": "「最初的一滴靈液自泉眼甦醒，\n循著殘存的微光，傾聽地脈失落的低語。」",
	"grotto": "「地脈塌陷之日，清泉倒灌成湖；\n先民將彈躍的技藝留在水岸盡頭，靜候後來者。」",
	"ruins": "「斷裂的石柱曾是通往地表的長階，\n如今只剩水波與螢火，替舊日渡口守夜。」",
	"amber_wells": "「琥珀色的砂岩封存著地底最後的暖意，\n踏過易碎的晶橋時，切莫回頭張望。」",
	"prism": "「工匠以琉璃築起迷宮，試圖折射星穹之光，\n卻在長夜降臨時，將自己也鎖進了萬花筒中。」",
	"star_dome": "「守望者曾在最高處的觀測台仰望岩頂微星，\n記錄每一顆墜向深淵的靈光迴響。」",
	"spire": "「越接近尖塔之巔，靈氣便凝結成冰冷光滑的晶壁；\n唯有學會同化萬物者，方能帶走塔頂的火種。」",
	"frost_tower": "「折返四重的霜晶高塔上不留一絲塵埃，\n那是先民鍛鍊身法、觸碰天穹的試煉場。」",
	"fungal": "「紫霧滲入深谷後，溫馴的巨菇仍記得托起旅人，\n而狂亂滋長的紅棘則在暗處守著舊傷。」",
	"spore_shaft": "「深達百尺的巨菇豎井直通地底暗河，\n順著孢子飄落的方向，便能聽見地心的脈搏。」",
	"conduit": "「古老的晶軌與水渠曾將光脈輸送至四方，\n如今樞紐沉寂，只餘浮石依循舊律往復。」",
	"rail_depths": "「在無人駕駛的浮空晶軌間躍遷，\n下方幽藍的暗湖正映照著歸途。」",
	"abyss": "「沉鬱暗影自裂隙湧出，吞沒了光與姓名；\n唯有懷抱微光前來者，能看清石上的刻痕。」",
	"void_sanctum": "「萬千靈光終將匯歸地脈之心。\n當失落的迴響重聚，長夜亦將化作群星。」",
}


func _build_props() -> void:
	var done := {}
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
					gc.crystal_color = Color(0.78, 0.50, 1.05) if (zid_c == "fungal" or zid_c == "spore_shaft" or zid_c == "void_sanctum") else Color(0.35, 0.85, 1.0)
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
					sh.title = spec.title
					sh.subtitle = spec.sub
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
					var zid_p := String(zone.id)
					cp.platform_color = Color(0.95, 0.72, 0.32) if zid_p == "amber_wells" else (Color(0.72, 0.48, 1.0) if (zid_p == "fungal" or zid_p == "spore_shaft") else Color(0.36, 0.88, 1.02))
					cp.position = Vector3((cell_center(c, r).x + cell_center(c1, r).x) * 0.5, Y_TOP - r * CELL - 0.45, 0.0)
					_add(cp)
				"-":
					var mp_h := MovingPlatform.new()
					mp_h.size = Vector3(4.4, 1.0, 3.8)
					mp_h.travel.x = 6.8 if map_path == "res://levels/cave_map.txt" else 5.2
					mp_h.phase_offset = float((c * 3 + r) % 6) * 1.05
					mp_h.position = p
					_add(mp_h)
				"|":
					var mp_v := MovingPlatform.new()
					mp_v.size = Vector3(4.2, 1.0, 3.8)
					var lift := map_path == "res://levels/cave_map.txt"
					mp_v.travel = Vector3(0.0, 22.75 if lift else 5.6, 0.0)
					mp_v.speed = 0.39 if lift else 0.84
					mp_v.phase_offset = -PI * 0.5 if lift else float((c + r * 3) % 6) * 1.05
					mp_v.position = p
					_add(mp_v)
				"t":
					var tab := LoreTablet.new()
					var zid_t := String(zone.id)
					tab.tablet_id = "lore_%s_%d_%d" % [zid_t, c, r]
					tab.name = tab.tablet_id
					tab.lore_text = String(LORE_BY_ZONE.get(zid_t, LORE_BY_ZONE["crossroads"]))
					if map_path == "res://levels/cave_map.txt":
						tab.lore_text = SPRING_NOTES.get(Vector2i(c, r), tab.lore_text)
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
					chest.position = Vector3(p.x, floor_y(c, r), -0.3)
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
	var root_mat := StandardMaterial3D.new()
	root_mat.albedo_color = Color(0.075, 0.115, 0.13)
	root_mat.roughness = 0.92
	root_mat.rim_enabled = true
	root_mat.rim = 0.45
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
	var bulb_mat := StandardMaterial3D.new()
	bulb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bulb_mat.albedo_color = Color(0.55, 1.3, 1.25)
	_multimesh(bulb, bulb_mat, bulbs, [])


func _moss_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.09, 0.25, 0.24)
	m.roughness = 0.92
	m.emission_enabled = true
	m.emission = Color(0.14, 0.46, 0.42)
	m.emission_energy_multiplier = 0.20
	m.rim_enabled = true
	m.rim = 0.65
	m.rim_tint = 0.35
	m.backlight_enabled = true
	m.backlight = Color(0.18, 0.46, 0.42)
	return m


## Gracefully curving, tapering hanging root / moss strand (extends from y = 0 down to y = -1).
func _curved_root_mesh(r_top: float, r_bot: float, curve_x: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 6
	for i in segs:
		var t0 := float(i) / float(segs)
		var t1 := float(i + 1) / float(segs)
		var x0 := sin(t0 * PI * 0.85) * curve_x * 0.6 + t0 * t0 * curve_x
		var x1 := sin(t1 * PI * 0.85) * curve_x * 0.6 + t1 * t1 * curve_x
		var w0 := lerpf(r_top, r_bot, t0)
		var w1 := lerpf(r_top, r_bot, t1)
		st.set_normal(Vector3(0, 0, 1))
		st.add_vertex(Vector3(x0 - w0, -t0, 0.0))
		st.add_vertex(Vector3(x0 + w0, -t0, 0.0))
		st.add_vertex(Vector3(x1 + w1, -t1, 0.0))
		st.add_vertex(Vector3(x0 - w0, -t0, 0.0))
		st.add_vertex(Vector3(x1 + w1, -t1, 0.0))
		st.add_vertex(Vector3(x1 - w1, -t1, 0.0))
	st.generate_normals()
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


## One fern frond: a tapering strip that arcs over. UV.y = 1 at the root, 0 at the tip
## (what the grass shader expects for sway and colour).
func _frond_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 6
	var pts: Array[Vector3] = []
	var widths: Array[float] = []
	for i in segs + 1:
		var t := float(i) / segs
		var ang := t * 1.25
		pts.append(Vector3(0.0, sin(ang) * 0.75, (1.0 - cos(ang)) * 0.75 + t * 0.25))
		widths.append(0.16 * sin(PI * (0.15 + 0.85 * t)) + 0.02 * (1.0 - t))
	for i in segs:
		var a := pts[i]
		var b := pts[i + 1]
		var wa := widths[i]
		var wb := widths[i + 1]
		var ua := 1.0 - float(i) / segs
		var ub := 1.0 - float(i + 1) / segs
		st.set_normal(Vector3(0, 1, 0))
		st.set_uv(Vector2(0, ua)); st.add_vertex(a + Vector3(-wa, 0, 0))
		st.set_uv(Vector2(1, ua)); st.add_vertex(a + Vector3(wa, 0, 0))
		st.set_uv(Vector2(1, ub)); st.add_vertex(b + Vector3(wb, 0, 0))
		st.set_uv(Vector2(0, ua)); st.add_vertex(a + Vector3(-wa, 0, 0))
		st.set_uv(Vector2(1, ub)); st.add_vertex(b + Vector3(wb, 0, 0))
		st.set_uv(Vector2(0, ub)); st.add_vertex(b + Vector3(-wb, 0, 0))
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
## cave is tall, and half-buried boulders along the front edge of floors (kept low
## enough never to hide the slime).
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
			if rng.randf() < 0.5 and solid(c, r + 2):
				# Sunk into the slab's front edge: the top stays at the walkway's height.
				var s := rng.randf_range(0.7, 1.4)
				_put_rock(rocks, rng, Vector3(p.x + rng.randf_range(-0.7, 0.7), fy - s * 0.64, rng.randf_range(2.75, 3.25)), s)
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
	_multimesh(_stalagmite_mesh(), ROCK_MAT, mites, [])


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
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.04
	cyl.bottom_radius = 1.0
	cyl.height = 1.0
	cyl.radial_segments = 9
	cyl.rings = 5
	var arr := cyl.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for k in verts.size():
		var v := verts[k]
		var u := v.y + 0.5  # 0 at the base, 1 at the tip
		var ang := atan2(v.z, v.x)
		var flute := 1.0 + 0.18 * sin(ang * 3.0 + u * 5.0) * (1.0 - u)
		v.x *= flute
		v.z *= flute
		v.y = u
		verts[k] = v
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = null
	arr[Mesh.ARRAY_TANGENT] = null
	var tmp := ArrayMesh.new()
	tmp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var st := SurfaceTool.new()
	st.create_from(tmp, 0)
	st.generate_normals()
	return st.commit()


## Gnarled mossy fallen root-logs lying behind the play line on flat floors, with glowing shelf-fungi.
func _add_logs(rng: RandomNumberGenerator, moss_mat: Material, fronds: Array[Transform3D], glow: Array[float]) -> void:
	var bark := StandardMaterial3D.new()
	bark.albedo_color = Color(0.068, 0.092, 0.115)
	bark.roughness = 0.92
	bark.rim_enabled = true
	bark.rim = 0.48
	bark.rim_tint = 0.35

	var conk_mat := StandardMaterial3D.new()
	conk_mat.albedo_color = Color(0.28, 0.78, 0.72)
	conk_mat.emission_enabled = true
	conk_mat.emission = Color(0.35, 0.96, 0.88)
	conk_mat.emission_energy_multiplier = 0.55
	conk_mat.roughness = 0.4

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
			trunk.rotation.z = PI * 0.5
			trunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			log_node.add_child(trunk)

			# Lush bumpy moss saddle draped across the top of the log.
			for m_i in 3:
				var cap := MeshInstance3D.new()
				var sph := SphereMesh.new()
				sph.radial_segments = 12
				sph.rings = 6
				cap.mesh = sph
				cap.material_override = moss_mat
				var fx_off := (float(m_i) - 1.0) * lng * 0.26
				cap.scale = Vector3(lng * rng.randf_range(0.24, 0.34), rad * rng.randf_range(0.45, 0.65), rad * 1.08)
				cap.position = Vector3(fx_off, rad * 0.52, rng.randf_range(-0.06, 0.06))
				cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				log_node.add_child(cap)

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
			for k in 3:
				_clump(fronds, glow, rng, log_node.position + Vector3(rng.randf_range(-lng * 0.4, lng * 0.4), rad * 0.78, 0.0), rng.randf_range(0.5, 0.85))


func _make_gnarled_log(rad: float, lng: float, salt: float) -> ArrayMesh:
	var cyl := CylinderMesh.new()
	cyl.top_radius = rad * 0.86
	cyl.bottom_radius = rad
	cyl.height = lng
	cyl.radial_segments = 12
	cyl.rings = 10
	var arr := cyl.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		var v := verts[i]
		var u := v.y / maxf(lng, 0.01)  # -0.5..+0.5 along trunk
		var ang := atan2(v.z, v.x)
		var end_flare := 1.0 + 0.28 * pow(absf(u * 2.0), 3.0)
		var ridge := 1.0 + 0.14 * sin(ang * 4.0 + u * 5.0 + salt) + 0.08 * cos(ang * 7.0 - u * 8.0)
		v.x *= end_flare * ridge
		v.z = v.z * end_flare * ridge + sin(u * PI * 1.4 + salt) * 0.12
		verts[i] = v
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TANGENT] = null
	var st := SurfaceTool.new()
	var tmp := ArrayMesh.new()
	tmp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	st.create_from(tmp, 0)
	st.generate_normals()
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
				var tip_pos := xf * Vector3(0.62, 0.84, 0.0)
				var b_bell := Basis().rotated(Vector3.FORWARD, -dir_s * 0.35).scaled(Vector3.ONE * rng.randf_range(0.085, 0.135))
				if use_violet:
					bells_violet.append(Transform3D(b_bell, tip_pos))
				else:
					bells_cyan.append(Transform3D(b_bell, tip_pos))

	var stem_mat := StandardMaterial3D.new()
	stem_mat.albedo_color = Color(0.08, 0.26, 0.24)
	stem_mat.roughness = 0.75
	stem_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_multimesh(_flower_stem_mesh(), stem_mat, stems, [])

	var bell_mesh := _flower_bell_mesh()
	var cyan_mat := StandardMaterial3D.new()
	cyan_mat.albedo_color = Color(0.35, 0.88, 0.95)
	cyan_mat.emission_enabled = true
	cyan_mat.emission = Color(0.45, 1.15, 1.25)
	cyan_mat.emission_energy_multiplier = 0.85
	cyan_mat.roughness = 0.25
	_multimesh(bell_mesh, cyan_mat, bells_cyan, [])

	var violet_mat := StandardMaterial3D.new()
	violet_mat.albedo_color = Color(0.75, 0.45, 0.98)
	violet_mat.emission_enabled = true
	violet_mat.emission = Color(0.95, 0.58, 1.35)
	violet_mat.emission_energy_multiplier = 0.85
	violet_mat.roughness = 0.25
	_multimesh(bell_mesh, violet_mat, bells_violet, [])


func _flower_stem_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 6
	for i in segs:
		var t0 := float(i) / float(segs)
		var t1 := float(i + 1) / float(segs)
		var p0 := Vector3(t0 * t0 * 0.65, sin(t0 * PI * 0.62) * 0.95 - t0 * t0 * 0.08, 0.0)
		var p1 := Vector3(t1 * t1 * 0.65, sin(t1 * PI * 0.62) * 0.95 - t1 * t1 * 0.08, 0.0)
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


func _flower_bell_mesh() -> ArrayMesh:
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.22
	cyl.bottom_radius = 1.0
	cyl.height = 1.15
	cyl.radial_segments = 8
	cyl.rings = 3
	var arr := cyl.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		var v := verts[i]
		var u := clampf(0.5 - v.y / 1.15, 0.0, 1.0)
		var flare := 0.35 + 0.85 * pow(u, 1.6)
		v.x *= flare
		v.z *= flare
		verts[i] = v
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TANGENT] = null
	var st := SurfaceTool.new()
	var tmp := ArrayMesh.new()
	tmp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	st.create_from(tmp, 0)
	st.generate_normals()
	return st.commit()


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

	var stem_mat := StandardMaterial3D.new()
	stem_mat.albedo_color = Color(0.55, 0.60, 0.74)
	stem_mat.emission_enabled = true
	stem_mat.emission = Color(0.45, 0.4, 0.8)
	stem_mat.emission_energy_multiplier = 0.25
	stem_mat.roughness = 0.6
	_multimesh(_mini_stem_mesh(), stem_mat, stems, [])

	var cap_mesh := _mini_cap_mesh()
	var pink_mat := StandardMaterial3D.new()
	pink_mat.albedo_color = Color(0.55, 0.22, 0.75)
	pink_mat.emission_enabled = true
	pink_mat.emission = Color(0.85, 0.42, 1.2)
	pink_mat.emission_energy_multiplier = 0.9
	pink_mat.roughness = 0.3
	_multimesh(cap_mesh, pink_mat, caps_pink, [])
	var cyan_mat := StandardMaterial3D.new()
	cyan_mat.albedo_color = Color(0.2, 0.65, 0.75)
	cyan_mat.emission_enabled = true
	cyan_mat.emission = Color(0.4, 1.1, 1.25)
	cyan_mat.emission_energy_multiplier = 0.9
	cyan_mat.roughness = 0.3
	_multimesh(cap_mesh, cyan_mat, caps_cyan, [])

	var q_mat := FX.crystal_material(Color(0.5, 0.95, 1.1), 0.5, 0.85)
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

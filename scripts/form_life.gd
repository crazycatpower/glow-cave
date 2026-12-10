class_name FormLife
extends Node3D
## Places the species that answer to the slime's three forms, from the map, region
## by region (deterministic, like Fauna):
##   BerryVine  漿果藤  hangs from low ceilings: 彈性 / 硬化 knock berries loose, 同化 them
##   PillBug    球甲蟲  walks the floor on the play line: 硬化 bowls it down slopes
##   SeedFluff  黏絮    drifts over floors: rides the 黏性 slime and is planted by it
## Also keeps the flowers the slime has planted (plant()).

const VINE_ZONES := {
	"crossroads": Color(0.45, 1.4, 0.95),
	"grotto": Color(0.4, 1.3, 1.45),
	"ruins": Color(0.95, 1.4, 0.5),
	"amber_wells": Color(1.6, 0.85, 0.35),
	"fungal": Color(1.4, 0.5, 1.2),
	"spore_shaft": Color(1.45, 0.6, 1.0),
	"abyss": Color(0.8, 0.5, 1.6),
}
const BUG_ZONES := {
	"crossroads": Color(0.45, 1.25, 1.2),
	"prism": Color(0.6, 1.1, 1.6),
	"spire": Color(0.55, 1.25, 1.5),
	"frost_tower": Color(0.75, 1.2, 1.6),
	"conduit": Color(0.35, 1.3, 1.4),
	"rail_depths": Color(0.4, 1.25, 1.35),
	"amber_wells": Color(1.5, 0.95, 0.4),
}
const FLUFF_ZONES := {
	"crossroads": Color(0.8, 1.25, 1.4),
	"grotto": Color(0.7, 1.3, 1.5),
	"ruins": Color(1.1, 1.4, 0.8),
	"fungal": Color(1.3, 0.85, 1.5),
	"spore_shaft": Color(1.4, 0.8, 1.3),
	"star_dome": Color(0.85, 1.0, 1.6),
}
const CAP_VINES := 22
const CAP_BUGS := 16
const CAP_FLUFF := 30
const CAP_SPROUTS := 40

var _lv: CaveLevel
var _rng := RandomNumberGenerator.new()
var _sprouts: Array[Node3D] = []
var vines: Array[BerryVine] = []
var bugs: Array[PillBug] = []
var fluff: Array[SeedFluff] = []


func build(level: CaveLevel) -> void:
	_lv = level
	_rng.seed = 7171
	_vines()
	_bugs()
	_fluff()


func _zone_col(table: Dictionary, p: Vector3) -> Variant:
	return table.get(String(WorldZone.zone_at(p).id))


## Free floor below / ceiling above: room height in cells (0 if blocked).
func _room_below(c: int, r: int) -> int:
	var h := 0
	while _lv.is_air(c, r + h) and h < 12:
		h += 1
	return h if _lv.solid(c, r + h) else 0


## Candidates from the map, shuffled (seeded) so the caps spread them over every
## region rather than filling up from the top of the map; kept `gap` apart.
func _pick(cands: Array, cap: int, gap: float) -> Array:
	for i in range(cands.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp = cands[i]
		cands[i] = cands[j]
		cands[j] = tmp
	var out := []
	for cand in cands:
		if out.size() >= cap:
			break
		var p: Vector3 = cand[0]
		var ok := true
		for q in out:
			if (q[0] as Vector3).distance_to(p) < gap:
				ok = false
				break
		if ok:
			out.append(cand)
	return out


func _near_char(c: int, r: int, k: String, reach: int) -> bool:
	for dc in range(-reach, reach + 1):
		for dr in range(-1, 2):
			if _lv.ch(c + dc, r + dr) == k:
				return true
	return false


func _vines() -> void:
	var cands := []
	for r in _lv._h:
		for c in _lv._w:
			if not (_lv.is_air(c, r) and _lv.solid(c, r - 1) and not _lv.is_slope(c, r - 1)):
				continue
			var h := _room_below(c, r)
			if h < 3 or h > 4 or _near_char(c, r, "v", 2):
				continue  # (keep clear of shade bat roosts)
			var p := _lv.cell_center(c, r)
			var col: Variant = _zone_col(VINE_ZONES, p)
			if col == null:
				continue
			var top := _lv.ceiling_y(c, r)
			var x := p.x + _rng.randf_range(-0.5, 0.5)
			cands.append([Vector3(x, top, 0.0), col, top - _lv.floor_y(c, r)])
	for cand in _pick(cands, CAP_VINES, 9.0):
		var v := BerryVine.new()
		v.length = clampf(cand[2] - 1.3, 1.5, 6.0)
		v.color = cand[1]
		v.position = (cand[0] as Vector3) + Vector3(0.0, 0.15, -0.25)
		add_child(v)
		vines.append(v)


func _bugs() -> void:
	var cands := []
	for r in _lv._h:
		var c := 0
		while c < _lv._w:
			if not (_lv.is_air(c, r) and _lv.solid(c, r + 1)):
				c += 1
				continue
			var c0 := c
			while c < _lv._w and _lv.is_air(c, r) and _lv.solid(c, r + 1):
				c += 1
			if c - c0 < 4:
				continue
			var x0 := CaveLevel.X0 + c0 * CaveLevel.CELL
			var x1 := CaveLevel.X0 + c * CaveLevel.CELL
			var fy := CaveLevel.Y_TOP - (r + 1) * CaveLevel.CELL
			var col: Variant = _zone_col(BUG_ZONES, Vector3((x0 + x1) * 0.5, fy + 1.0, 0.0))
			if col != null:
				cands.append([Vector3(_rng.randf_range(x0 + 1.0, x1 - 1.0), fy, 0.0), col])
	for cand in _pick(cands, CAP_BUGS, 8.0):
		var b := PillBug.new()
		b.color = cand[1]
		b.position = cand[0]
		add_child(b)
		bugs.append(b)


func _fluff() -> void:
	var cands := []
	for r in _lv._h:
		for c in _lv._w:
			if not (_lv.is_air(c, r) and _lv.solid(c, r + 1) and _lv.is_air(c, r - 1)):
				continue
			if not (_lv.is_air(c - 1, r) and _lv.is_air(c + 1, r)) or _lv.ch(c, r) != ".":
				continue
			var p := _lv.cell_center(c, r)
			var col: Variant = _zone_col(FLUFF_ZONES, p)
			if col != null:
				cands.append([Vector3(p.x + _rng.randf_range(-0.5, 0.5), _lv.floor_y(c, r) + 1.0, 0.0), col])
	for cand in _pick(cands, CAP_FLUFF, 6.0):
		var f := SeedFluff.new()
		f.color = cand[1]
		f.position = cand[0]
		add_child(f)
		fluff.append(f)


## A flower the 黏性 slime has planted with seed fluff, at a surface point `at` with
## outward normal `n`. Grows in over a second; the oldest wilt away past the cap.
func plant(at: Vector3, n: Vector3, col: Color) -> void:
	var root := Node3D.new()
	add_child(root)
	var up := n.normalized()
	var side := up.cross(Vector3.BACK).normalized()
	if side.length() < 0.1:
		side = Vector3.RIGHT
	var fwd := side.cross(up).normalized()
	root.global_transform = Transform3D(Basis(side, up, fwd), Vector3(at.x, at.y, _rng.randf_range(0.25, 0.7)))
	var stem_mat := _emissive(Color(0.15, 0.4, 0.32), 0.3)
	var petal_mat := _emissive(col, 1.3)
	var core_mat := _emissive(Color(1.4, 1.35, 0.9), 2.0)
	var hgt := _rng.randf_range(0.3, 0.5)
	var stem := CylinderMesh.new()
	stem.top_radius = 0.012
	stem.bottom_radius = 0.02
	stem.height = hgt
	stem.radial_segments = 5
	stem.rings = 1
	_mesh(stem, stem_mat, Vector3(0.0, hgt * 0.5, 0.0), root)
	var head := Node3D.new()
	head.position = Vector3(0.0, hgt, 0.0)
	head.rotation.x = -0.35
	root.add_child(head)
	for i in 5:
		var a := float(i) * TAU / 5.0
		var petal := _mesh(BerryVine._sphere(0.06), petal_mat, Vector3(cos(a) * 0.07, 0.0, sin(a) * 0.07), head)
		petal.scale = Vector3(1.3, 0.35, 0.8)
		petal.rotation.y = -a
	_mesh(BerryVine._sphere(0.035), core_mat, Vector3(0.0, 0.02, 0.0), head)
	root.scale = Vector3.ONE * 0.001
	var tw := root.create_tween()
	tw.tween_property(root, "scale", Vector3.ONE, 1.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_sprouts.append(root)
	if _sprouts.size() > CAP_SPROUTS:
		var old: Node3D = _sprouts.pop_front()
		var tw2 := old.create_tween()
		tw2.tween_property(old, "scale", Vector3.ONE * 0.001, 0.8)
		tw2.tween_callback(old.queue_free)


func _emissive(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r * 0.3, col.g * 0.3, col.b * 0.3)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.roughness = 0.5
	return m


func _mesh(mesh: Mesh, mat: Material, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

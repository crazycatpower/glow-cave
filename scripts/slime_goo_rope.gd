class_name SlimeGooRope
extends Node3D
## The stretch of the tentacle that has wrapped around rock corners. The pseudopod pulled
## out of the body (SlimeVisual) reaches the nearest corner; from there the same goo
## carries on as a round tube hugging each corner it bends around, with a glue blob
## stuck on every corner and a sucker on the end. Drawn in world space.

const SIDES := 8
const STEP := 0.35  # metres per tube ring
const MAX_BLOBS := 10

var _im := ImmediateMesh.new()
var _tube: MeshInstance3D
var _mat := StandardMaterial3D.new()
var _blobs: Array[MeshInstance3D] = []
var _t := 0.0


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_mat.albedo_color = Color(0.07, 0.46, 0.23, 0.9)
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.roughness = 0.08
	_mat.metallic_specular = 0.85
	_mat.clearcoat_enabled = true
	_mat.clearcoat = 0.85
	_mat.clearcoat_roughness = 0.06
	_mat.rim_enabled = true
	_mat.rim = 0.7
	_mat.rim_tint = 0.6
	_mat.emission_enabled = true
	_mat.emission = Color(0.2, 0.85, 0.42)
	_mat.emission_energy_multiplier = 0.3
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_tube = MeshInstance3D.new()
	_tube.mesh = _im
	_tube.material_override = _mat
	_tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_tube)
	var sph := SphereMesh.new()
	sph.radius = 1.0
	sph.height = 2.0
	sph.radial_segments = 12
	sph.rings = 6
	for i in MAX_BLOBS:
		var b := MeshInstance3D.new()
		b.mesh = sph
		b.material_override = _mat
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.visible = false
		add_child(b)
		_blobs.append(b)
	clear()


## Matches the body: 0 sticky jelly, 1 elastic rubber, 2 hardened stone.
func set_form(form_id: int) -> void:
	match form_id:
		1:
			_mat.albedo_color = Color(0.2, 0.72, 0.55, 0.78)
			_mat.emission = Color(0.4, 1.1, 0.8)
		2:
			_mat.albedo_color = Color(0.15, 0.18, 0.19, 1.0)
			_mat.emission = Color(0.15, 0.6, 0.35)
		_:
			_mat.albedo_color = Color(0.07, 0.46, 0.23, 0.9)
			_mat.emission = Color(0.2, 0.85, 0.42)


func clear() -> void:
	_im.clear_surfaces()
	for b in _blobs:
		b.visible = false


## [param pts]: world polyline starting at the first corner the body arm reaches.
## Radius tapers from [param r0] to [param r1]; [param sucker] puts a sucker on the end,
## [param pulse] 0..1 swells it right after gripping.
func draw(pts: PackedVector3Array, r0: float, r1: float, sucker: bool, pulse: float, delta: float) -> void:
	_t += delta
	_im.clear_surfaces()
	for b in _blobs:
		b.visible = false
	if pts.size() < 2:
		return
	var total := 0.0
	for i in pts.size() - 1:
		total += pts[i].distance_to(pts[i + 1])
	if total < 0.02:
		return
	# Resample into evenly spaced rings, keeping every corner point exactly.
	var samples: Array[Vector3] = [pts[0]]
	var dists: Array[float] = [0.0]
	var acc := 0.0
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var seg := a.distance_to(b)
		var n := maxi(1, int(ceil(seg / STEP)))
		for k in range(1, n + 1):
			samples.append(a.lerp(b, float(k) / n))
			dists.append(acc + seg * float(k) / n)
		acc += seg
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var prev_ring: Array[Vector3] = []
	var prev_nrm: Array[Vector3] = []
	for s in samples.size():
		var p := samples[s]
		var fwd: Vector3
		if s == 0:
			fwd = samples[1] - p
		elif s == samples.size() - 1:
			fwd = p - samples[s - 1]
		else:
			fwd = samples[s + 1] - samples[s - 1]
		fwd.z = 0.0
		fwd = fwd.normalized() if fwd.length() > 0.0001 else Vector3.RIGHT
		var side := Vector3(-fwd.y, fwd.x, 0.0)
		var u := dists[s] / total
		var rad := lerpf(r0, r1, u) * (1.0 + 0.07 * sin(_t * 8.0 - dists[s] * 3.0))
		var ring: Array[Vector3] = []
		var nrm: Array[Vector3] = []
		for k in SIDES:
			var ang := TAU * k / SIDES
			var d := side * cos(ang) + Vector3(0.0, 0.0, 1.0) * sin(ang)
			ring.append(p + d * rad)
			nrm.append(d)
		if s > 0:
			for k in SIDES:
				var k2 := (k + 1) % SIDES
				_tri(prev_ring[k], prev_nrm[k], ring[k], nrm[k], ring[k2], nrm[k2])
				_tri(prev_ring[k], prev_nrm[k], ring[k2], nrm[k2], prev_ring[k2], prev_nrm[k2])
		prev_ring = ring
		prev_nrm = nrm
	_im.surface_end()
	# Glue blobs stuck on each corner, plus the sucker on the end.
	var bi := 0
	var along := 0.0
	for i in range(0, pts.size() - 1):
		if bi >= MAX_BLOBS:
			break
		var rr := lerpf(r0, r1, along / total) * 1.45
		_blob(bi, pts[i], Vector3(rr, rr * 0.85, rr))
		bi += 1
		along += pts[i].distance_to(pts[i + 1])
	if sucker and bi < MAX_BLOBS:
		var rs := r1 * (1.9 + 0.9 * pulse)
		_blob(bi, pts[pts.size() - 1], Vector3(rs, rs, rs * 0.8))


func _blob(i: int, p: Vector3, sc: Vector3) -> void:
	_blobs[i].visible = true
	_blobs[i].global_position = p
	_blobs[i].scale = sc


func _tri(a: Vector3, na: Vector3, b: Vector3, nb: Vector3, c: Vector3, nc: Vector3) -> void:
	_im.surface_set_normal(na)
	_im.surface_add_vertex(a)
	_im.surface_set_normal(nb)
	_im.surface_add_vertex(b)
	_im.surface_set_normal(nc)
	_im.surface_add_vertex(c)

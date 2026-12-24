@tool
class_name HazardBramble
extends Node3D
## Gnarled crimson-magenta crystal briar thorns sprouting from a twisted dark root bed:
## touching them pops the slime and triggers a quick respawn.
## Origin = ground contact center.

@export var width := 3.2
@export var thorn_seed := 1
@export var hazard_color := Color(0.92, 0.14, 0.34)

var _sig: Array = []
var _thorn_mat: ShaderMaterial
var _glow: OmniLight3D
var _t := 0.0


func _ready() -> void:
	add_to_group("hazard_thorn")
	_t = float(thorn_seed) * 1.37
	_rebuild()


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		if [width, thorn_seed, hazard_color] != _sig:
			_rebuild()
		return
	_t += delta
	var pulse := 0.88 + 0.14 * sin(_t * 2.35)
	if _thorn_mat:
		_thorn_mat.set_shader_parameter("pulse", pulse)
	if _glow:
		_glow.light_energy = 1.05 * pulse


func _rebuild() -> void:
	_sig = [width, thorn_seed, hazard_color]
	for c in get_children():
		c.queue_free()

	_thorn_mat = ShaderMaterial.new()
	_thorn_mat.shader = preload("res://shaders/bramble.gdshader")
	_thorn_mat.set_shader_parameter("tint", Vector3(hazard_color.r, hazard_color.g, hazard_color.b))
	var rng := RandomNumberGenerator.new()
	rng.seed = thorn_seed
	var st := SurfaceTool.new()

	# Vines that dive in and out of the ground, thorns bristling from every arch.
	var arches := maxi(2, roundi(width / 1.15))
	for lane in 3:
		var z := [0.05, -0.42, 0.42][lane] as float
		for i in arches:
			var span := width / arches
			var x0 := -width * 0.5 + span * i + rng.randf_range(-0.05, 0.12) + (0.18 * span if lane > 0 else 0.0)
			var x1 := minf(x0 + span * rng.randf_range(0.95, 1.25), width * 0.5 + 0.1)
			var top := rng.randf_range(0.30, 0.56) * (1.0 if lane == 0 else 0.72)
			var pts: Array[Vector3] = [Vector3(x0, -0.12, z), Vector3(lerpf(x0, x1, 0.18), top * 0.72, z + rng.randf_range(-0.1, 0.1)),
				Vector3(lerpf(x0, x1, 0.5), top, z + rng.randf_range(-0.14, 0.14)),
				Vector3(lerpf(x0, x1, 0.82), top * 0.66, z + rng.randf_range(-0.1, 0.1)), Vector3(x1, -0.12, z)]
			var fat := rng.randf_range(0.075, 0.115)
			st.append_from(_dark(Sculpt.tube(pts, [fat, fat * 1.1, fat * 0.85, fat, fat * 0.8], thorn_seed + i, 7, 0.1)), 0, Transform3D())
			for k in 7:
				var u := (k + rng.randf_range(0.2, 0.8)) / 7.0
				var f := u * 4.0
				var j := mini(int(f), 3)
				var at := pts[j].lerp(pts[j + 1], f - j)
				var along := (pts[j + 1] - pts[j]).normalized()
				var out := along.cross(Vector3.BACK) * -1.0
				out = (out + Vector3(0, 0.35, 0) + Vector3.BACK * rng.randf_range(-0.8, 0.8) + along * rng.randf_range(-0.4, 0.4)).normalized()
				st.append_from(_make_curved_thorn(rng.randf_range(0.05, 0.075), rng.randf_range(0.22, 0.42), rng.randf_range(-0.09, 0.09)), 0,
					Transform3D(Basis(Quaternion(Vector3.UP, out)), at))

	# A few long hooked spikes stand over the tangle.
	var count := maxi(3, int(width * 1.5))
	for i in count:
		var u := (float(i) + 0.5) / float(count) - 0.5
		var lean := rng.randf_range(-0.32, 0.32)
		st.append_from(_make_curved_thorn(rng.randf_range(0.10, 0.15), rng.randf_range(0.72, 1.16), rng.randf_range(0.16, 0.34) * signf(lean)), 0,
			Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.2, 0.2), 0.0, lean)), Vector3(u * width, -0.05, rng.randf_range(-0.35, 0.35))))
	Sculpt.part(self, st.commit(), _thorn_mat).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Subtle ominous crimson-rose underglow on the rock floor.
	var glow := OmniLight3D.new()
	glow.light_color = hazard_color
	glow.light_energy = 1.05
	glow.omni_range = maxf(width * 0.85, 3.2)
	glow.omni_attenuation = 1.6
	glow.position = Vector3(0.0, 0.55, 0.35)
	_glow = glow
	add_child(glow)

	if not Engine.is_editor_hint():
		var area := Area3D.new()
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		# Forgiving hitbox slightly smaller than visual spikes (unchanged!).
		shape.size = Vector3(maxf(width - 0.35, 0.8), 0.55, 1.6)
		col.shape = shape
		col.position = Vector3(0.0, 0.32, 0.0)
		area.add_child(col)
		area.body_entered.connect(_on_body_entered)
		add_child(area)


## The vine itself carries no glow.
static func _dark(mesh: ArrayMesh) -> ArrayMesh:
	var arr := mesh.surface_get_arrays(0)
	var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	cols.fill(Color.BLACK)
	arr[Mesh.ARRAY_COLOR] = cols
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out


static func _make_curved_thorn(rad: float, hgt: float, curve_x: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var segs := 6
	var sides := 6
	var dark_col := Color(0, 0, 0)
	var tip_col := Color(1, 0, 0)
	for i in segs:
		var t0 := float(i) / float(segs)
		var t1 := float(i + 1) / float(segs)
		var c0 := Vector3(t0 * t0 * curve_x, t0 * hgt, 0.0)
		var c1 := Vector3(t1 * t1 * curve_x, t1 * hgt, 0.0)
		var r0 := rad * pow(1.0 - t0, 0.85)
		var r1 := maxf(rad * pow(1.0 - t1, 0.85), 0.008)
		var col0 := dark_col.lerp(tip_col, pow(t0, 1.4))
		var col1 := dark_col.lerp(tip_col, pow(t1, 1.4))
		for k in sides:
			var a0 := TAU * float(k) / float(sides)
			var a1 := TAU * float(k + 1) / float(sides)
			var v00 := c0 + Vector3(cos(a0) * r0, 0.0, sin(a0) * r0)
			var v01 := c0 + Vector3(cos(a1) * r0, 0.0, sin(a1) * r0)
			var v10 := c1 + Vector3(cos(a0) * r1, 0.0, sin(a0) * r1)
			var v11 := c1 + Vector3(cos(a1) * r1, 0.0, sin(a1) * r1)
			st.set_color(col0); st.add_vertex(v00)
			st.set_color(col1); st.add_vertex(v10)
			st.set_color(col1); st.add_vertex(v11)
			st.set_color(col0); st.add_vertex(v00)
			st.set_color(col1); st.add_vertex(v11)
			st.set_color(col0); st.add_vertex(v01)
	st.generate_normals()
	st.index()  # so it can be joined with the vines
	return st.commit()


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("player") and body.has_method("on_hazard_hit"):
		body.on_hazard_hit()

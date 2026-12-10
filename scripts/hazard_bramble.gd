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
var _thorn_mat: StandardMaterial3D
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
		_thorn_mat.emission_energy_multiplier = 0.65 * pulse
	if _glow:
		_glow.light_energy = 1.05 * pulse


func _rebuild() -> void:
	_sig = [width, thorn_seed, hazard_color]
	for c in get_children():
		c.queue_free()

	var bed_mat := StandardMaterial3D.new()
	bed_mat.albedo_color = Color(0.08, 0.025, 0.05)
	bed_mat.roughness = 0.85
	bed_mat.rim_enabled = true
	bed_mat.rim = 0.45

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(1.0, 1.0, 1.0)
	mat.emission_enabled = true
	mat.emission = hazard_color
	mat.emission_energy_multiplier = 0.65
	mat.roughness = 0.18
	mat.metallic = 0.15
	mat.rim_enabled = true
	mat.rim = 0.72
	mat.rim_tint = 0.85

	_thorn_mat = mat
	var rng := RandomNumberGenerator.new()
	rng.seed = thorn_seed

	# Dark gnarled briar root-bed mound anchoring the spikes into the rock floor.
	var bed_count := maxi(3, int(width * 1.4))
	var lump := SphereMesh.new()
	lump.radial_segments = 10
	lump.rings = 6
	for i in bed_count:
		var u := (float(i) + 0.5) / float(bed_count) - 0.5
		var b := MeshInstance3D.new()
		b.mesh = lump
		b.material_override = bed_mat
		b.scale = Vector3(rng.randf_range(0.45, 0.75), rng.randf_range(0.14, 0.24), rng.randf_range(0.55, 0.85))
		b.position = Vector3(u * width * 0.92, 0.06, rng.randf_range(-0.25, 0.25))
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(b)

	# Curved, faceted crimson-obsidian thorns (dark root -> glowing razor tip).
	var count := maxi(5, int(width * 3.4))
	for i in count:
		var u := (float(i) + 0.5) / float(count) - 0.5
		var hgt := rng.randf_range(0.58, 1.12)
		var rad := rng.randf_range(0.10, 0.18)
		var curve := rng.randf_range(0.14, 0.34) * (-1.0 if rng.randf() < 0.5 else 1.0)
		var m := MeshInstance3D.new()
		m.mesh = _make_curved_thorn(rad, hgt, curve)
		m.material_override = mat
		m.position = Vector3(u * width + rng.randf_range(-0.10, 0.10), -0.02, rng.randf_range(-0.48, 0.48))
		m.rotation = Vector3(rng.randf_range(-0.18, 0.18), rng.randf_range(-0.5, 0.5), rng.randf_range(-0.22, 0.22))
		add_child(m)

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


func _make_curved_thorn(rad: float, hgt: float, curve_x: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var segs := 5
	var sides := 5
	var dark_col := Color(0.14, 0.02, 0.06)
	var tip_col := Color(1.15, 0.22, 0.48)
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
	return st.commit()


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("player") and body.has_method("on_hazard_hit"):
		body.on_hazard_hit()

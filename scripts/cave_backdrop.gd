@tool
class_name CaveBackdrop
extends Node3D
## Procedural 3D cavern depth environment:
## - Sculpted atmospheric back cavern vault wall (biome-reactive aerial perspective)
## - Multi-depth fluted rock columns + sweeping subterranean cathedral arches
## - Light buds drifting in the middle distance
## - Softly swaying out-of-focus foreground ceiling vines for 2.5D parallax depth

const BACKDROP_SHADER := preload("res://shaders/backdrop_3d.gdshader")
const VISTAS := preload("res://materials/spring_vistas.png")
const SOFT_MOTE_SHADER := preload("res://shaders/soft_mote.gdshader")

@export var level_width := 155.0
@export var level_height := 60.0
@export var backdrop_seed := 42

var _layer_mats: Array[ShaderMaterial] = []
const Woodland := preload("res://scripts/woodland_layers.gd")
var _layers: Woodland
var _weights := Vector4(1, 0, 0, 0)
var _moods := Vector2.ZERO
var _biome := Vector4.ZERO
var _grotto := 0.0
var _exposure := 1.0
var _mid: ShaderMaterial
var _parting: Tween


## Which painting a zone looks out on: its weights, its mood and how bright it is.
static func vista_of(zone: String) -> Array:
	match zone:
		"grotto", "ruins", "rail_depths", "conduit":
			return [Vector4(0, 1, 0, 0), Vector2.ZERO, 1.0]
		"fungal", "spore_shaft":
			return [Vector4(0, 0, 1, 0), Vector2.ZERO, 1.0]
		"abyss", "void_sanctum":
			return [Vector4.ZERO, Vector2(0, 1), 0.42]
		"amber_wells":
			return [Vector4.ZERO, Vector2(1, 0), 1.0]
		"star_dome", "spire", "frost_tower", "prism":
			return [Vector4(0, 0, 0, 1), Vector2.ZERO, 1.0]
	return [Vector4(1, 0, 0, 0), Vector2.ZERO, 1.0]


func blend_vista(zone: String, fraction: float, restored: bool) -> void:
	var view := vista_of(zone)
	var target: Vector4 = view[0]
	var mood: Vector2 = view[1]
	var energy: float = 0.85 if restored and mood.y > 0.0 else view[2]
	_weights = _weights.lerp(target, fraction)
	_moods = _moods.lerp(mood, fraction)
	_exposure = lerpf(_exposure, energy, fraction)
	var ground: Array = WorldZone.BIOME_MIX.get(zone, [Vector4.ZERO, 0.0])
	_biome = _biome.lerp(ground[0], fraction)
	_grotto = lerpf(_grotto, ground[1], fraction)
	RenderingServer.global_shader_parameter_set("stage_biome", _biome)
	RenderingServer.global_shader_parameter_set("stage_ground", Vector2(_grotto, 1.0))
	for mat in _layer_mats:
		mat.set_shader_parameter("biomes", _weights)
		mat.set_shader_parameter("moods", _moods)
		mat.set_shader_parameter("energy", _exposure)


func _ready() -> void:
	add_to_group("cave_backdrop")
	_rebuild()
	blend_vista("crossroads", 1.0, false)
	# Terrain nodes come after the backdrop in the tree; build the framing once they exist.
	_build_foreground.call_deferred()


## The painting is panned over the whole of `room`, so every corner of a stage has its own
## view of it. Stages that share a painting see it from the other side.
func frame(room: Rect2, mirrored: bool, span := 0.68) -> void:
	var half := Vector2(maxf(room.size.x * 0.5 - 12.0, 8.0), maxf(room.size.y * 0.5 - 6.0, 8.0))
	var middle := room.get_center()
	_mid.set_shader_parameter("lot", float(int(room.size.x * 3.0 + room.size.y * 7.0) % 97))
	for mat in _layer_mats:
		mat.set_shader_parameter("travel", Vector4(middle.x, middle.y, half.x, half.y))
		mat.set_shader_parameter("span", span)
		mat.set_shader_parameter("flip", 1.0 if mirrored else 0.0)


## What stands in the mist draws back when the giant itself is the picture.
func part_mist(left: float, time: float) -> void:
	if _parting:
		_parting.kill()
	_parting = create_tween()
	_parting.tween_property(_mid, "shader_parameter/strength", left, time).set_trans(Tween.TRANS_SINE)


## Rock that is seen through shows the painting too, and changes with it.
func lend(mat: ShaderMaterial) -> void:
	for key: String in ["vistas", "biomes", "moods", "energy", "travel", "span", "flip"]:
		var now: Variant = _layer_mats[0].get_shader_parameter(key)
		if now != null:
			mat.set_shader_parameter(key, now)
	_layer_mats.append(mat)


func set_biome_atmosphere(fog_col: Color, amb_col: Color) -> void:
	if _layers:
		_layers.light_color(amb_col.lightened(0.32))
	for m in _layer_mats:
		if m:
			m.set_shader_parameter("fog_tint", fog_col)
			m.set_shader_parameter("ambient_tint", amb_col)


func _make_backdrop_mat(base_col: Color, haze: float, rim: float, sway := 0.0, cull_off := false) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = BACKDROP_SHADER
	sm.set_shader_parameter("vistas", VISTAS)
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

	# What stands in the mist halfway: drawn on one sheet just behind the stage, in front of
	# the giant and the painting (see the shader for how far away it seems).
	_mid = ShaderMaterial.new()
	_mid.shader = preload("res://shaders/mid_ground.gdshader")
	_mid.render_priority = -8
	_mid.set_shader_parameter("vistas", VISTAS)
	_mid.set_shader_parameter("strength", 1.0)
	_layer_mats.append(_mid)
	var sheet := QuadMesh.new()
	sheet.size = Vector2(level_width + 120.0, level_height + 100.0)
	var mid := MeshInstance3D.new()
	mid.mesh = sheet
	mid.material_override = _mid
	mid.position = Vector3(level_width * 0.5, level_height * 0.5, -6.6)
	mid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mid)

	# 2. Mid-depth & far-depth 3D cavern pillars + sweeping vault arches.
	var pillar_mat_mid := _make_backdrop_mat(Color(0.042, 0.072, 0.112), 0.30, 0.58)
	var pillar_mat_far := _make_backdrop_mat(Color(0.052, 0.088, 0.135), 0.58, 0.38)
	pillar_mat_mid.set_shader_parameter("crag", 2.6)
	pillar_mat_far.set_shader_parameter("crag", 3.4)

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

	# Light buds drifting in the middle distance.
	for i in maxi(28, int(level_width * 0.13)) * 3:
		var bead := MeshInstance3D.new()
		bead.mesh = dot_quad
		bead.material_override = warm_dot_mat if rng.randf() < 0.25 else glow_dot_mat
		bead.position = Vector3(rng.randf_range(-6.0, level_width + 6.0), rng.randf_range(4.0, level_height - 5.0), rng.randf_range(-10.8, -5.8))
		bead.scale = Vector3.ONE * rng.randf_range(0.38, 0.85)
		bead.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(bead)


## Builds a unit-height organic fluted hourglass stalactite-stalagmite column mesh.
func _make_organic_column() -> ArrayMesh:
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 1.0
	cyl.radial_segments = 20
	cyl.rings = 56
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
	var segs := 40
	var sides := 14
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


func _build_foreground() -> void:
	var cave := get_node_or_null("../Level/Terrain") as CaveLevel
	if not cave or Engine.is_editor_hint():  # the map is only read when the game runs
		return
	_layers = Woodland.new()
	_layers.top_level = true
	add_child(_layers)
	_layers.plant(cave, backdrop_seed + 7)

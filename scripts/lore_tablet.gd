@tool
class_name LoreTablet
extends Node3D
## Ancient carved mossy rune stele (古石碑) placed behind the play line (zero collision).
## When the slime approaches, its engraved runes awaken with soft cyan-gold light
## and float a 2-line poetic memory echo above the stone without interrupting movement.

signal inspected(tablet_id: String)

const ROCK_MAT := preload("res://materials/rock_material.tres")
const MOTE_SHADER := preload("res://shaders/soft_mote.gdshader")

@export var tablet_id := "lore_crossroads"
@export_multiline var lore_text := "「最初的一滴靈液自泉眼甦醒，\n循著殘存的微光，傾聽地脈失落的低語。」"
@export var rune_color := Color(0.48, 0.95, 1.08)

var _rune_mat: StandardMaterial3D
var _halo: MeshInstance3D
var _light: OmniLight3D
var _canvas: CanvasLayer
var _label: Label
var _t := 0.0
var _awake := 0.0
var _read_once := false


func _ready() -> void:
	add_to_group("lore_tablet")
	_build()


func set_read_silent() -> void:
	_read_once = true


func is_read() -> bool:
	return _read_once


func _build() -> void:
	for c in get_children():
		c.queue_free()

	# 1. Stepped mossy stone plinth + tall tapered ancient monolith stele (strictly z < -0.85, no collision).
	var plinth := MeshInstance3D.new()
	plinth.mesh = FX.faceted_slab(Vector3(1.85, 0.28, 1.1), tablet_id.hash() % 997, 0.06)
	plinth.material_override = ROCK_MAT
	plinth.position = Vector3(0.0, 0.12, -1.05)
	plinth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(plinth)

	var stele := MeshInstance3D.new()
	stele.mesh = _make_tapered_stele()
	stele.material_override = ROCK_MAT
	stele.position = Vector3(0.0, 0.20, -1.08)
	stele.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(stele)

	# 2. Glowing engraved rune glyphs inlaid on the front face of the stele.
	_rune_mat = StandardMaterial3D.new()
	_rune_mat.albedo_color = rune_color.darkened(0.45)
	_rune_mat.emission_enabled = true
	_rune_mat.emission = rune_color
	_rune_mat.emission_energy_multiplier = 0.55
	_rune_mat.roughness = 0.25

	var bar_mesh := CapsuleMesh.new()
	bar_mesh.radius = 0.022
	bar_mesh.height = 0.42
	var glyph_rows := [0.62, 0.92, 1.22, 1.52]
	var widths := [0.85, 1.0, 0.72, 0.48]
	for i in glyph_rows.size():
		var gm := MeshInstance3D.new()
		gm.mesh = bar_mesh
		gm.material_override = _rune_mat
		gm.position = Vector3(0.0, glyph_rows[i], -0.82)
		gm.rotation.z = PI * 0.5
		gm.scale = Vector3(1.0, widths[i], 0.6)
		gm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(gm)

	# Crown diamond rune near the pointed top of the stele.
	var crown := MeshInstance3D.new()
	crown.mesh = FX.crystal_prism(0.085, 0.26, 4, 0.5)
	crown.material_override = _rune_mat
	crown.position = Vector3(0.0, 1.74, -0.83)
	crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(crown)

	# 3. Soft radial spirit aura behind the stele.
	var hmat := ShaderMaterial.new()
	hmat.shader = MOTE_SHADER
	hmat.set_shader_parameter("tint", Color(rune_color.r * 1.1, rune_color.g * 1.1, rune_color.b * 1.15, 0.34))
	hmat.set_shader_parameter("core_sharpness", 2.6)
	hmat.set_shader_parameter("halo_strength", 0.80)
	var hquad := QuadMesh.new()
	hquad.size = Vector2(2.1, 2.5)
	_halo = MeshInstance3D.new()
	_halo.mesh = hquad
	_halo.material_override = hmat
	_halo.position = Vector3(0.0, 1.18, -1.25)
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_halo)

	_light = OmniLight3D.new()
	_light.light_color = Color(minf(rune_color.r, 1.0), minf(rune_color.g, 1.0), minf(rune_color.b, 1.0))
	_light.light_energy = 0.95
	_light.omni_range = 6.2
	_light.omni_attenuation = 1.45
	_light.position = Vector3(0.0, 1.25, 0.2)
	add_child(_light)

	# 4. Non-intrusive screen-crisp poetic inscription projected above the stele (immune to 3D DoF/fog).
	if not Engine.is_editor_hint():
		_canvas = CanvasLayer.new()
		_canvas.layer = 8
		add_child(_canvas)
		_label = Label.new()
		_label.text = lore_text
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		_label.size = Vector2(560.0, 90.0)
		_label.add_theme_font_size_override("font_size", 19)
		_label.add_theme_color_override("font_color", Color(0.90, 0.98, 1.0, 1.0))
		_label.add_theme_color_override("font_outline_color", Color(0.02, 0.07, 0.13, 0.92))
		_label.add_theme_constant_override("outline_size", 7)
		_label.add_theme_color_override("font_shadow_color", Color(0.06, 0.28, 0.42, 0.65))
		_label.add_theme_constant_override("shadow_outline_size", 10)
		_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_label.visible = false
		_canvas.add_child(_label)


func _make_tapered_stele() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profile := [
		Vector3(0.62, 0.0, 0.22),
		Vector3(0.54, 0.85, 0.20),
		Vector3(0.42, 1.62, 0.17),
		Vector3(0.0, 2.08, 0.12),
	]
	for i in profile.size() - 1:
		var a: Vector3 = profile[i]
		var b: Vector3 = profile[i + 1]
		var r0 := [
			Vector3(-a.x, a.y, a.z), Vector3(a.x, a.y, a.z),
			Vector3(a.x, a.y, -a.z), Vector3(-a.x, a.y, -a.z),
		]
		var r1 := [
			Vector3(-b.x, b.y, b.z), Vector3(b.x, b.y, b.z),
			Vector3(b.x, b.y, -b.z), Vector3(-b.x, b.y, -b.z),
		]
		for side in 4:
			var nx := (side + 1) % 4
			st.add_vertex(r0[side]); st.add_vertex(r1[nx]); st.add_vertex(r1[side])
			st.add_vertex(r0[side]); st.add_vertex(r0[nx]); st.add_vertex(r1[nx])
	st.generate_normals()
	return st.commit()


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_t += delta
	var near := false
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player:
		near = global_position.distance_to(player.global_position) < 3.4
		if near and not _read_once:
			_read_once = true
			if has_node("/root/SFX"):
				get_node("/root/SFX").play("crystal_refresh", -7.5, 1.18)
			FX.burst_3d(get_parent(), global_position + Vector3(0.0, 1.3, -0.6),
				rune_color, 10, Vector2(0.8, 2.6), Vector3.UP, 95.0, -2.0,
				Vector2(0.3, 0.65), 0.75, true)
			inspected.emit(tablet_id)

	var target := 1.0 if near else 0.0
	_awake = lerpf(_awake, target, 1.0 - exp(-6.5 * delta))
	var pulse := 0.88 + 0.12 * sin(_t * 2.1)

	if _rune_mat:
		_rune_mat.emission_energy_multiplier = lerpf(0.55 if _read_once else 0.35, 1.55, _awake) * pulse
	if _light:
		_light.light_energy = lerpf(0.85, 2.05, _awake) * pulse
	if _halo:
		_halo.scale = Vector3.ONE * (lerpf(0.85, 1.22, _awake) + 0.05 * sin(_t * 2.4))
	if _label:
		var cam := get_viewport().get_camera_3d()
		var map_node := get_tree().root.find_child("WorldMap", true, false) as Control
		var map_open := map_node != null and map_node.visible
		if cam and _awake > 0.02 and not map_open and not get_tree().paused:
			var world_anchor := global_position + Vector3(0.0, 2.35 + _awake * 0.16 + sin(_t * 1.8) * 0.05, 0.0)
			if not cam.is_position_behind(world_anchor):
				var sp := cam.unproject_position(world_anchor)
				_label.position = sp - Vector2(_label.size.x * 0.5, _label.size.y)
				_label.modulate.a = _awake * 0.96
				_label.visible = true
			else:
				_label.visible = false
		else:
			_label.visible = false

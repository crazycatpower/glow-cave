@tool
class_name LoreTablet
extends Node3D
## Ancient carved mossy rune stele (古石碑) placed behind the play line (zero collision).
## When the slime approaches, its engraved runes awaken with soft cyan-gold light
## and its carving rises above the stone as a short row of pictures (see Glyphs).

signal inspected(tablet_id: String)

const MOTE_SHADER := preload("res://shaders/soft_mote.gdshader")

@export var tablet_id := "lore_crossroads"
@export var pictures: Array = ["@drop", ">", "@heart"]
@export var rune_color := Color(0.48, 0.95, 1.08)

var _rune_mat: ShaderMaterial
var _halo: MeshInstance3D
var _light: OmniLight3D
var _sign: KeySign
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

	# 1. A standing stone, worn round, on a foot of smaller ones (z < -0.85, no collision).
	var seed_val := absi(tablet_id.hash()) % 97
	var stone := Sculpt.material({"moss": 0.95})
	Sculpt.part(self, Sculpt.stone(Vector3(1.14, 2.15, 0.46), seed_val, 0.34, 0.10), stone, Vector3(0.0, 1.16, -1.08), Vector3(0, 0, 0.05 - seed_val % 5 * 0.025))
	for k in 4:
		var s := 0.62 - k * 0.08
		Sculpt.part(self, Sculpt.stone(Vector3(s * 1.5, s * 0.8, s), seed_val + k, 0.5), stone, Vector3([-0.62, 0.58, -0.15, 1.02][k], s * 0.22, -0.92 - 0.1 * (k % 2)))

	# 2. A spiral like a snail's track, and three drops under it, that wake up in light.
	_rune_mat = Sculpt.lit(rune_color * 0.55, 0.3, 0.3, 0.6)
	var track: Array[Vector3] = []
	for i in 26:
		var a := i * 0.50
		track.append(Vector3(cos(a) * (0.04 + i * 0.0105), 1.50 + sin(a) * (0.04 + i * 0.0105), -0.82))
	track.append(Vector3(0.30, 1.18, -0.82))
	track.append(Vector3(0.12, 0.98, -0.81))
	var fine: Array[float] = [0.012, 0.022, 0.026, 0.022, 0.008]
	Sculpt.part(self, Sculpt.tube(track, fine, 2, 6, 0.05), _rune_mat)
	for i in 3:
		var drop := SphereMesh.new()
		drop.radius = 0.045 - i * 0.008
		drop.height = drop.radius * 2.6
		Sculpt.part(self, drop, _rune_mat, Vector3(-0.02 - i * 0.05, 0.84 - i * 0.17, -0.81))

	# 3. Soft radial spirit aura behind the stele.
	var hmat := ShaderMaterial.new()
	hmat.shader = MOTE_SHADER
	hmat.set_shader_parameter("tint", Color(rune_color.r * 1.1, rune_color.g * 1.1, rune_color.b * 1.15, 0.15))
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
	_light.light_energy = 0.6
	_light.omni_range = 6.2
	_light.omni_attenuation = 1.45
	_light.position = Vector3(0.0, 1.25, 0.2)
	add_child(_light)

	if not Engine.is_editor_hint():
		_sign = KeySign.new()
		_sign.tokens = pictures
		_sign.one_by_one = true
		_sign.zoom = 1.35
		_sign.position = Vector3(0.0, 2.95, 0.0)
		add_child(_sign)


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
		_rune_mat.set_shader_parameter("glow", lerpf(0.35 if _read_once else 0.2, 1.5, _awake) * pulse)
	if _light:
		_light.light_energy = lerpf(0.5, 1.4, _awake) * pulse
	if _halo:
		_halo.scale = Vector3.ONE * (lerpf(0.85, 1.22, _awake) + 0.05 * sin(_t * 2.4))
	if _sign:
		_sign.shown = near

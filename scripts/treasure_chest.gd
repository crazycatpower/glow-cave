class_name TreasureChest
extends Node3D
## 光核寶箱: a stone bud cradled by roots at a stage's far end. When the slime touches
## it the petals bloom, a golden lotus of light rises out of them, opens, and pours itself
## into the slime: the same flower that sits closed in the seal at the way out.
## Opening it completes the stage objective (the shortcut seal then opens).

## The slime touched it: the bloom starts.
signal touched
## The light has reached the slime.
signal opened

const BLOOM_TIME := 1.5

@export var core_color := Color(1.35, 1.1, 0.55)

var _outer: Array[Node3D] = []
var _inner: Array[Node3D] = []
var _core: Node3D
var _halo: MeshInstance3D
var _beam: MeshInstance3D
var _dust: CPUParticles3D
var _petals: Array[MeshInstance3D] = []
var _bud_mats: Array[ShaderMaterial] = []
var _light: OmniLight3D
var _stone: ShaderMaterial
var _player: Node3D
var _open := false
var _t := 0.0


func _ready() -> void:
	add_to_group("treasure_chest")
	_build()


func _build() -> void:
	var gold := Color(core_color.r, core_color.g, core_color.b) / core_color.r
	_stone = Sculpt.material({"glow_color": gold, "glow": 0.9, "moss": 0.35, "detail": 1.6,
		"stone_dark": Color("1c3140"), "stone_light": Color("6f95a3")})
	var dark := Sculpt.material({"glow_color": gold, "glow": 0.5, "moss": 0.9})
	var bark := Sculpt.bark()

	# Bed of worn stones with roots gripping it.
	for i in 9:
		var a := TAU * i / 9.0 + 0.2
		var s := 0.52 + 0.2 * absf(sin(i * 2.3))
		Sculpt.part(self, Sculpt.stone(Vector3(s * 1.25, s * 0.75, s), 40 + i, 0.5), dark,
			Vector3(cos(a) * 1.02, s * 0.2, sin(a) * 0.72), Vector3(0, -a, 0))
	Sculpt.part(self, Sculpt.stone(Vector3(1.9, 0.62, 1.5), 77, 0.7), dark, Vector3(0, 0.18, 0))
	for i in 7:
		var a := TAU * i / 7.0 + 0.45
		var d := Vector3(cos(a), 0, sin(a) * 0.75)
		var w := Vector3(-d.z, 0, d.x) * (0.3 if i % 2 == 0 else -0.3)
		var pts: Array[Vector3] = [d * 0.3 + Vector3.UP * 0.55, d * 0.78 + Vector3.UP * 0.58 + w * 0.4,
			d * 1.2 + Vector3.UP * 0.24 + w, d * 1.65 + Vector3.UP * 0.03 + w * 0.4, d * 2.0 - Vector3.UP * 0.12 - w * 0.4]
		var radii: Array[float] = [0.13, 0.12, 0.09, 0.055, 0.015]
		Sculpt.part(self, Sculpt.tube(pts, radii, i + 3), bark)

	for ring in 2:
		var count := 6 if ring == 0 else 5
		for i in count:
			var hinge := Node3D.new()
			var a := TAU * (i + 0.5 * ring) / count
			hinge.rotation.y = a
			hinge.position = Vector3(0, 0.42, 0)
			add_child(hinge)
			var leaf := Sculpt.part(hinge, Sculpt.petal(1.62 if ring == 0 else 1.4, 1.02 if ring == 0 else 0.8,
				0.36, 0.08, i + ring * 9), _stone, Vector3(0, 0, 0.3 if ring == 0 else 0.16))
			leaf.rotation.x = -0.1
			(_outer if ring == 0 else _inner).append(leaf)

	_core = Node3D.new()
	_core.position = Vector3(0, 1.15, 0)
	add_child(_core)
	for k in 2:
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/echo_bud.gdshader")
		m.set_shader_parameter("tint", Vector3(1.0, 0.47, 0.10))
		m.set_shader_parameter("core", float(k))
		m.set_shader_parameter("boost", 2.3)
		_bud_mats.append(m)
	var drop := SphereMesh.new()
	drop.radius = 0.16
	drop.height = 0.42
	Sculpt.part(_core, drop, _bud_mats[1], Vector3(0.0, 0.12, 0.0)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 14:
		var turn := Node3D.new()
		turn.rotation.y = i * TAU / 14.0
		turn.position.y = -0.38
		_core.add_child(turn)
		var leaf := Sculpt.part(turn, CollectibleOrb._petal(), _bud_mats[0])
		leaf.scale = Vector3.ONE * (1.75 if i % 2 == 0 else 1.40)
		leaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_petals.append(leaf)
	_unfold(0.0)
	_halo = Sculpt.halo(_core, Vector3.ZERO, 2.6, Color(1.0, 0.62, 0.24, 0.55))
	(_halo.material_override as ShaderMaterial).set_shader_parameter("lean", 0.0)
	_core.scale = Vector3.ONE * 0.45
	# A shaft of light out of the open bud, and gold dust that the flower leaves in the air.
	_beam = Sculpt.halo(self, Vector3(0.0, 3.2, -0.6), 1.0, Color(1.0, 0.66, 0.30, 0.0))
	(_beam.material_override as ShaderMaterial).set_shader_parameter("lean", 0.0)
	_beam.scale = Vector3(3.0, 10.0, 1.0)
	_dust = CPUParticles3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.22
	_dust.mesh = quad
	var glint := ShaderMaterial.new()
	glint.shader = preload("res://shaders/soft_mote.gdshader")
	glint.set_shader_parameter("tint", Color(1.6, 1.0, 0.42, 0.9))
	glint.set_shader_parameter("lean", 0.0)
	_dust.material_override = glint
	_dust.emitting = false
	_dust.amount = 70
	_dust.lifetime = 1.7
	_dust.local_coords = false
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_dust.emission_sphere_radius = 0.55
	_dust.direction = Vector3.UP
	_dust.spread = 180.0
	_dust.gravity = Vector3(0.0, -0.35, 0.0)
	_dust.initial_velocity_min = 0.05
	_dust.initial_velocity_max = 0.55
	_dust.scale_amount_min = 0.35
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	_dust.color_ramp = fade
	_core.add_child(_dust)

	_light = OmniLight3D.new()
	_light.light_color = gold
	_light.light_energy = 1.1
	_light.omni_range = 6.5
	_light.position = Vector3(0.0, 1.5, 1.2)
	add_child(_light)


## The flower of light: 0 closed, 1 wide open.
func _unfold(how_far: float) -> void:
	for i in _petals.size():
		_petals[i].rotation.x = lerpf(-0.06, 1.22 if i % 2 == 0 else 0.76, how_far)
	_bud_mats[1].set_shader_parameter("open", how_far)


func _shaft(k: float) -> void:
	(_beam.material_override as ShaderMaterial).set_shader_parameter("tint", Color(1.0, 0.66, 0.30, 0.24 * k))


func _process(delta: float) -> void:
	_t += delta
	_core.rotation.y = _t * 1.1
	if _open:
		return
	# Asleep: the seams breathe and the petals stir with them.
	var breath := 0.5 + 0.5 * sin(_t * 1.8)
	_stone.set_shader_parameter("glow", 0.45 + 0.55 * breath)
	for leaf in _outer:
		leaf.rotation.x = -0.1 + 0.035 * breath
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
		return
	var d := _player.global_position - global_position
	if absf(d.x) < 1.6 and d.y > -0.6 and d.y < 2.2 and not bool(_player.get("_dead")):
		open()


func open() -> void:
	if _open:
		return
	_open = true
	touched.emit()
	_sfx("sling_stretch", -4.0, 0.55)
	var tw := create_tween()
	# A held breath, then the petals fall open one after another.
	tw.tween_method(func(k: float) -> void:
		_stone.set_shader_parameter("glow", 0.9 + 0.4 * k)
		for i in _outer.size():
			_outer[i].rotation.x = -0.1 - 0.05 * k + sin(k * 46.0 + i) * 0.014
		, 0.0, 1.0, 0.55)
	tw.tween_callback(_sfx.bind("checkpoint", -2.0, 0.8))
	tw.tween_method(_bloom, 0.0, 1.0, BLOOM_TIME - 0.55)
	tw.parallel().tween_property(_light, "light_energy", 2.6, 0.7)
	tw.parallel().tween_method(_shaft, 0.0, 1.0, 0.95)
	tw.parallel().tween_property(_core, "scale", Vector3.ONE, 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		_sfx("goal", -2.0, 1.0)
		_dust.emitting = true
		LightWave.send(self, global_position + Vector3(0.0, 1.5, 0.0), 0.9, 14.0, 2.4)
		FX.burst_3d(get_parent(), _core.global_position, core_color, 46, Vector2(1.5, 7.0), Vector3.UP, 85.0,
			-2.5, Vector2(0.3, 0.9), 1.6, true))
	tw.tween_property(_core, "position:y", 3.1, 1.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(_halo, "scale", Vector3.ONE * 2.1, 1.0)
	tw.parallel().tween_method(_unfold, 0.0, 1.0, 1.1).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.15)
	tw.tween_callback(_pour)


func _bloom(k: float) -> void:
	for i in _outer.size():
		var e := ease(clampf(k * 1.5 - 0.1 * i, 0.0, 1.0), 0.35)
		_outer[i].rotation.x = lerpf(-0.15, 1.12, e) + sin(e * PI) * 0.12
	for i in _inner.size():
		var e := ease(clampf(k * 1.6 - 0.45 - 0.05 * i, 0.0, 1.0), 0.35)
		_inner[i].rotation.x = lerpf(-0.1, 0.62, e)


## The core spirals down into the slime.
func _pour() -> void:
	var start := _core.global_position
	var tw := create_tween()
	tw.tween_method(func(k: float) -> void:
		if is_instance_valid(_player):
			var to := _player.global_position + Vector3(0.0, 0.6, 0.35)
			var a := k * TAU * 1.6
			_core.global_position = start.lerp(to, k) + Vector3(cos(a), sin(a) * 0.45, sin(a) * 0.5) * sin(k * PI) * 1.15
			_core.scale = Vector3.ONE * lerpf(1.0, 0.30, k)
			_unfold(1.0 - smoothstep(0.35, 0.95, k))
			_shaft(1.0 - k)
		, 0.0, 1.0, 0.95).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		_dust.emitting = false
		_dust.reparent(get_parent())
		get_tree().create_timer(2.0).timeout.connect(_dust.queue_free)
		_core.visible = false
		create_tween().tween_property(_light, "light_energy", 0.9, 1.2)
		_stone.set_shader_parameter("glow", 0.6)
		if is_instance_valid(_player):
			FX.burst_3d(get_parent(), _player.global_position + Vector3(0.0, 0.6, 0.0), core_color, 34,
				Vector2(1.5, 6.0), Vector3.UP, 180.0, -2.0, Vector2(0.3, 0.8), 1.0, true)
			_sfx("heal", -2.0, 0.9)
			if _player.has_method("heal"):
				_player.heal(99)
		LightWave.send(self, global_position + Vector3(0.0, 1.5, 0.0), 1.4, 42.0, 4.2)
		opened.emit())


func _sfx(id: String, volume: float, pitch: float) -> void:
	if has_node("/root/SFX"):
		get_node("/root/SFX").play(id, volume, pitch)

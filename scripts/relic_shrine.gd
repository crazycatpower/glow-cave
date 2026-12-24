@tool
class_name RelicShrine
extends Node3D
## Ancient Metroidvania Ability Pedestal: sculpted crescent stone monolith arch
## with glowing rune inlays, floating faceted relic gem, and rising sacred motes.
## Grants a permanent movement ability ("elastic", "ceiling" or "assimilate").

signal unlocked(ability_id: String)

const MOTE_SHADER := preload("res://shaders/soft_mote.gdshader")

@export var ability_id := "elastic"
@export var relic_color := Color(0.45, 1.4, 1.55)

var _ring_outer: MeshInstance3D
var _ring_inner: MeshInstance3D
var _orb: MeshInstance3D
var _halo: MeshInstance3D
var _motes: CPUParticles3D
var _light: OmniLight3D
var _t := 0.0
var _claimed := false


func _ready() -> void:
	add_to_group("relic_shrine")
	_build()


func set_claimed_silent() -> void:
	_claimed = true
	if _orb:
		_orb.visible = false
	if _ring_inner:
		_ring_inner.visible = false
	if _ring_outer:
		_ring_outer.visible = false
	if _halo:
		_halo.visible = false
	if _motes:
		_motes.emitting = false
	if _light:
		_light.light_energy = 1.15


func _build() -> void:
	for c in get_children():
		c.queue_free()

	var mx := maxf(maxf(relic_color.r, maxf(relic_color.g, relic_color.b)), 0.01)
	var norm_col := Color(relic_color.r / mx, relic_color.g / mx, relic_color.b / mx)
	# 1. Worn stones for a foot, and two roots that rose from the ground on either side,
	# bent over the relic and curled up at their ends.
	var stone := Sculpt.material({"moss": 0.95})
	Sculpt.part(self, Sculpt.stone(Vector3(3.3, 0.62, 1.7), 301, 0.5, 0.08), stone, Vector3(0.0, 0.10, -0.35))
	Sculpt.part(self, Sculpt.stone(Vector3(1.7, 0.60, 1.2), 307, 0.55, 0.08), stone, Vector3(0.12, 0.40, -0.40))
	var bark := Sculpt.bark({"moss": 0.8})
	var bud_mat := Sculpt.lit(norm_col * 0.40, 0.45, 0.3, 0.45)
	var bud := SphereMesh.new()
	bud.radius = 0.055
	bud.height = 0.17
	for side: float in [-1.0, 1.0]:
		var rise: Array[Vector3] = [Vector3(side * 1.95, -0.25, -0.7)]
		for k in 8:
			rise.append(_horn_curve(side, k / 7.5) + Vector3(side * 0.10, 0.20, -0.62 + 0.12 * sin(k * 1.3)))
		var tip := rise[-1]
		for k in 7:  # the fiddlehead, curling back outward
			var a := (0.35 + k * 0.85) * side
			tip += Vector3(sin(a) * -0.05, cos(a), 0.0).normalized() * (0.30 - k * 0.032)
			rise.append(tip)
		var thick: Array[float] = [0.36, 0.30, 0.25, 0.20, 0.15, 0.10, 0.06, 0.03]
		Sculpt.part(self, Sculpt.tube(rise, thick, 11 if side > 0.0 else 12, 10, 0.13), bark)
		var vine: Array[Vector3] = []
		for k in 13:  # a young vine winds up around the old root
			var at := _horn_curve(side, k / 13.5)
			var turn := k * 1.15
			var out := lerpf(0.36, 0.12, k / 12.0)
			vine.append(at + Vector3(side * 0.10 + cos(turn) * out, 0.20 + k * 0.01, -0.60 + sin(turn) * out))
		var fine: Array[float] = [0.05, 0.045, 0.04, 0.03, 0.012]
		Sculpt.part(self, Sculpt.tube(vine, fine, 4, 7, 0.1), bark)
		for k in 5:
			var at := vine[2 + k * 2] + Vector3(-side * 0.05, -0.10, 0.12)
			Sculpt.part(self, bud, bud_mat, at, Vector3(0, 0, side * 0.3)).scale = Vector3.ONE * (1.15 - k * 0.13)
	# The relic rests in the hollow of an open flower.
	for k in 7:
		var leaf := Sculpt.part(self, Sculpt.petal(0.85, 0.42, 0.16, 0.035, k), Sculpt.lit(norm_col * 0.20 + Color(0.02, 0.05, 0.05), 0.35, 0.35, 0.3), Vector3(0.0, 0.72, -0.35))
		leaf.basis = Basis(Vector3.UP, k * TAU / 7.0 + 0.2) * Basis(Vector3.RIGHT, 0.95)

	# 4. Soft radial glowing aura behind the floating relic core.
	var halo_mat := ShaderMaterial.new()
	halo_mat.shader = MOTE_SHADER
	halo_mat.set_shader_parameter("tint", Color(norm_col.r * 1.2, norm_col.g * 1.2, norm_col.b * 1.2, 0.36))
	halo_mat.set_shader_parameter("core_sharpness", 2.8)
	halo_mat.set_shader_parameter("halo_strength", 0.95)
	var hquad := QuadMesh.new()
	hquad.size = Vector2(2.9, 2.9)
	_halo = MeshInstance3D.new()
	_halo.mesh = hquad
	_halo.material_override = halo_mat
	_halo.position = Vector3(0.0, 1.92, -0.32)
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_halo)

	# 5. Orbiting sacred rings + faceted floating relic crystal core.
	_ring_outer = Sculpt.part(self, Sculpt.wreath(0.74, 0.024, 3), Sculpt.lit(norm_col * 0.55, 0.7, 0.15, 0.6), Vector3(0.0, 1.92, -0.25))
	_ring_inner = Sculpt.part(self, Sculpt.wreath(0.47, 0.017, 7), Sculpt.lit(Color(0.62, 0.42, 0.14), 0.75, 0.1, 0.6), Vector3(0.0, 1.92, -0.25))
	_orb = MeshInstance3D.new()
	_orb.mesh = Sculpt.gem(0.27, 0.86)
	_orb.material_override = Sculpt.facet(relic_color, 0.43, -0.43)
	_orb.position = Vector3(0.0, 1.92, -0.25)
	_orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_orb)

	# 6. Rising sacred spirit motes around the altar.
	if not Engine.is_editor_hint():
		_motes = CPUParticles3D.new()
		var pquad := QuadMesh.new()
		pquad.size = Vector2(0.18, 0.18)
		_motes.mesh = pquad
		var pmat := ShaderMaterial.new()
		pmat.shader = MOTE_SHADER
		pmat.set_shader_parameter("tint", Color(norm_col.r * 1.4, norm_col.g * 1.4, norm_col.b * 1.4, 0.85))
		_motes.material_override = pmat
		_motes.amount = 16
		_motes.lifetime = 3.2
		_motes.preprocess = 3.2
		_motes.position = Vector3(0.0, 1.5, -0.1)
		_motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_motes.emission_box_extents = Vector3(1.1, 0.9, 0.6)
		_motes.direction = Vector3.UP
		_motes.spread = 25.0
		_motes.gravity = Vector3(0.0, 0.35, 0.0)
		_motes.initial_velocity_min = 0.12
		_motes.initial_velocity_max = 0.38
		_motes.scale_amount_min = 0.45
		_motes.scale_amount_max = 1.15
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
		ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		_motes.color_ramp = ramp
		add_child(_motes)

	_light = OmniLight3D.new()
	_light.light_color = norm_col
	_light.light_energy = 2.2
	_light.omni_range = 12.5
	_light.omni_attenuation = 1.28
	_light.position = Vector3(0.0, 1.92, 0.85)
	add_child(_light)


func _horn_curve(side: float, t: float) -> Vector3:
	# Sweeps outward from stone dais then arcs gracefully inward toward a gothic crown!
	var x := side * (1.28 + 0.32 * sin(t * PI * 0.82) - 1.22 * pow(t, 2.05))
	var y := t * 3.35
	return Vector3(x, y, 0.0)


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_t += delta
	if _ring_outer:
		_ring_outer.rotation = Vector3(PI * 0.5 + sin(_t * 0.8) * 0.25, _t * 0.9, 0.0)
	if _ring_inner:
		_ring_inner.rotation = Vector3(_t * 1.4, -_t * 1.2, 0.5)
	if _orb and not _claimed:
		_orb.position.y = 1.92 + sin(_t * 2.8) * 0.14
		_orb.rotation.y = _t * 1.35
	if _halo and not _claimed:
		_halo.position.y = 1.92 + sin(_t * 2.8) * 0.14
		var s := 0.94 + 0.08 * sin(_t * 3.2)
		_halo.scale = Vector3.ONE * s

	if _claimed:
		return

	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player:
		var d := global_position.distance_to(player.global_position)
		if d < 1.85:
			_claim(player)


func _claim(player: Node3D) -> void:
	_claimed = true
	if _orb:
		_orb.visible = false
	if _ring_inner:
		_ring_inner.visible = false
	if _ring_outer:
		_ring_outer.visible = false
	if _halo:
		_halo.visible = false
	if _motes:
		_motes.emitting = false
	if _light:
		_light.light_energy = 1.35
	if player.has_method("unlock_ability"):
		player.unlock_ability(ability_id)
	if has_node("/root/SFX"):
		get_node("/root/SFX").play("goal", -1.5, 1.0)
	FX.burst_3d(get_parent(), global_position + Vector3(0.0, 1.92, 0.0),
		relic_color, 32, Vector2(3.0, 9.5), Vector3.UP, 160.0, -7.0,
		Vector2(0.5, 1.2), 1.1, true)
	LightWave.send(self, global_position + Vector3(0.0, 1.9, 0.0), 1.2, 26.0, 2.8)
	unlocked.emit(ability_id)

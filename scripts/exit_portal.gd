class_name ExitPortal
extends Node3D
## 光之門: old roots woven into a ring beside the start. Asleep until the stage
## objective is done; then its crystals light one after another, flowers open along
## the roots and light fills the ring. Touching it clears the stage.

signal reached

const VEIL := preload("res://shaders/portal_veil.gdshader")
const COL := Color(0.45, 1.15, 1.2)
const R := 1.6
const CENTER := Vector3(0.0, 1.95, -0.2)
const WAKE_TIME := 1.9

var active := false
var _ring: Node3D
var _veil: MeshInstance3D
var _veil_mat: ShaderMaterial
var _crystals: Array[ShaderMaterial] = []
var _flowers: Array[Node3D] = []
var _light: OmniLight3D
var _motes: CPUParticles3D
var _player: Node3D
var _done := false
var _t := 0.0


func _ready() -> void:
	add_to_group("exit_portal")
	_ring = Node3D.new()
	_ring.position = CENTER
	add_child(_ring)
	var bark := Sculpt.bark({"glow_color": Color("5de8e0"), "glow": 0.5, "veins": 0.35})

	# Three strands climb from each foot, braid around the ring and cross at the top.
	for side: float in [-1.0, 1.0]:
		for strand in 3:
			var phase := TAU * strand / 3.0
			var pts: Array[Vector3] = [Vector3(side * (1.5 + 0.42 * strand), -2.2, 0.35 - 0.4 * strand),
				Vector3(side * (0.95 + 0.25 * strand), -1.78, 0.22 - 0.24 * strand)]
			var end := 212.0 - strand * 16.0
			for i in 15:
				var deg := lerpf(38.0, end, i / 14.0)
				var a := deg_to_rad(-90.0 + side * deg)
				var braid := deg_to_rad(deg) * 3.2 + phase
				var r := R + 0.17 * cos(braid)
				pts.append(Vector3(cos(a) * r, sin(a) * r, 0.17 * sin(braid)))
			var radii: Array[float] = [0.24, 0.19, 0.155, 0.13, 0.10, 0.065, 0.02]
			Sculpt.part(_ring, Sculpt.tube(pts, radii, 5 + strand + int(side) * 3, 9, 0.11), bark)

	# Feet: worn stones holding the roots down.
	var stone := Sculpt.material({"moss": 0.95})
	for spec in [[-2.0, 0.9, 1], [-1.35, 0.62, 2], [-2.55, 0.5, 3], [1.95, 0.95, 4], [1.3, 0.55, 5], [2.55, 0.6, 6], [0.0, 0.5, 7]]:
		var s: float = spec[1]
		Sculpt.part(self, Sculpt.stone(Vector3(s * 1.4, s * 0.8, s * 1.1), 60 + int(spec[2]), 0.5), stone,
			Vector3(spec[0], s * 0.22, -0.35 - 0.12 * (int(spec[2]) % 3)), Vector3(0, spec[2], 0))

	# Crystals grow outward between the strands, from the feet up to the crown.
	for i in 9:
		var a := deg_to_rad(-90.0 + (i - 4) * 33.0 + 180.0)
		var out := Vector3(cos(a), sin(a), 0.0)
		var big := 1.0 - absf(i - 4) * 0.12
		var mat := Sculpt.facet(COL, 0.55, -0.1)
		mat.set_shader_parameter("lean", 0.7)
		mat.set_shader_parameter("charge", 0.05)
		_crystals.append(mat)
		for k in 3:
			var c := Sculpt.part(_ring, FX.crystal_prism(0.085 * big, (0.62 - 0.17 * k) * big, 6, 0.42), mat,
				out * (R + 0.12) + Vector3(-out.y, out.x, 0.0) * (k - 1) * 0.12 + Vector3(0, 0, 0.08 - 0.09 * k))
			c.rotation.z = a - PI * 0.5 + (k - 1) * 0.36

	# Closed flowers: they open when the gate wakes.
	var petal_mat := Sculpt.lit(Color(0.36, 0.72, 0.78), 0.45, 0.6)
	var petal := Sculpt.petal(0.3, 0.19, 0.06, 0.012, 2)
	for i in 7:
		var a := deg_to_rad(-52.0 + i * 47.0)
		var f := Node3D.new()
		f.position = Vector3(cos(a) * (R - 0.05), sin(a) * (R - 0.05), 0.28)
		f.rotation = Vector3(PI * 0.5 - 0.35, 0.0, a * 0.4)
		_ring.add_child(f)
		for k in 6:
			var hinge := Node3D.new()
			hinge.rotation.y = TAU * k / 6.0
			f.add_child(hinge)
			Sculpt.part(hinge, petal, petal_mat, Vector3(0, 0, 0.03))
		Sculpt.halo(f, Vector3(0, 0.1, 0), 0.26, Color(1.0, 0.8, 0.42, 0.6))
		f.scale = Vector3.ONE * 0.01
		_flowers.append(f)

	_veil_mat = ShaderMaterial.new()
	_veil_mat.shader = VEIL
	var disc := QuadMesh.new()
	disc.size = Vector2.ONE * (R * 2.0 + 0.05)
	_veil = Sculpt.part(_ring, disc, _veil_mat)
	_veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_light = OmniLight3D.new()
	_light.light_color = Color(0.45, 0.9, 1.0)
	_light.light_energy = 0.35
	_light.omni_range = 9.0
	_light.position = CENTER + Vector3(0, 0, 1.6)
	add_child(_light)

	_motes = CPUParticles3D.new()
	_motes.emitting = false
	_motes.amount = 34
	_motes.lifetime = 2.6
	_motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_motes.emission_sphere_radius = 1.7
	_motes.direction = Vector3.UP
	_motes.spread = 30.0
	_motes.gravity = Vector3(0.0, 0.5, 0.0)
	_motes.initial_velocity_min = 0.2
	_motes.initial_velocity_max = 0.7
	_motes.scale_amount_min = 0.5
	_motes.scale_amount_max = 1.2
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.2
	_motes.mesh = quad
	var mote := ShaderMaterial.new()
	mote.shader = preload("res://shaders/soft_mote.gdshader")
	mote.set_shader_parameter("tint", Color(0.5, 1.1, 1.15, 0.9))
	_motes.material_override = mote
	_motes.position = CENTER
	add_child(_motes)


## World position of the ring's middle.
func center() -> Vector3:
	return _ring.global_position


func activate() -> void:
	if active:
		return
	active = true
	var tw := create_tween()
	# The feet light first and the glow climbs both sides to the crown.
	for step in 5:
		tw.tween_callback(func() -> void:
			for i in [step, 8 - step]:
				var mat := _crystals[i]
				create_tween().tween_property(mat, "shader_parameter/charge", 0.8, 0.6).from(3.0)
			_sfx("orb", -7.0 + step, [0.75, 0.84, 1.0, 1.12, 1.5][step]))
		tw.tween_interval(0.17)
	tw.tween_callback(func() -> void:
		_motes.emitting = true
		LightWave.send(self, center(), 1.1, 24.0, 2.6)
		_sfx("checkpoint", -2.0, 0.9)
		FX.burst_3d(get_parent(), center(), COL, 40, Vector2(1.5, 5.0), Vector3.BACK, 180.0, 0.0, Vector2(0.3, 0.8), 1.1, true))
	tw.tween_method(func(k: float) -> void: _veil_mat.set_shader_parameter("open", k), 0.0, 1.0, 0.95) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(_light, "light_energy", 3.0, 0.8)
	for i in _flowers.size():
		tw.parallel().tween_property(_flowers[i], "scale", Vector3.ONE, 0.6).set_delay(0.1 * i) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## The slime is going through: the light swells.
func flare(duration: float) -> void:
	var tw := create_tween()
	tw.tween_method(func(k: float) -> void: _veil_mat.set_shader_parameter("flare", k), 0.0, 1.0, duration)
	tw.parallel().tween_property(_light, "light_energy", 3.8, duration)


func _process(delta: float) -> void:
	_t += delta
	if not active:
		# Asleep, a faint pulse wanders around the crystals.
		for i in _crystals.size():
			_crystals[i].set_shader_parameter("charge", 0.05 + 0.4 * pow(maxf(0.0, sin(_t * 1.1 - i * 0.5)), 6.0))
		return
	for i in _flowers.size():
		_flowers[i].rotation.y = sin(_t * 0.9 + i) * 0.16
	if _done:
		return
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
		return
	var d := _player.global_position + Vector3(0.0, 0.56, 0.0) - center()
	d.z = 0.0
	if d.length() < 1.55 and not bool(_player.get("_dead")):
		_done = true
		reached.emit()


func _sfx(id: String, volume: float, pitch: float) -> void:
	if has_node("/root/SFX"):
		get_node("/root/SFX").play(id, volume, pitch)

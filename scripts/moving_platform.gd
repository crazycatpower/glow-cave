@tool
class_name MovingPlatform
extends AnimatableBody3D
## A great seed pod, flat and mossy on top, that rides back and forth or up and down. With
## `hang` set it hangs on living roots: a lift from the ceiling above it, a ferry from a root
## strung along its whole ride. Without it, it floats on levitation crystals. It glows up
## while the slime is aboard.

const POD := preload("res://shaders/pod_boat.gdshader")
const MOTE_SHADER := preload("res://shaders/soft_mote.gdshader")

@export var size := Vector3(5.2, 1.1, 4.0)
@export var travel := Vector3(7.0, 0.0, 0.0)
@export var speed := 0.9
@export var phase_offset := 0.0
## How far above the middle of the ride the roots are tied (0 = it floats).
@export var hang := 0.0
## A lift that waits: it carries the slime up once it steps aboard, and comes back down
## for one standing at the bottom.
@export var waits := false

var _origin := Vector3.ZERO
var _ring: MeshInstance3D
var _ropes: Array[Node3D] = []
var _t := 0.0
var _vy := 0.0
var _carrying := false
var _sig: Array = []
var _pod: ShaderMaterial
var _aboard := 0.0


func _ready() -> void:
	_origin = position
	_t = phase_offset
	_rebuild()


func _rebuild() -> void:
	_sig = [size]
	for c in get_children():
		c.queue_free()

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	add_child(col)

	_pod = ShaderMaterial.new()
	_pod.shader = POD
	Sculpt.part(self, _hull(), _pod)
	# It ends in two curled tips, each with a drop of light.
	var stalk := Sculpt.bark({"stone_light": Color("4c665e"), "moss": 0.5})
	for side: float in [-1.0, 1.0]:
		var pts: Array[Vector3] = []
		for k in 9:
			var t := k / 8.0
			var a := t * 3.9
			var r := 0.34 * (1.0 - 0.62 * t)
			pts.append(Vector3(side * (size.x * 0.5 - 0.30 + 0.32 * minf(t * 3.0, 1.0) + r * sin(a) * 0.8), size.y * 0.16 + 0.58 * minf(t * 1.6, 1.0) - r * cos(a) + r, 0.55))
		var radii: Array[float] = [0.16, 0.11, 0.075, 0.05, 0.03]
		Sculpt.part(self, Sculpt.tube(pts, radii, 11, 8, 0.05), stalk).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		Sculpt.halo(self, pts[8] + Vector3(0.0, 0.0, 0.1), 0.55, Color(0.55, 1.0, 0.95, 0.55))

	# The light of the ring underneath, where it floats by itself.
	var rune_mat := StandardMaterial3D.new()
	rune_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rune_mat.albedo_color = Color(0.45, 1.25, 1.35)

	if hang > 0.0:
		_tie_roots()
	else:
		_levitate(rune_mat)

	if not Engine.is_editor_hint():
		_shed_motes()


## The pod itself: level on top over the whole ride, bellied underneath, blunt at the ends.
func _hull() -> ArrayMesh:
	var half := size * 0.5
	var at := func(u: float, v: float) -> Vector3:
		var s := u * 2.0 - 1.0
		var full := pow(maxf(1.0 - pow(absf(s), 6.0), 0.0), 0.5)
		var a := v * TAU
		var y := sin(a)
		var z := signf(cos(a)) * pow(absf(cos(a)), 0.72) * minf(half.z, 1.5) * (0.25 + 0.75 * full)
		if y >= 0.0:
			return Vector3(s * half.x * (1.0 - 0.015 * y), half.y - 0.10 * (1.0 - pow(y, 0.35)), z * (0.98 if y > 0.05 else 1.0))
		var ridge := 1.0
		return Vector3(s * half.x * (1.0 - 0.10 * y * y), half.y - 0.10 - (size.y - 0.02) * pow(-y, 0.85) * (0.30 + 0.70 * full) * ridge, z * ridge)
	var shade := func(u: float, v: float) -> Color:
		var y := sin(v * TAU)
		return Color(u, pow(maxf(-y, 0.0), 0.85), 1.0 if y > 0.03 else 0.0)
	return Sculpt.sheet(72, 36, at, shade, true)


## The roots that carry it: four strands from the slab up to where they are tied.
func _tie_roots() -> void:
	_ropes.clear()
	var bark := Sculpt.bark({"stone_light": Color("5b6f64")})
	var hung := Sculpt.bark({"stone_light": Color("5b6f64"), "moss": 0.35})
	var sway := RandomNumberGenerator.new()
	sway.seed = int(position.x * 5.0 + position.y * 3.0)
	for i in 4:
		var side := -1.0 if i % 2 == 0 else 1.0
		var rope := Node3D.new()
		rope.position = Vector3(side * size.x * (0.43 if i < 2 else 0.3), size.y * 0.3, -0.8 - 0.55 * float(i / 2))
		add_child(rope)
		# Made as long as they hang on the average, and eased a little longer or shorter as it
		# rides: pulled out from a short piece they would run straight as cables.
		var tall := maxf(hang - size.y * 0.3, 2.0)
		var phase := sway.randf() * TAU
		var lean := sway.randf_range(0.10, 0.42) * (1.0 if i < 2 else -1.0)
		var bends := maxi(8, int(tall * 1.5))
		for s in 3:  # three roots wound round each other, the last one hair-thin
			var pts: Array[Vector3] = []
			var radii: Array[float] = []
			var full: float = [0.115, 0.075, 0.035][s]
			for k in bends + 1:
				var t := k / float(bends)
				var y := t * tall
				var free := smoothstep(0.0, 2.0, y) * smoothstep(0.0, 1.2, tall - y)
				var a := y * (0.95 + 0.22 * s) * (1.0 if s < 2 else -1.0) + i * 2.1 + s * TAU / 3.0
				var wide := 0.09 + 0.05 * s + free * 0.09 * (1.0 + sin(y * 0.8 + phase))
				pts.append(Vector3(cos(a) * wide - side * lean * t * 1.6 + free * (0.30 * sin(y * 0.47 + phase) + 0.13 * sin(y * 1.13 + phase * 2.0)), y, sin(a) * wide + free * 0.2 * sin(y * 0.6 + phase + 2.0)))
				radii.append(full * (0.85 + 0.30 * sin(y * 0.9 + s * 2.0 + phase) + 0.9 * exp(-y * 1.6) + 1.3 * exp(-(tall - y) * 1.1)))
			Sculpt.part(rope, Sculpt.tube(pts, radii, 30 + i * 3 + s, 7, 0.14), hung).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for k in int(tall / 2.6):  # side roots, let go into the air
			var y := (k + sway.randf_range(0.4, 0.9)) * 2.6
			var free := smoothstep(0.0, 2.0, y) * smoothstep(0.0, 1.2, tall - y)
			var from := Vector3(-side * lean * y / tall * 1.6 + free * (0.30 * sin(y * 0.47 + phase) + 0.13 * sin(y * 1.13 + phase * 2.0)), y, 0.1)
			var way := 1.0 if sway.randf() < 0.5 else -1.0
			var fall := sway.randf_range(0.5, 1.3)
			var stray: Array[Vector3] = [from, from + Vector3(way * 0.22, -0.10, 0.05), from + Vector3(way * 0.34, -fall * 0.5, 0.08), from + Vector3(way * 0.26, -fall, 0.05)]
			Sculpt.part(rope, Sculpt.tube(stray, [0.045, 0.034, 0.022, 0.005] as Array[float], 70 + k, 5, 0.12), hung).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ropes.append(rope)
		# The root grips the edge of the slab.
		var grip: Array[Vector3] = [Vector3(0.0, 0.25, 0.0), Vector3(side * 0.16, 0.0, 0.35), Vector3(side * 0.22, -size.y * 0.5, 0.75),
			Vector3(side * 0.05, -size.y * 0.95, 0.5)]
		var thin: Array[float] = [0.12, 0.1, 0.07, 0.03]
		Sculpt.part(self, Sculpt.tube(grip, thin, 50 + i, 7), bark, rope.position)
	if travel.x != 0.0:
		var rail: Array[Vector3] = []
		var reach := absf(travel.x) + size.x * 0.5 + 1.6
		for k in 15:
			var t := k / 14.0
			rail.append(Vector3(lerpf(-reach, reach, t), hang + 0.12 * sin(t * 21.0) + 0.35 * pow(absf(t * 2.0 - 1.0), 3.0),
				-1.05 + 0.1 * sin(t * 13.0)))
		var thick: Array[float] = [0.34, 0.2, 0.17, 0.2, 0.34]
		var beam := Sculpt.part(self, Sculpt.tube(rail, thick, 77, 9, 0.12), bark, _origin)
		beam.top_level = true
	_stretch_roots()


func _wait_and_carry(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Player
	if player == null:
		return
	var from := player.global_position - global_position - Vector3(0.0, size.y * 0.5, 0.0)
	var over := absf(from.x) < size.x * 0.5
	var goal := _origin.y + (travel.y if player.global_position.y > _origin.y else -travel.y)
	if over and from.y > -0.3 and from.y < 1.2:
		if player._stuck:
			_carrying = true
	elif absf(from.x) > size.x * 0.5 + 0.8 or from.y > 3.0:
		_carrying = false
	if _carrying:
		goal = _origin.y + travel.y
	elif over and from.y < 0.0 and goal < position.y:
		goal = position.y  # never down onto a slime below it
	var left := goal - position.y
	var want := signf(left) * minf(6.0, sqrt(2.0 * 5.0 * absf(left)))
	_vy = move_toward(_vy, want, 7.0 * delta)
	if absf(left) < 0.03 and absf(_vy) < 0.6:
		_vy = 0.0
		position.y = goal
	else:
		position.y = clampf(position.y + _vy * delta, _origin.y - travel.y, _origin.y + travel.y)


func _stretch_roots() -> void:
	var up := hang - (position.y - _origin.y) - size.y * 0.3
	for rope in _ropes:
		rope.scale.y = maxf(up, 0.5) / maxf(hang - size.y * 0.3, 2.0)


func _levitate(rune_mat: Material) -> void:
	var tor := TorusMesh.new()
	tor.inner_radius = minf(size.x * 0.34, 1.35)
	tor.outer_radius = tor.inner_radius + 0.045
	tor.rings = 24
	tor.ring_segments = 6
	_ring = MeshInstance3D.new()
	_ring.mesh = tor
	_ring.material_override = rune_mat
	_ring.position = Vector3(0.0, -size.y * 0.58, 0.0)
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)

	# Glowing levitation crystals hanging under the slab.
	var cmat := Sculpt.facet(Color(0.32, 0.98, 1.08), 0.5, -0.1)
	var n := clampi(int(size.x / 1.25), 3, 5)
	for i in n:
		var t := (float(i) + 0.5) / float(n)
		var core := MeshInstance3D.new()
		core.mesh = FX.crystal_prism(0.15 + 0.06 * sin(t * PI), 0.52 + 0.45 * sin(t * PI))
		core.material_override = cmat
		core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		core.position = Vector3(lerpf(-size.x * 0.36, size.x * 0.36, t), -size.y * 0.42, 0.25 * sin(t * 7.0))
		core.rotation = Vector3(PI, t * 4.0, 0.0)
		add_child(core)

	var light := OmniLight3D.new()
	light.light_color = Color(0.32, 0.96, 1.0)
	light.light_energy = 1.55
	light.omni_range = 6.5
	light.omni_attenuation = 1.45
	light.position = Vector3(0.0, -0.75, 0.55)
	add_child(light)


func _shed_motes() -> void:
	var sp := CPUParticles3D.new()
	var pq := QuadMesh.new()
	pq.size = Vector2(0.18, 0.18)
	sp.mesh = pq
	var pm := ShaderMaterial.new()
	pm.shader = MOTE_SHADER
	pm.set_shader_parameter("tint", Color(0.5, 1.3, 1.4, 0.78))
	sp.material_override = pm
	sp.amount = 10
	sp.lifetime = 2.4
	sp.preprocess = 2.4
	sp.local_coords = false
	sp.position = Vector3(0.0, -size.y * 0.65, 0.2)
	sp.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	sp.emission_box_extents = Vector3(size.x * 0.38, 0.1, 0.6)
	sp.direction = Vector3.DOWN
	sp.spread = 25.0
	sp.gravity = Vector3(0.0, -0.15, 0.0)
	sp.initial_velocity_min = 0.1
	sp.initial_velocity_max = 0.35
	sp.scale_amount_min = 0.5
	sp.scale_amount_max = 1.05
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
	sp.color_ramp = ramp
	add_child(sp)


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		if [size] != _sig:
			_rebuild()
		return
	if waits:
		_wait_and_carry(delta)
	else:
		_t += delta * speed
		position = _origin + travel * sin(_t)
	if not _ropes.is_empty() and travel.y != 0.0:
		_stretch_roots()
	if _pod:
		var rider := get_tree().get_first_node_in_group("player") as Node3D
		var on := false
		if rider:
			var from := rider.global_position - global_position
			on = absf(from.x) < size.x * 0.5 + 0.3 and from.y > 0.0 and from.y < size.y * 0.5 + 1.3
		var was := _aboard
		_aboard = move_toward(_aboard, 1.0 if on else 0.0, delta * (2.2 if on else 0.8))
		if _aboard != was:
			_pod.set_shader_parameter("aboard", smoothstep(0.0, 1.0, _aboard))
	if _ring:
		_ring.rotation.y = _t * 1.4

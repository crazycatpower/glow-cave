class_name StageBarrier
extends StaticBody3D
## A column of rock-like barrier filling map cells.
## mode "seal" (S): boulders wedged in the passage and gripped by great roots around a
##   closed golden lotus. Nothing breaks it; when the stage objective is done the light comes home,
##   the flower opens, the roots let go and the stones tumble away, opening the shortcut.
## mode "arena" (G): a boss-arena gate. Open (no collision, invisible) until the
##   boss fight starts, then black roots shoot out of floor and ceiling and knot in the
##   middle; they draw back again when the boss falls.

const OPEN_TIME := 2.0

@export_enum("seal", "arena") var mode := "seal"
@export var size := Vector3(2.0, 4.0, 4.4)

var closed := true
var _col: CollisionShape3D
var _vis: Node3D
var _rune: Node3D
var _roots: Array[Node3D] = []
var _stones: Array[Node3D] = []
var _glow: OmniLight3D
var _briar: ShaderMaterial
var _heart: MeshInstance3D
var _petals: Array[MeshInstance3D] = []
var _bud_mats: Array[ShaderMaterial] = []
## Arena gate: the light in it, the boss's own.
var tint := Color(0.45, 0.35, 1.0):
	set(v):
		tint = v
		if _briar:
			_briar.set_shader_parameter("tint", Vector3(v.r, v.g, v.b))
			(_heart.material_override as ShaderMaterial).set_shader_parameter("tint", Color(v, 0.13))
var _t := 0.0


func _ready() -> void:
	add_to_group("stage_barrier")
	_col = CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	_col.shape = sh
	add_child(_col)
	_vis = Node3D.new()
	add_child(_vis)
	if mode == "seal":
		_build_seal()
	else:
		_build_arena()
		add_to_group("slick")  # nothing grips the arena wall
		closed = false
		_col.disabled = true
		_vis.visible = false


func _build_seal() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(position.x * 13.0 + position.y * 7.0)
	var stone := Sculpt.material({"moss": 0.75, "stone_light": Color("3a4f5c")})
	# Fallen rocks, no two alike: the big ones behind, smaller ones caught in between.
	var y := -size.y * 0.5
	var k := 0
	while y < size.y * 0.5 - 0.2:
		var tall := rng.randf_range(0.95, 1.5)
		for z: float in [-1.35, 0.1, 1.3]:
			var sz := Vector3(size.x * rng.randf_range(0.80, 1.10), tall * rng.randf_range(1.05, 1.45), size.z * rng.randf_range(0.34, 0.44))
			var at := Vector3(rng.randf_range(-0.22, 0.22), y + tall * 0.5 + rng.randf_range(-0.28, 0.28), z + rng.randf_range(-0.2, 0.2))
			_stones.append(Sculpt.part(_vis, Sculpt.stone(sz, 700 + k, rng.randf_range(0.72, 0.92), 0.17), stone, at,
				Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.5, 0.5), rng.randf_range(-0.35, 0.35))))
			k += 1
		y += tall * 0.86
	for i in 5:
		var sz := Vector3.ONE * rng.randf_range(0.4, 0.75)
		_stones.append(Sculpt.part(_vis, Sculpt.stone(sz, 760 + i, 0.8, 0.15), stone, Vector3(rng.randf_range(-0.8, 0.8),
			lerpf(-0.42, 0.40, i / 4.0) * size.y, size.z * 0.5 - 0.1), Vector3(rng.randf(), rng.randf(), rng.randf()) * TAU))

	# Three great roots wind round each other down the front and swell out of the rock at
	# both ends; thinner ones hold on to whatever they pass.
	var bark := Sculpt.bark({"stone_light": Color("5b6f64")})
	var face := size.z * 0.5
	for i in 3:
		var pts: Array[Vector3] = []
		var turn := TAU * i / 3.0 + rng.randf_range(-0.3, 0.3)
		for n in 11:
			var t := n / 10.0
			var belly := 0.34 + 0.40 * sin(t * PI)  # they part around the amber
			pts.append(Vector3(cos(turn + t * 4.4) * belly, lerpf(-0.60, 0.60, t) * size.y, face + 0.02 + 0.30 * sin(turn + t * 4.4)))
		var radii: Array[float] = [0.42, 0.27, 0.19, 0.17, 0.20, 0.28, 0.42]
		_roots.append(Sculpt.part(_vis, Sculpt.tube(pts, radii, 20 + i, 11), bark))
	for i in 9:
		var pts: Array[Vector3] = []
		var out := i % 3 == 0
		var off := rng.randf_range(-0.8, 0.8)
		var from := rng.randf_range(-0.55, -0.1)
		for n in 8:
			var t := n / 7.0
			var sway := sin(t * rng.randf_range(4.2, 5.4) + i * 1.7) * 0.45 + off * (1.0 - t)
			var up := lerpf(from, 0.56, t) * size.y
			pts.append(Vector3(size.x * 0.54, up, sway * 1.4 + 0.7) if out else Vector3(clampf(sway, -1.0, 1.0), up, face + 0.12 + 0.12 * sin(t * 7.0 + i)))
		var radii: Array[float] = [0.02, 0.05, 0.07, 0.09, 0.13]
		_roots.append(Sculpt.part(_vis, Sculpt.tube(pts, radii, 40 + i), bark))

	# The flower the light will wake: two rings of golden petals closed round a drop of light.
	_rune = Node3D.new()
	_rune.position = Vector3(0.0, -0.15, face + 0.42)
	_vis.add_child(_rune)
	var gold := Vector3(1.0, 0.47, 0.10)
	for part in 2:
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/echo_bud.gdshader")
		m.set_shader_parameter("tint", gold)
		m.set_shader_parameter("core", float(part))
		_bud_mats.append(m)
	var drop := SphereMesh.new()
	drop.radius = 0.105
	drop.height = 0.27
	Sculpt.part(_rune, drop, _bud_mats[1], Vector3(0.0, 0.10, 0.0)).scale = Vector3.ONE * 1.6
	for i in 12:
		var turn := Node3D.new()
		turn.rotation.y = i * TAU / 12.0
		turn.position.y = -0.45
		_rune.add_child(turn)
		var leaf := Sculpt.part(turn, CollectibleOrb._petal(), _bud_mats[0], Vector3.ZERO)
		leaf.scale = Vector3.ONE * (2.0 if i % 2 == 0 else 1.62)
		leaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_petals.append(leaf)
	_unfold(0.0)
	Sculpt.halo(_rune, Vector3(0.0, 0.15, -0.35), 3.0, Color(1.0, 0.60, 0.24, 0.10))
	_glow = OmniLight3D.new()
	_glow.light_color = Color("ffb454")
	_glow.light_energy = 0.6
	_glow.omni_range = 4.5
	_glow.position = Vector3(0.3, 0.0, face + 1.6)
	_vis.add_child(_glow)


## 0 closed, 1 wide open.
func _unfold(how_far: float) -> void:
	for i in _petals.size():
		_petals[i].rotation.x = lerpf(-0.06, 1.25 if i % 2 == 0 else 0.80, how_far)
	_bud_mats[1].set_shader_parameter("open", how_far)


func _build_arena() -> void:
	_briar = ShaderMaterial.new()
	_briar.shader = preload("res://shaders/arena_briar.gdshader")
	_briar.set_shader_parameter("half_way", size.y * 0.5)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(position.x * 13.0 + position.y * 7.0)
	var st := SurfaceTool.new()
	var ropes := 11
	for i in ropes:
		# A few great roots wind around each other; thin ones run through between them.
		var great := i < 4
		var turn := TAU * i / 4.0 + rng.randf_range(-0.4, 0.4)
		var z0 := lerpf(-size.z * 0.36, size.z * 0.34, float(i % 4) / 3.0) if not great else 0.0
		var wide := rng.randf_range(0.42, 0.56) if great else rng.randf_range(0.25, 0.75)
		var twist := rng.randf_range(1.5, 2.1) * (1.0 if great or i % 2 == 0 else -1.0)
		var pts: Array[Vector3] = []
		var n := maxi(6, int(size.y / 0.8))
		for k in n + 1:
			var u := float(k) / n
			var spread := 1.0 + 1.1 * pow(absf(u - 0.5) * 2.0, 3.0)  # it spreads where it takes hold
			var ang := turn + twist * u * PI
			pts.append(Vector3(cos(ang) * wide * spread, lerpf(-size.y * 0.5 - 0.35, size.y * 0.5 + 0.35, u),
				z0 + sin(ang) * wide * (1.5 if great else 0.8) * spread) + Vector3(rng.randf_range(-0.08, 0.08), rng.randf_range(-0.15, 0.15), 0.0))
		var fat := rng.randf_range(0.20, 0.27) if great else rng.randf_range(0.06, 0.12)
		var pace := rng.randf()
		var tube := Sculpt.tube(pts, [fat * 1.7, fat, fat * 0.72, fat * 0.95, fat * 1.8], rng.randi() % 999, 10 if great else 7, 0.12, pace)
		st.append_from(tube, 0, Transform3D())
		var thorns := int(size.y * (1.9 if great else 1.1))
		for k in thorns:
			var f := (k + rng.randf_range(0.2, 0.8)) / thorns * n
			var j := clampi(int(f), 0, n - 1)
			var at := pts[j].lerp(pts[j + 1], f - j)
			var along := (pts[j + 1] - pts[j]).normalized()
			var side := Vector3(-1.0 if rng.randf() < 0.5 else 1.0, 0.0, rng.randf_range(-0.3, 0.9))
			var out := (side - along * side.dot(along) + along * rng.randf_range(-0.5, 0.5)).normalized()
			var thorn := HazardBramble._make_curved_thorn(rng.randf_range(0.05, 0.085) * (1.3 if great else 0.9), rng.randf_range(0.34, 0.66) * (1.15 if great else 0.75),
				rng.randf_range(-0.16, 0.16))
			var placed := SurfaceTool.new()
			placed.append_from(thorn, 0, Transform3D(Basis(Quaternion(Vector3.UP, out)), at))
			st.append_from(_rooted(placed.commit(), at, pace), 0, Transform3D())
	Sculpt.part(_vis, st.commit(), _briar).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_heart = Sculpt.halo(_vis, Vector3(0.0, 0.0, -0.9), size.y * 0.85, Color(tint, 0.13))


## A thorn grows out of its root at `at`, when that root has come so far.
static func _rooted(mesh: ArrayMesh, at: Vector3, pace: float) -> ArrayMesh:
	var arr := mesh.surface_get_arrays(0)
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	uv.resize((arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	uv2.resize(uv.size())
	uv.fill(Vector2(at.x, at.y))
	uv2.fill(Vector2(at.z, pace))
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out


func _process(delta: float) -> void:
	_t += delta
	if mode == "seal" and closed:
		_glow.light_energy = 0.6 + 0.2 * sin(_t * 1.6)
		_unfold(0.035 + 0.035 * sin(_t * 1.6))  # it breathes


## Seal: crumble away. Arena gate: sink back down.
func open() -> void:
	if not closed:
		return
	closed = false
	if mode == "seal":
		_break_seal()
	else:
		_col.set_deferred("disabled", true)
		var tw := create_tween()
		tw.tween_method(_grow, 1.0, 0.0, 1.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(_vis.hide)


## The flower opens, the roots wither, and the stones fall out from the top down.
func _break_seal() -> void:
	_sfx("crumble_warn", 0.0, 0.5)
	var tw := create_tween()
	tw.tween_property(_glow, "light_energy", 3.6, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_method(_unfold, 0.04, 1.0, 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(_rune, "scale", Vector3.ONE * 1.2, 0.8)
	for i in _roots.size():  # they let go and draw back into the rock, one up, the next down
		var away := size.y * (1.25 if i % 2 == 0 else -1.25)
		tw.parallel().tween_property(_roots[i], "position:y", away, 0.75).set_delay(0.38 + 0.03 * i).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(_roots[i], "rotation:y", 0.5 if i % 2 == 0 else -0.5, 0.75).set_delay(0.38 + 0.03 * i)
	tw.tween_callback(func() -> void:
		_col.disabled = true
		_rune.hide()
		for root in _roots:
			root.hide()
		_sfx("crumble_break", 1.0, 0.55)
		LightWave.send(self, to_global(_rune.position), 1.0, 18.0, 2.0)
		FX.burst_3d(get_parent(), to_global(_rune.position), Color(1.4, 0.95, 0.4), 40,
			Vector2(2.0, 8.0), Vector3.BACK, 100.0, -6.0, Vector2(0.4, 1.1), 1.0, true)
		for i in _stones.size():
			_drop_stone(i))
	tw.tween_property(_glow, "light_energy", 0.0, 0.8)
	tw.tween_interval(0.9)
	tw.tween_callback(_vis.hide)


func _drop_stone(i: int) -> void:
	var m := _stones[i]
	var from := m.position
	var spin := Vector3(sin(i * 1.7), sin(i * 2.9), cos(i * 2.3)) * 3.4
	var push := Vector3(1.6 + 1.3 * absf(sin(i * 3.1)), 1.2 + absf(cos(i * 1.3)), sin(i * 2.1) * 1.5)
	var floor_at := -size.y * 0.5 + 0.2
	var tw := create_tween()
	tw.tween_interval((from.y - floor_at) / size.y * -0.18 + 0.2)
	tw.tween_method(func(t: float) -> void:
		m.position = from + push * t + Vector3.DOWN * 9.0 * t * t
		m.position.y = maxf(m.position.y, floor_at)
		m.rotation = spin * minf(t, 0.8)
		m.scale = Vector3.ONE * (1.0 - smoothstep(0.65, 1.1, t))
		, 0.0, 1.1, 1.1)
	if i % 4 == 0:
		tw.parallel().tween_callback(func() -> void:
			FX.burst_3d(get_parent(), to_global(Vector3(push.x * 0.5, floor_at, 0.6)), Color(0.5, 0.56, 0.6, 0.6), 12,
				Vector2(1.0, 3.6), Vector3.UP, 80.0, -3.0, Vector2(0.8, 2.2), 1.0, false)).set_delay(0.55)


func _sfx(id: String, volume: float, pitch: float) -> void:
	if has_node("/root/SFX"):
		get_node("/root/SFX").play(id, volume, pitch)


## Arena gate: rise up and block (the boss fight starts).
func close() -> void:
	if closed:
		return
	closed = true
	_col.set_deferred("disabled", false)
	_vis.visible = true
	_grow(0.0)
	var tw := create_tween()
	tw.tween_method(_grow, 0.0, 1.0, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for up: float in [1.0, -1.0]:
		FX.burst_3d(get_parent(), global_position + Vector3(0.0, -up * size.y * 0.46, 0.6), Color(tint * 0.8, 0.7), 12,
			Vector2(2.0, 5.0), Vector3.UP * up, 40.0, -10.0, Vector2(0.3, 0.7), 0.5, true)
	LightWave.send(get_parent(), global_position, 0.7, 9.0, 0.9)
	if has_node("/root/SFX"):
		get_node("/root/SFX").play("crumble_warn", -2.0, 0.6)


func _grow(how_far: float) -> void:
	_briar.set_shader_parameter("grow", how_far)
	(_heart.material_override as ShaderMaterial).set_shader_parameter("tint", Color(tint, 0.13 * how_far * how_far))

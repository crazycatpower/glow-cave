@tool
class_name DashCrystal
extends Node3D
## A seed head of light adrift in the air: hair upon hair with a star of down at each end.
## The slime wraps round it and hangs there; the down scatters, and grows back when it lets go.

const MOTE_SHADER := preload("res://shaders/soft_mote.gdshader")

@export var respawn_time := 2.4
@export var crystal_color := Color(0.3, 1.35, 1.0)

static var _down: ArrayMesh
var _head: Node3D
var _hair: ShaderMaterial
var _halo: MeshInstance3D
var _light: OmniLight3D
var _ready_flag := true
var _cooldown := 0.0
var _t := 0.0


func _ready() -> void:
	_t = randf() * TAU
	_build()


func _build() -> void:
	for c in get_children():
		c.queue_free()

	_head = Node3D.new()
	add_child(_head)
	_hair = ShaderMaterial.new()
	_hair.shader = preload("res://shaders/seed_clock.gdshader")
	var down := Sculpt.part(_head, _seed_head(), _hair)
	down.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	down.extra_cull_margin = 1.0
	# The seed in the middle, ribbed, with a light in it.
	var husk: Array[Vector2] = [Vector2(0.004, -0.15), Vector2(0.045, -0.10), Vector2(0.085, -0.01), Vector2(0.078, 0.06), Vector2(0.035, 0.115), Vector2(0.004, 0.13)]
	Sculpt.part(_head, Sculpt.lathe(husk, 20, [], 0.12, 7), Sculpt.lit(Color(0.62, 1.0, 0.80), 1.5, 0.35, 0.7)) \
		.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_halo = Sculpt.halo(self, Vector3(0.0, 0.0, -0.1), 2.3, Color(0.32, 1.15, 0.98, 0.20))

	_light = OmniLight3D.new()
	_light.light_color = Color(0.35, 1.0, 0.82)
	_light.light_energy = 1.75
	_light.omni_range = 5.8
	_light.omni_attenuation = 1.4
	add_child(_light)


## The hairs, spread evenly over a ball: a thin strip and a small square for each.
static func _seed_head() -> ArrayMesh:
	if _down:
		return _down
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var many := 170
	for i in many:
		var y := 1.0 - 2.0 * (i + 0.5) / many
		var turn := i * 2.399963
		var r := sqrt(1.0 - y * y)
		var luck := fposmod(sin(i * 12.9898) * 43758.5453, 1.0)
		st.set_normal(Vector3(cos(turn) * r, y, sin(turn) * r))
		for tip in 2:
			st.set_color(Color(luck, tip, 0.0))
			for k: Vector2 in [Vector2(0, -1), Vector2(1, -1), Vector2(1, 1), Vector2(0, -1), Vector2(1, 1), Vector2(0, 1)]:
				st.set_uv(Vector2(1.0, 0.0) if tip == 1 else k)
				st.set_uv2(Vector2(k.x * 2.0 - 1.0, k.y))
				st.add_vertex(Vector3.ZERO)
	_down = st.commit()
	_down.custom_aabb = AABB(Vector3.ONE * -0.9, Vector3.ONE * 1.8)
	return _down


func _open(how_far: float) -> void:
	_hair.set_shader_parameter("open", how_far)


func _hug(k: float) -> void:
	_hair.set_shader_parameter("held", k)


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_t += delta
	var bob := sin(_t * 1.5) * 0.12
	if _head:
		_head.position = Vector3(sin(_t * 0.7) * 0.05, bob, 0.0)
		_head.rotation = Vector3(0.0, _t * 0.25, sin(_t * 0.9) * 0.12)
	if _halo:
		_halo.position.y = bob
		_halo.scale = Vector3.ONE * (0.94 + 0.10 * sin(_t * 3.5))

	if not _ready_flag:
		# It only grows back once the slime has let go of it.
		var holder := get_tree().get_first_node_in_group("player") as Player
		if holder and holder._anchored and holder._anchor_pos.distance_to(global_position) < 0.5:
			return
		_cooldown -= delta
		if _cooldown <= 0.0:
			_reform()
		return

	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player:
		var d := global_position.distance_to(player.global_position + Vector3(0.0, 0.4, 0.0))
		if d < 0.95:
			_trigger(player)


## The slime wraps around it and hangs from it (see Player.on_dash_crystal).
func _trigger(player: Node3D) -> void:
	_ready_flag = false
	_cooldown = 1.0
	_light.light_energy = 3.5
	# Pressed in for a moment, then the down stands out all round the slime that holds it.
	var tw := create_tween()
	tw.tween_method(_open, 1.0, 0.5, 0.10)
	tw.tween_method(_open, 0.5, 1.0, 0.12)
	tw.parallel().tween_method(_hug, 0.0, 1.0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if player.has_method("on_dash_crystal"):
		player.on_dash_crystal(global_position)
	if has_node("/root/SFX"):
		get_node("/root/SFX").play("crystal_refresh", -2.5, randf_range(0.96, 1.06))
	FX.burst_3d(get_parent(), global_position, crystal_color, 22,
		Vector2(0.7, 3.0), Vector3.UP, 180.0, -0.7, Vector2(0.35, 0.8), 1.7, true)


func _reform() -> void:
	_ready_flag = true
	_hug(0.0)
	create_tween().tween_method(_open, 0.0, 1.0, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_light.light_energy = 1.75

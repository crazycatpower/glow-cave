class_name StageBarrier
extends StaticBody3D
## A column of rock-like barrier filling map cells.
## mode "seal" (S): an old root-and-stone seal with a dim amber rune. Nothing breaks
##   it; it crumbles away when the stage objective is done, opening the shortcut.
## mode "arena" (G): a boss-arena gate. Open (no collision, invisible) until the
##   boss fight starts, then a wall of violet thorn-crystal rises; it sinks again
##   when the boss falls.

const ROCK_MAT := preload("res://materials/rock_material.tres")

@export_enum("seal", "arena") var mode := "seal"
@export var size := Vector3(2.0, 4.0, 4.4)

var closed := true
var _col: CollisionShape3D
var _vis: Node3D
var _rune_mat: StandardMaterial3D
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
	var n := maxi(1, int(round(size.y / 2.0)))
	for i in n:
		var m := MeshInstance3D.new()
		m.mesh = FX.faceted_slab(Vector3(size.x * 1.02, 2.05, size.z * 0.9), 700 + i, 0.1)
		m.material_override = ROCK_MAT
		m.position = Vector3(0.0, -size.y * 0.5 + 1.0 + i * 2.0, 0.0)
		_vis.add_child(m)
	_rune_mat = StandardMaterial3D.new()
	_rune_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rune_mat.albedo_color = Color(0.9, 0.6, 0.25)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.42
	tm.outer_radius = 0.52
	ring.mesh = tm
	ring.material_override = _rune_mat
	ring.rotation.x = PI * 0.5
	ring.position = Vector3(0.0, 0.0, size.z * 0.46)
	_vis.add_child(ring)
	var dot := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.14
	sm.height = 0.28
	dot.mesh = sm
	dot.material_override = _rune_mat
	dot.position = Vector3(0.0, 0.0, size.z * 0.46)
	_vis.add_child(dot)


func _build_arena() -> void:
	var mat := FX.crystal_material(Color(0.75, 0.35, 1.25), 0.6)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(position.x * 13.0 + position.y * 7.0)
	var cols := 5
	for i in cols:
		var t := (float(i) + 0.5) / float(cols)
		var m := MeshInstance3D.new()
		m.mesh = FX.crystal_prism(rng.randf_range(0.3, 0.45), size.y * rng.randf_range(0.85, 1.05))
		m.material_override = mat
		m.position = Vector3(rng.randf_range(-0.3, 0.3), -size.y * 0.5, lerpf(-size.z * 0.45, size.z * 0.45, t))
		m.rotation = Vector3(rng.randf_range(-0.1, 0.1), rng.randf_range(0.0, TAU), rng.randf_range(-0.08, 0.08))
		_vis.add_child(m)


func _process(delta: float) -> void:
	_t += delta
	if mode == "seal" and closed and _rune_mat:
		_rune_mat.albedo_color = Color(0.9, 0.6, 0.25) * (0.6 + 0.4 * sin(_t * 1.6))


## Seal: crumble away. Arena gate: sink back down.
func open() -> void:
	if not closed:
		return
	closed = false
	_col.set_deferred("disabled", true)
	if mode == "seal":
		var tw := create_tween()
		_rune_mat.albedo_color = Color(1.6, 1.2, 0.6)
		tw.tween_interval(0.35)
		tw.tween_property(_vis, "scale", Vector3(1.0, 0.02, 1.0), 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(_vis, "position:y", -size.y * 0.5, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(_vis.hide)
		for i in 4:
			FX.burst_3d(get_parent(), global_position + Vector3(0.0, -size.y * 0.5 + size.y * (i + 0.5) / 4.0, 0.0),
				Color(0.45, 0.42, 0.38, 0.9), 10, Vector2(1.5, 4.5), Vector3.UP, 160.0, -14.0, Vector2(0.3, 0.8), 0.8, false)
		if has_node("/root/SFX"):
			get_node("/root/SFX").play("crumble_break", -1.0, 0.7)
	else:
		var tw := create_tween()
		tw.tween_property(_vis, "position:y", -size.y, 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(_vis.hide)


## Arena gate: rise up and block (the boss fight starts).
func close() -> void:
	if closed:
		return
	closed = true
	_col.set_deferred("disabled", false)
	_vis.visible = true
	_vis.position.y = -size.y
	var tw := create_tween()
	tw.tween_property(_vis, "position:y", 0.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	FX.burst_3d(get_parent(), global_position + Vector3(0.0, -size.y * 0.5, 0.0), Color(0.75, 0.35, 1.25), 14,
		Vector2(2.0, 5.0), Vector3.UP, 40.0, -10.0, Vector2(0.3, 0.7), 0.6, true)
	if has_node("/root/SFX"):
		get_node("/root/SFX").play("crumble_warn", -2.0, 0.6)

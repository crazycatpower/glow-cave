class_name TreasureChest
extends Node3D
## 光核寶箱: a sealed stone chest at a stage's far end. The slime opens it by
## touching it; the lid lifts, a light core rises and flies into the slime.
## Opening it completes the stage objective (the shortcut seal then opens).

signal opened

const ROCK_MAT := preload("res://materials/rock_material.tres")

@export var core_color := Color(1.35, 1.1, 0.55)

var _lid: Node3D
var _core: MeshInstance3D
var _light: OmniLight3D
var _seams: StandardMaterial3D
var _player: Node3D
var _open := false
var _t := 0.0


func _ready() -> void:
	add_to_group("treasure_chest")
	_build()


func _build() -> void:
	var base := MeshInstance3D.new()
	base.mesh = FX.faceted_slab(Vector3(1.9, 0.95, 1.3), 501, 0.05)
	base.material_override = ROCK_MAT
	base.position = Vector3(0.0, 0.48, 0.0)
	add_child(base)

	_seams = StandardMaterial3D.new()
	_seams.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_seams.albedo_color = core_color
	var band := BoxMesh.new()
	band.size = Vector3(1.96, 0.07, 1.36)
	var b := MeshInstance3D.new()
	b.mesh = band
	b.material_override = _seams
	b.position = Vector3(0.0, 0.95, 0.0)
	add_child(b)
	for x in [-0.55, 0.55]:
		var v := MeshInstance3D.new()
		var vm := BoxMesh.new()
		vm.size = Vector3(0.07, 0.8, 1.36)
		v.mesh = vm
		v.material_override = _seams
		v.position = Vector3(x, 0.5, 0.0)
		add_child(v)

	# Lid hinges at the back edge.
	_lid = Node3D.new()
	_lid.position = Vector3(0.0, 0.97, -0.62)
	add_child(_lid)
	var lid := MeshInstance3D.new()
	lid.mesh = FX.faceted_slab(Vector3(2.0, 0.42, 1.34), 502, 0.05)
	lid.material_override = ROCK_MAT
	lid.position = Vector3(0.0, 0.2, 0.62)
	_lid.add_child(lid)
	var rune := MeshInstance3D.new()
	var rm := SphereMesh.new()
	rm.radius = 0.16
	rm.height = 0.32
	rune.mesh = rm
	rune.material_override = _seams
	rune.position = Vector3(0.0, 0.22, 1.3)
	_lid.add_child(rune)

	_core = MeshInstance3D.new()
	_core.mesh = FX.crystal_prism(0.22, 0.6, 6, 0.4)
	_core.material_override = FX.crystal_material(core_color, 1.4)
	_core.position = Vector3(0.0, 0.6, 0.0)
	_core.visible = false
	add_child(_core)

	_light = OmniLight3D.new()
	_light.light_color = Color(core_color.r / 1.35, core_color.g / 1.35, core_color.b / 1.35)
	_light.light_energy = 0.9
	_light.omni_range = 6.0
	_light.position = Vector3(0.0, 1.4, 0.8)
	add_child(_light)


func _process(delta: float) -> void:
	_t += delta
	if not _open:
		_seams.albedo_color = core_color * (0.75 + 0.25 * sin(_t * 2.4))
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
	var tw := create_tween()
	tw.tween_property(_lid, "rotation:x", -1.9, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(_light, "light_energy", 3.5, 0.4)
	_core.visible = true
	tw.tween_property(_core, "position:y", 2.6, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(_core, "rotation:y", TAU * 2.0, 0.9)
	tw.tween_callback(_fly_into_player)
	if has_node("/root/SFX"):
		get_node("/root/SFX").play("goal", -2.0, 1.0)
	FX.burst_3d(get_parent(), global_position + Vector3(0.0, 1.0, 0.0), core_color, 26,
		Vector2(2.0, 6.0), Vector3.UP, 70.0, -4.0, Vector2(0.3, 0.8), 1.0, true)


func _fly_into_player() -> void:
	var tw := create_tween()
	var start := _core.global_position
	tw.tween_method(func(k: float) -> void:
		if is_instance_valid(_player):
			var target := _player.global_position + Vector3(0.0, 0.6, 0.0)
			_core.global_position = start.lerp(target, k) + Vector3(0.0, sin(k * PI) * 1.2, 0.0)
		, 0.0, 1.0, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		_core.visible = false
		_light.light_energy = 0.6
		if is_instance_valid(_player):
			FX.burst_3d(get_parent(), _player.global_position + Vector3(0.0, 0.6, 0.0), core_color, 20,
				Vector2(1.5, 4.5), Vector3.UP, 180.0, -3.0, Vector2(0.3, 0.6), 0.7, true)
			if _player.has_method("heal"):
				_player.heal(99)
			if _player.get("visual") and _player.visual.has_method("celebrate"):
				_player.visual.celebrate(1.0)
		opened.emit())

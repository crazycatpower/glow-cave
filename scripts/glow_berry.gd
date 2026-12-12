class_name GlowBerry
extends Node3D
## A ripe berry shaken off a BerryVine. It drops, bounces once or twice and glows on
## the ground for a while; 同化 (J) next to it soaks up its light (the slime takes on
## its colour, like an absorbed crystal).

const R := 0.11
const LIFE := 30.0

var crystal_color := Color(0.5, 1.4, 0.9)
var vel := Vector3.ZERO

var _resting := false
var _t := 0.0
var _mat: StandardMaterial3D
var _exclude: Array[RID] = []


func _ready() -> void:
	add_to_group("absorbable")
	var c := crystal_color
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(c.r * 0.35, c.g * 0.35, c.b * 0.35)
	_mat.emission_enabled = true
	_mat.emission = c
	_mat.emission_energy_multiplier = 1.8
	_mat.roughness = 0.3
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = R
	s.height = R * 2.0
	s.radial_segments = 10
	s.rings = 5
	mi.mesh = s
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var p := get_tree().get_first_node_in_group("player") as CollisionObject3D
	if p:
		_exclude = [p.get_rid()]


func can_absorb() -> bool:
	return _t > 0.25


## Soaking up a berry also mends one heart.
func absorb() -> void:
	remove_from_group("absorbable")
	var pl := get_tree().get_first_node_in_group("player")
	if pl and pl.has_method("heal"):
		pl.heal(1)
	queue_free()


func _physics_process(delta: float) -> void:
	_t += delta
	_mat.emission_energy_multiplier = 1.0 + sin(_t * 3.2) * 0.3
	if _t > LIFE:
		scale = Vector3.ONE * maxf(1.0 - (_t - LIFE) / 1.5, 0.0)
		if _t > LIFE + 1.5:
			queue_free()
		return
	if _resting:
		return
	vel.y = maxf(vel.y - 14.0 * delta, -14.0)
	var from := global_position
	var step := vel * delta
	var q := PhysicsRayQueryParameters3D.create(from, from + step + step.normalized() * R)
	q.exclude = _exclude
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		global_position = from + step
		if global_position.y < -200.0:
			queue_free()
		return
	var n: Vector3 = hit.normal
	n.z = 0.0
	n = n.normalized() if n.length() > 0.1 else Vector3.UP
	if n.dot(vel) > 0.0:
		n = -n  # the cave's faces are two-sided
	global_position = (hit.position as Vector3) + n * R
	if n.y > 0.6 and vel.length() < 3.0:
		_resting = true
		vel = Vector3.ZERO
	else:
		vel = vel.bounce(n) * 0.4

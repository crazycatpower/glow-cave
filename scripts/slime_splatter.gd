class_name SlimeSplatter
extends Node3D
## 3D Slime death burst animation + persistent surface splat stains!
## Spawns ~24 translucent turquoise 3D jelly globules that fly outward under gravity;
## each globule raycasts against cavern terrain and splats flat onto floors, slopes,
## walls, or ceilings, remaining as persistent glowing slime traces in the world.

const MAX_WORLD_STAINS := 64
const GRAVITY := 24.0

class Glob:
	var node: MeshInstance3D
	var vel: Vector3
	var radius: float
	var stuck := false
	var age := 0.0

var _globs: Array[Glob] = []
var _exclude: Array[RID] = []

static var _glob_mesh: SphereMesh
static var _glob_mat: StandardMaterial3D
static var _stain_mat: StandardMaterial3D
static var _all_stains: Array[MeshInstance3D] = []


static func spawn_at(parent: Node, world_pos: Vector3, exclude_rids: Array[RID] = [], count := 24) -> void:
	if parent == null:
		return
	var s := SlimeSplatter.new()
	s._exclude = exclude_rids
	parent.add_child(s)
	s.global_position = world_pos
	s._emit_globs(count)


static func _ensure_resources() -> void:
	if _glob_mesh == null:
		_glob_mesh = SphereMesh.new()
		_glob_mesh.radius = 1.0
		_glob_mesh.height = 2.0
		_glob_mesh.radial_segments = 10
		_glob_mesh.rings = 6

	if _glob_mat == null:
		_glob_mat = StandardMaterial3D.new()
		_glob_mat.albedo_color = Color(0.16, 0.76, 0.34, 0.88)
		_glob_mat.emission_enabled = true
		_glob_mat.emission = Color(0.24, 0.88, 0.40)
		_glob_mat.emission_energy_multiplier = 0.48
		_glob_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glob_mat.roughness = 0.12

	if _stain_mat == null:
		_stain_mat = StandardMaterial3D.new()
		_stain_mat.albedo_color = Color(0.14, 0.70, 0.30, 0.78)
		_stain_mat.emission_enabled = true
		_stain_mat.emission = Color(0.18, 0.74, 0.34)
		_stain_mat.emission_energy_multiplier = 0.30
		_stain_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_stain_mat.roughness = 0.14


func _emit_globs(count: int) -> void:
	_ensure_resources()
	for i in count:
		var m := MeshInstance3D.new()
		m.mesh = _glob_mesh
		m.material_override = _glob_mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var r := randf_range(0.065, 0.19)
		m.scale = Vector3.ONE * r
		add_child(m)

		var g := Glob.new()
		g.node = m
		g.radius = r
		# Fan outward strongly in XY with subtle Z spread so splats hug the play plane.
		var angle := randf_range(-0.25, PI + 0.25)
		var spd := randf_range(4.5, 13.5)
		g.vel = Vector3(cos(angle) * spd, sin(angle) * spd + randf_range(1.5, 5.0), randf_range(-1.4, 1.4))
		m.position = Vector3(randf_range(-0.18, 0.18), randf_range(-0.12, 0.22), randf_range(-0.12, 0.12))
		_globs.append(g)

	# Also leave one central splat puddle right beneath the death point immediately.
	_try_stamp_below()


func _try_stamp_below() -> void:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0.0, 0.3, 0.0), global_position + Vector3(0.0, -2.5, 0.0))
	q.exclude = _exclude
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		var m := MeshInstance3D.new()
		m.mesh = _glob_mesh
		m.material_override = _stain_mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		get_parent().add_child(m)
		_place_stain(m, hit.position, hit.normal, randf_range(0.38, 0.56))


func _physics_process(delta: float) -> void:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.new()
	q.exclude = _exclude
	var active := 0

	for g in _globs:
		if g.stuck or not is_instance_valid(g.node):
			continue
		g.age += delta
		if g.age > 2.4:
			g.stuck = true
			g.node.queue_free()
			continue

		active += 1
		var prev := g.node.global_position
		g.vel.y -= GRAVITY * delta
		var next := prev + g.vel * delta
		q.from = prev
		q.to = next
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			g.stuck = true
			# Reparent onto the level so the stain persists after this emitter cleans up!
			var stain := g.node
			stain.reparent(get_parent(), true)
			stain.material_override = _stain_mat
			_place_stain(stain, hit.position, hit.normal, g.radius * 1.95)
		else:
			g.node.global_position = next
			# Stretch slightly along velocity while flying through the air.
			var spd := g.vel.length()
			if spd > 0.5:
				var stretch := 1.0 + clampf(spd * 0.08, 0.0, 1.1)
				var thin := 1.0 / sqrt(stretch)
				g.node.scale = Vector3(g.radius * thin, g.radius * stretch, g.radius * thin)
				g.node.rotation.z = atan2(-g.vel.x, g.vel.y)

	if active == 0:
		queue_free()


static func _place_stain(m: MeshInstance3D, pos: Vector3, normal: Vector3, radius: float) -> void:
	var n := normal.normalized() if normal.length_squared() > 0.001 else Vector3.UP
	var ref := Vector3.FORWARD if absf(n.z) < 0.9 else Vector3.RIGHT
	var x_axis := ref.cross(n).normalized()
	var z_axis := n.cross(x_axis).normalized()
	var basis := Basis(x_axis, n, z_axis)
	m.global_transform = Transform3D(basis, pos + n * 0.018)
	# Squash flat onto the surface with organic oval variation.
	var sx := radius * randf_range(0.85, 1.35)
	var sz := radius * randf_range(0.75, 1.2)
	m.scale = Vector3(sx, 0.028, sz)

	# Track global stain cap so repeated deaths never hurt framerate.
	_all_stains.append(m)
	while _all_stains.size() > MAX_WORLD_STAINS:
		var old: MeshInstance3D = _all_stains.pop_front()
		if is_instance_valid(old):
			old.queue_free()

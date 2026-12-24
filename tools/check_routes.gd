extends SceneTree

func _init() -> void:
	run.call_deferred()


func run() -> void:
	var world := preload("res://scenes/main.tscn").instantiate()
	world._save_path = "res://.godot/check_routes_%d.cfg" % OS.get_process_id()
	world._intro_seen = true
	root.add_child(world)
	await physics_frame
	await physics_frame
	var cave := world.get_node("Level/Terrain") as CaveLevel
	var player := world.get_node("Level/Player") as Player
	var space := player.get_world_3d().direct_space_state
	var excluded: Array[RID] = [player.get_rid()]
	for prop in world.get_node("Level/Props").get_children():
		if prop is CollisionObject3D:
			excluded.append(prop.get_rid())
		for body in prop.get_children():
			if body is StaticBody3D:
				excluded.append(body.get_rid())
	var sphere := PhysicsShapeQueryParameters3D.new()
	sphere.shape = player.collision.shape
	sphere.exclude = excluded
	var errors: Array[String] = []
	var faces := 0
	var clear := 0
	var ramps := 0
	var goals := 0
	var start := world._guide.cell_at(Vector2(player._center().x,player._center().y)) as Vector2i
	assert(world._guide.grid.is_point_solid(Vector2i(31,51)))
	assert(world._guide.grid.is_point_solid(Vector2i(105,52)))
	world._guide.update_locks(true,true)
	for r in cave._h:
		for c in cave._w:
			if cave.ch(c,r) in ["o","B","1","2","3","H","t"]:
				goals += 1
				if world._guide.grid.get_id_path(start,Vector2i(c,r)).is_empty():
					errors.append("no route to %d,%d" % [c,r])
			if cave.is_slope(c,r):
				ramps += 1
				var v := CaveLevel.CORNER[cave.cut_corner(c,r)] * 2 - Vector2i.ONE
				var open := Vector3(v.x,-v.y,0).normalized()
				sphere.transform = Transform3D(Basis.IDENTITY,cave.cell_center(c,r)+open*0.98)
				sphere.motion = -open*1.8
				if space.cast_motion(sphere)[0] > 0.5:
					errors.append("missing ramp %d,%d" % [c,r])
			if cave.cut_corner(c,r) != -2:
				continue
			var p := cave.cell_center(c,r)
			sphere.transform = Transform3D(Basis.IDENTITY,p)
			for step in CaveLevel.SIDE_STEP:
				var next := Vector2i(c,r) + step
				sphere.motion = Vector3(step.x,-step.y,0) * cave.CELL
				var cut := cave.cut_corner(next.x,next.y)
				if cut >= 0:
					continue
				var free := space.cast_motion(sphere)[0]
				if cut == -1:
					faces += 1
					if free >= 0.4:
						errors.append("hole %d,%d -> %s %s" % [c,r,next,free])
				else:
					clear += 1
					if free < 1.0:
						errors.append("blocked %d,%d -> %s %s" % [c,r,next,free])
	var platforms := 0
	var bridges := 0
	var sweeps: Array[AABB] = []
	player.set_physics_process(false)
	var origin := player.global_position
	for prop in world.get_node("Level/Props").get_children():
		if prop is CrumblePlatform:
			bridges += 1
			prop._shatter()
			player.global_position = prop.global_position - Vector3.UP * Player.BODY_R
			prop._reform()
			if not prop._col.disabled or prop._mesh_node.visible:
				errors.append("bridge reformed inside player")
			player.global_position = origin
			prop._reform()
			if prop._col.disabled or not prop._mesh_node.visible:
				errors.append("bridge failed to return")
		if prop is MovingPlatform:
			platforms += 1
			var box := BoxShape3D.new()
			box.size = prop.size + Vector3.ONE * Player.BODY_R * 2
			sphere.shape = box
			sphere.transform = Transform3D(Basis.IDENTITY,prop._origin-prop.travel)
			sphere.motion = prop.travel*2
			if not space.intersect_shape(sphere).is_empty() or space.cast_motion(sphere)[0] < 1:
				errors.append("lift near wall %s" % prop._origin)
			var extents: Vector3 = prop.travel.abs() + box.size * 0.5
			var sweep := AABB(prop._origin-extents,extents*2)
			for previous in sweeps:
				if previous.intersects(sweep):
					errors.append("overlapping platform runs %s" % prop._origin)
			sweeps.append(sweep)
	var gates := get_nodes_in_group("shortcut_gate")
	for gate in gates:
		var open_side: Vector3 = gate.global_position - Vector3(1.42,gate.size.y*0.5-0.8,0)
		player.global_position = open_side - Vector3.UP * Player.BODY_R
		var hit := player.move_and_collide(Vector3.RIGHT * 3.0,true)
		if not hit or hit.get_collider() != gate:
			errors.append("no gate collision " + gate.name)
		player.has_assimilate = true
		player.has_hard = true
		player.form = Player.Form.HARD
		var id: String = gate.gate_id
		var sluice: bool = gate.kind == "return"
		Input.action_press("attack")
		await physics_frame
		Input.action_release("attack")
		await physics_frame
		if sluice:
			if world._broken_gates.has(id):
				errors.append("attack opened sluice " + id)
			for shrine in get_nodes_in_group("relic_shrine"):
				if shrine.ability_id == gate.keeper:
					player.global_position = shrine.global_position
					shrine._process(0.016)
					# The gate rises in the rescue scene: skip to it and let it finish.
					world.director.skip()
					for i in 100:
						await physics_frame
					break
			await physics_frame
			player.global_position = open_side - Vector3.UP * Player.BODY_R
		if not world._broken_gates.has(id):
			errors.append("gate would not open " + id)
		elif player.move_and_collide(Vector3.RIGHT * 2.84,true):
			errors.append("blocked beyond gate " + id)
	print("walls ",faces," ramps ",ramps," lanes ",clear," destinations ",goals," moving platforms ",platforms," bridges ",bridges," gates ",gates.size()," problems ",errors.size()," ",errors.slice(0,14))
	var path: String = world._save_path
	world.queue_free()
	await process_frame
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	for node in root.get_node("SFX").get_children():
		if node is AudioStreamPlayer:
			node.stop()
	await create_timer(0.35).timeout
	quit(int(not errors.is_empty()))


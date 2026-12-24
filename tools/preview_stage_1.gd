extends SceneTree
## Close-ups of stage 1's bud, gate and seal, asleep and awake, plus a few views, in
## .godot/look_*.png:  godot --path . -s tools/preview_stage_1.gd

var world: Node
var cam: Camera3D


func _init() -> void:
	run.call_deferred()


func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() > 55000:
		print("FAILED  out of time")
		quit(1)
	return false


func shoot(id: String, at: Vector3, fov := 30.0) -> void:
	cam.global_position = at + Vector3(0.8, 1.0, 17.0)
	cam.look_at(at)
	cam.fov = fov
	for i in 3:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/look_%s.png" % id)


func player_spot(portal: Node3D) -> Vector3:
	return Vector3(portal.global_position.x + 5.0, portal.global_position.y, 0.0)


func run() -> void:
	root.get_node("Game").stage_index = 0
	world = load("res://scenes/stage.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	world.process_mode = Node.PROCESS_MODE_ALWAYS
	world.set_process(false)
	world.get_node("UI").hide()
	world.player.set_physics_process(false)
	world.get_node("WorldEnvironment").camera_attributes.dof_blur_near_enabled = false
	cam = Camera3D.new()
	cam.attributes = world.player.camera.attributes
	root.add_child(cam)
	cam.make_current()
	var chest: Node3D = get_first_node_in_group("treasure_chest")
	var portal: Node3D = get_first_node_in_group("exit_portal")
	var seal: Node3D = get_first_node_in_group("stage_barrier")
	await shoot("chest_1", chest.global_position + Vector3.UP * 1.2, 20.0)
	await shoot("portal_1", portal.global_position + Vector3.UP * 1.9, 24.0)
	await shoot("seal_1", seal.global_position + Vector3(1.0, 0, 0), 28.0)
	await shoot("view_start", portal.global_position + Vector3(6, 2, 0), 42.0)
	var x := 0.0
	var zoo := Node3D.new()
	zoo.position = player_spot(portal)
	world.add_child(zoo)
	for spec in [[Critter.Kind.SNAIL, Color(0.4, 1.25, 1.1)], [Critter.Kind.BEETLE, Color(1.4, 0.85, 0.3)],
			[Critter.Kind.DRIFTER, Color(0.75, 0.4, 1.5)], [Critter.Kind.MOTHS, Color(0.55, 0.9, 1.4)], [Critter.Kind.FISH, Color(0.35, 1.3, 1.3)]]:
		var cr := Critter.new()
		cr.kind = spec[0]
		cr.color = spec[1]
		cr.position = Vector3(x, [0.0, 0.0, 1.0, 1.0, 1.0][spec[0]], 0.6)
		cr.x_min = zoo.position.x + x - 0.8
		cr.x_max = zoo.position.x + x + 0.8
		cr.y_min = zoo.position.y + 0.4
		cr.y_max = zoo.position.y + 1.6
		zoo.add_child(cr)
		x += 1.15
	for curled in [0.0, 1.0]:
		var bug := PillBug.new()
		bug.position = Vector3(x, 0.0, 0.6)
		zoo.add_child(bug)
		bug.set_physics_process(false)
		bug.set_process(false)
		bug._roller.scale = Vector3.ONE * maxf(curled, 0.001)
		bug._walker.visible = curled < 0.5
		x += 1.0
	for i in 20:
		await process_frame
	for node in zoo.get_children():
		node.set_process(false)
	await shoot("zoo", zoo.position + Vector3(3.0, 0.7, 0.6), 13.5)
	zoo.queue_free()
	chest.open()
	portal.activate()
	seal.open()
	await create_timer(1.15).timeout
	await shoot("seal_2", seal.global_position + Vector3(1.0, 0, 0), 28.0)
	await create_timer(0.75).timeout
	await shoot("chest_2", chest.global_position + Vector3.UP * 1.6, 24.0)
	await create_timer(0.8).timeout
	await shoot("portal_2", portal.global_position + Vector3.UP * 1.9, 24.0)
	await shoot("view_grotto", world.get_node("Level/Terrain").cell_center(41, 37), 42.0)
	world.queue_free()
	await process_frame
	quit()

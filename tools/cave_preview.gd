extends SceneTree

func _init() -> void:
	run.call_deferred()

func run() -> void:
	var world := load("res://scenes/main.tscn").instantiate() as Node3D
	world.set("_save_path", "res://.godot/preview_%d.cfg" % OS.get_process_id())
	world.set("_intro_seen", true)
	root.add_child(world)
	await process_frame
	await process_frame
	var player := world.get_node("Level/Player") as Player
	player.set_physics_process(false)
	world.get_node("UI").visible = false
	var motion := OS.get_cmdline_user_args().has("--pan")
	var index := 0
	if motion:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.godot/forest_pan"))
	for point in [Vector2i(64,38),Vector2i(53,38),Vector2i(23,34),Vector2i(12,46),Vector2i(50,25),Vector2i(69,12),Vector2i(89,38),Vector2i(98,28),Vector2i(115,39),Vector2i(55,46),Vector2i(62,62)]:
		if motion and point.x not in [64,23,69,98]:
			continue
		var terrain := world.get_node("Level/Terrain") as CaveLevel
		if point.x == 55 and OS.get_cmdline_user_args().has("--return"):
			for shrine in get_nodes_in_group("relic_shrine"):
				if shrine.ability_id == "elastic":
					player.global_position = shrine.global_position
					shrine._process(0.016)
		player.global_position = terrain.cell_center(point.x,point.y)
		player.global_position.y = terrain.floor_y(point.x,point.y) + 0.02
		player.reset_camera()
		var z := WorldZone.zone_at(player.global_position)
		world.get_node("Backdrop").blend_vista(z.id, 1.0, false)
		world.get_node("WorldEnvironment").environment.fog_light_color = z.fog
		world.get_node("WorldEnvironment").environment.ambient_light_color = z.ambient
		for frame in 6:
			await RenderingServer.frame_post_draw
		if motion:
			var home := player.camera.global_position
			for i in 90:
				var t := i / 89.0
				player.camera.global_position = home + Vector3(-6.4 * cos(PI*t),0.75*sin(PI*t),0)
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("res://.godot/forest_pan/%04d.png" % index)
				index += 1
			continue
		var img := root.get_texture().get_image()
		img.resize(800,450)
		img.save_png("res://.godot/view%d.png" % point.x)
	world.get_node("UI").visible = true
	if not motion:
		world.set("_show_edges", true)
		world.get_node("UI/Fade").hide()
		world.get_node("UI/AreaTitle").hide()
		world.get_node("UI/RelicBanner").hide()
		for frame in 3:
			await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/view_edges.png")
	for node in world.get_node("UI").get_children():
		if node is Control:
			node.visible = node.name == "WorldMap"
	if not motion:
		player.global_position = Vector3(5,22.02,0)
		for zone in WorldZone.get_zones():
			world.get_node("UI/WorldMap").reveal_zone(zone.id)
		world.get_node("UI/WorldMap").player_pos = player.global_position
		world._update_guide()
	paused = true
	for frame in 4:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/view_map.png")
	paused = false
	var path: String = world.get("_save_path")
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	world.queue_free()
	for node in root.get_node("SFX").get_children():
		if node is AudioStreamPlayer:
			node.stop()
	await create_timer(0.25).timeout
	quit()

extends SceneTree

func _init() -> void:
	run.call_deferred()

func run() -> void:
	root.get_node("SFX")._sounds.clear()
	root.get_node("SFX")._ambience.stop()
	var world := preload("res://scenes/village.tscn").instantiate()
	world.preview = true
	root.add_child(world)
	await process_frame
	await process_frame
	world.player.set_physics_process(false)
	world.fade.modulate.a = 0
	for cell in [Vector2i(7,20),Vector2i(23,18),Vector2i(36,18),Vector2i(41,16),Vector2i(51,14),Vector2i(55,14),Vector2i(58,18),Vector2i(57,28)]:
		if cell.x == 36:
			world.open_gate()
		world.player.global_position = Vector3(-123+cell.x*2,100-cell.y*2+0.02,0)
		world.player.reset_camera()
		for i in 9:
			await RenderingServer.frame_post_draw
		world.title.hide()
		world.fade.hide()
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.resize(800,450)
		img.save_png("res://.godot/view%d.png" % cell.x)
	world.queue_free()
	await process_frame
	await create_timer(0.25).timeout
	quit()

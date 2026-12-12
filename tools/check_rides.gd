extends SceneTree

func _init() -> void:
	run.call_deferred()

func run() -> void:
	# Isolate the transport test from chimes queued by exploration triggers.
	root.get_node("SFX")._sounds.clear()
	root.get_node("SFX")._ambience.stop()
	var world := preload("res://scenes/main.tscn").instantiate()
	var path := "res://.godot/ride_%d.cfg" % OS.get_process_id()
	world._save_path = path
	world._intro_seen = true
	root.add_child(world)
	await physics_frame
	await physics_frame
	var player := world.get_node("Level/Player") as Player
	var ok := true
	for platform in world.get_node("Level/Props").get_children():
		if not platform is MovingPlatform:
			continue
		player.set_physics_process(false)
		platform._t = -PI/2
		await physics_frame
		await physics_frame
		player._stuck = false
		player.global_position = platform.global_position + Vector3.UP*(platform.size.y*0.5+0.04)
		player.velocity = Vector3.ZERO
		player.set_physics_process(true)
		var error := 0.0
		while platform._t < PI/2:
			await physics_frame
			var target: Vector3 = platform.global_position + Vector3.UP*platform.size.y*0.5
			error = maxf(error,player.global_position.distance_to(target))
		print("travel ",platform.travel," rider drift ",error)
		ok = ok and error < 0.5
	world.queue_free()
	await process_frame
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	for node in root.get_node("SFX").get_children():
		if node is AudioStreamPlayer:
			node.stop()
	await create_timer(0.65).timeout
	quit(int(not ok))

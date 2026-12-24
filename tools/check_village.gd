extends SceneTree

func _init() -> void:
	run.call_deferred()

func run() -> void:
	root.get_node("SFX")._sounds.clear()
	root.get_node("SFX")._ambience.stop()
	var world := preload("res://scenes/village.tscn").instantiate()
	var marker := "res://.godot/village_%s.cfg" % OS.get_process_id()
	world.done_path = marker
	root.add_child(world)
	current_scene = world
	node_added.connect(func(node: Node) -> void:
		if node.scene_file_path == "res://scenes/main.tscn":
			node._save_path = marker + ".main"
	)
	await physics_frame
	await physics_frame
	var p: Player = world.player
	assert(world.director.active)
	world.director.skip()
	assert(not world.director.active and p.is_physics_processing())
	assert(p.fledgling and not p.has_ceiling and not p.has_elastic)
	assert(not p._can_stick(Vector3.DOWN,null))
	assert(p._form_tentacle_range() <= 4.2)
	p.set_form(Player.Form.HARD)
	assert(p.form == Player.Form.NORMAL)
	Input.action_press("jump")
	for i in 25:
		await physics_frame
	Input.action_release("jump")
	assert(p.global_position.y < 60.2)
	Input.action_press("move_right")
	var peak := 0.0
	var tug := -1
	for tick in 2900:
		await physics_frame
		var pos := p.global_position
		if tick%120 == 0:
			print(tick," ",pos," ",p._n," grip ",snapped(p.wall_grip,0.01))
		if not world.opened:
			peak = maxf(peak,pos.y)
			if world.slipped and pos.y < 64.5 and tug < 0:
				Input.action_release("move_right")
				tug = tick
		if tug >= 0:
			if tick == tug+25:
				Input.action_press("tentacle")
			if tick == tug+42:
				Input.action_release("tentacle")
			if tick == tug+105:
				Input.action_press("move_right")
		if pos.x > -9 and pos.y < 46:
			break
	Input.action_release("move_right")
	for i in 30:
		await physics_frame
	Input.action_press("tentacle")
	for i in 12:
		await physics_frame
	Input.action_release("tentacle")
	print("peak ",peak," slipped ",world.slipped," opened ",world.opened," arrived ",world.arrived," final ",p.global_position)
	var ok: bool = peak > 68 and peak < 78 and world.slipped and world.opened and world.arrived and p.global_position.y < 46 and world.leaving
	for i in 160:  # the bell, the light, the giant opening its eye
		if FileAccess.file_exists(marker):
			break
		await create_timer(0.1).timeout
	ok = ok and FileAccess.file_exists(marker) and current_scene != null and current_scene.scene_file_path == "res://scenes/main.tscn" and WorldZone.stage_zones.is_empty()
	print("VILLAGE PASS" if ok else "VILLAGE FAIL")
	paused = false
	if current_scene:
		current_scene.queue_free()
	for path in [marker,marker+".main"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	await process_frame
	for node in root.get_node("SFX").get_children():
		if node is AudioStreamPlayer:
			node.stop()
	await create_timer(0.4).timeout
	quit(int(not ok))

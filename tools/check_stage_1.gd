extends SceneTree
## Plays stage 1 from start to exit through the real input actions and physics:
##   godot --headless --fixed-fps 60 --path . -s tools/check_stage_1.gd
## After "--":  --part=1 or --part=2 plays one half (up to / from the second cliff), so
## both can run at once; --part=3 tries the two orbs that need a jump and skips every
## scene;  --shots (without --headless) saves a picture of each step
## in .godot/.

var world: Node
var player: Player
var cave: CaveLevel
var game: Node
var flips: Node
var shots := false
var failed := false
var frames := 0
var part := 0


func _init() -> void:
	run.call_deferred()


## A script error would otherwise leave the engine idling forever.
func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() > (240000 if shots else 60000):
		print("FAILED  out of time")
		quit(1)
	return false


func check(ok: bool, what: String) -> void:
	if not ok and not failed:
		failed = true
		print("WRONG  ", what)


func hold(actions: Array) -> void:
	for a in ["move_left", "move_right", "move_up", "move_down", "jump", "attack", "tentacle"]:
		if a in actions:
			Input.action_press(a)
		else:
			Input.action_release(a)


## Hold `actions` until `until` is true. Tapping J is `mash`.
func step(what: String, actions: Array, until: Callable, limit := 12.0, mash := false) -> void:
	if failed:
		return
	var t := 0
	while not until.call():
		var now := actions.duplicate()
		if mash and t % 12 < 3:
			now.append("attack")
		hold(now)
		await physics_frame
		t += 1
		frames += 1
		if t > limit * 60.0:
			failed = true
			print("STUCK  %s at cell (%.1f, %.1f) form %d stuck %s n %s" % [what, col(), row(), player.form, player._stuck, player._n])
			break
	if not failed:
		print("ok %5.1fs  %-34s (%.1f, %.1f) hp %d" % [frames / 60.0, what, col(), row(), player.hp])
	await shoot(what)
	hold([])


func shoot(id: String) -> void:
	if not shots or failed:
		return
	# Frozen and with the keys still down, so a picture changes nothing in the run.
	paused = true
	for i in 2:
		await RenderingServer.frame_post_draw
	paused = false
	root.get_texture().get_image().save_png("res://.godot/stage1_%s.png" % id.replace(" ", "_"))


func press(key: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = key
	e.pressed = true
	root.push_input(e)


## Waits until the scene now playing is over, taking a picture every 0.7 s.
func watch(id: String) -> void:
	hold([])
	var t := 0
	while world.director.active and not failed:
		if t % 42 == 20:
			await shoot("%s_%02d" % [id, t / 42])
		await physics_frame
		t += 1
		if t > 900:
			failed = true
			print("STUCK  scene ", id)
	print("ok         scene %-22s %.1f s" % [id, t / 60.0])
	check(world.cleared or player.is_physics_processing(), id + " did not give the slime back")


func rest(seconds: float) -> void:
	hold([])
	for i in int(seconds * 60.0):
		await physics_frame
		frames += 1


func tap(action: String) -> void:
	hold([action])
	await physics_frame
	await physics_frame
	hold([])
	await physics_frame
	frames += 3


func col() -> float:
	return (player._center().x - CaveLevel.X0) / CaveLevel.CELL


func row() -> float:
	return (CaveLevel.Y_TOP - player._center().y) / CaveLevel.CELL


func standing() -> bool:
	return player._stuck and player._n.y > 0.9


func hanging() -> bool:
	return player._stuck and player._n.y < -0.7


## Charge up and to the right, then land sticky on the cliff whose top is `top`.
func launch(what: String, top: int) -> void:
	player.set_form(Player.Form.ELASTIC)
	await rest(0.3)
	var t := frames
	await step(what + " charge", ["jump", "move_up", "move_right"], func() -> bool: return frames - t > 60)
	hold(["move_up", "move_right"])
	await physics_frame
	await physics_frame  # the signal comes before the player reads its input
	await step(what + " flight", ["move_right"], func() -> bool: return player.velocity.y < -1.0, 3.0)
	player.set_form(Player.Form.NORMAL)
	await step(what + " landed", ["move_right"], func() -> bool: return standing() and row() < top, 3.0)


func run() -> void:
	shots = OS.get_cmdline_user_args().has("--shots")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			part = int(arg.trim_prefix("--part="))
	game = root.get_node("Game")
	game._save_path = "res://.godot/check_stage_%d.cfg" % OS.get_process_id()
	game.progress.clear()
	game.stage_index = 0
	world = load("res://scenes/stage.tscn").instantiate()
	root.add_child(world)
	flips = load("res://tools/flip_watch.gd").new()
	root.add_child(flips)
	await physics_frame
	await physics_frame
	player = world.player
	cave = world.get_node("Level/Terrain")
	var seal: Node = get_nodes_in_group("stage_barrier")[0]
	var portal: Node = get_first_node_in_group("exit_portal")
	await rest(0.8)
	check(world.director.active, "no opening scene")
	if part == 1 or part == 0:
		await watch("opening")
	else:
		press(KEY_ENTER)
		await physics_frame
		check(not world.director.active and player.is_physics_processing(), "opening not skipped")
	check(seal.closed and not portal.active and world.orbs_total == 8, "start state")

	if part == 3:
		await extras(seal, portal)
		return
	if part != 2:
		await first_half()
	else:
		await place(72, 15)
	if part != 1:
		await second_half(seal, portal)
	else:
		await finish()


func place(c: int, r: int) -> void:
	hold([])
	player.global_position = cave.cell_center(c, r) - Vector3(0.0, 0.98, 0.0)
	player.velocity = Vector3.ZERO
	await rest(0.1)
	await step("placed at %d %d" % [c, r], [], standing)


## One elastic launch with the given charge and directions; true if it took an orb.
func try_orb(c: int, r: int, seconds: float, aim: Array) -> bool:
	await place(c, r)
	player.set_form(Player.Form.ELASTIC)
	await rest(0.3)
	var had: int = world.orbs_got
	hold(["jump"] + aim)
	for i in int(seconds * 60.0):
		await physics_frame
	hold(aim)
	var top := row()
	for i in 80:
		await physics_frame
		top = minf(top, row())
	hold([])
	print("   rose to row %.1f" % top)
	player.set_form(Player.Form.NORMAL)
	await rest(1.2)
	return world.orbs_got > had


func extras(seal: Node, portal: Node) -> void:
	for spec in [["cliff orb", 73, 15, ["move_up"]], ["pit orb", 30, 8, ["move_up", "move_right"]]]:
		var got := false
		for seconds: float in [1.0, 0.6, 0.35]:
			if not got:
				got = await try_orb(spec[1], spec[2], seconds, spec[3])
				print("   %s, charge %.2f s: %s" % [spec[0], seconds, "taken" if got else "missed"])
		check(got, "%s out of reach" % spec[0])
	await rest(1.5)  # the thorns under the pit put the slime back first
	await place(18, 39)
	await step("chest touched", ["move_left"], func() -> bool: return world.director.active)
	await rest(0.4)
	press(KEY_J)
	check(world.director.active, "any key skips the scene")
	press(KEY_ENTER)
	await physics_frame
	check(not world.director.active and player.is_physics_processing(), "chest scene not skipped")
	check(world.objective_done and not seal.closed and portal.active, "skipping lost the way out")
	await step("walks on", ["move_left"], func() -> bool: return col() < 7.0)
	await rest(4.0)
	check(seal._col.disabled, "seal still solid")
	await place(9, 23)
	await step("exit", ["move_right"], func() -> bool: return world.cleared, 4.0)
	press(KEY_ENTER)
	await rest(0.5)
	check(not world.director.active and world.get_node("UI").get_children().any(
		func(n: Node) -> bool: return n is StageResult), "no result after skipping")
	await finish()


func first_half() -> void:
	await step("start", [], standing)
	await step("ceiling", ["move_right"], hanging)
	await step("over the thorns", ["move_right"], func() -> bool: return col() < 13.0)
	await step("top corridor", ["move_right"], func() -> bool: return standing() and row() < 9.0 and col() > 12.0)
	await step("pit edge", ["move_right"], func() -> bool: return col() > 30.4)
	await rest(0.3)
	await step("roof grabbed", ["tentacle", "move_up"], hanging, 5.0)
	await step("over the pit", ["move_right"], func() -> bool: return col() > 38.0)
	await tap("jump")
	await step("spring", ["move_right"], func() -> bool: return standing() and col() > 40.5)
	await rest(0.2)
	await step("rested", ["move_up"], func() -> bool: return player._bench_pos.distance_to(player.global_position) < 3.0, 2.0)
	await step("shaft", ["move_right"], func() -> bool: return player._stuck and player._n.x > 0.8)
	await tap("jump")
	await step("landing", ["move_right"], func() -> bool: return standing() and row() > 18.0)
	await step("past the crawler", ["move_right"], func() -> bool: return col() > 63.4, 12.0, true)
	await launch("cliff 1", 18)
	await step("cliff 1 middle", ["move_right" if col() < 68.4 else "move_left"], func() -> bool: return absf(col() - 68.4) < 0.15)
	await launch("cliff 2", 16)


func second_half(seal: Node, portal: Node) -> void:
	await step("shaft wall", ["move_right"], func() -> bool: return player._stuck and player._n.x < -0.8)
	await tap("jump")
	await step("shaft bottom", [], func() -> bool: return standing() and row() > 23.0)
	player.set_form(Player.Form.HARD)
	await step("gate", ["move_left"], func() -> bool: return get_nodes_in_group("shortcut_gate").size() == 1)
	player.set_form(Player.Form.NORMAL)
	await step("grotto ledge", ["move_left"], func() -> bool: return player._stuck and player._n.x < -0.8)
	await tap("jump")
	await step("grotto floor", [], standing)
	await step("thorn bed", ["move_left"], func() -> bool: return standing() and col() < 44.7 and row() < 41.0)
	await rest(0.3)
	await step("floating rock", ["tentacle", "move_up"], hanging, 5.0)
	await step("far side of the rock", ["move_left"], func() -> bool: return player._stuck and player._n.x < -0.8)
	await tap("jump")
	await step("glow crystal", ["move_left"], func() -> bool: return standing() and col() < 35.6)
	await step("membrane", ["move_left"], func() -> bool: return get_nodes_in_group("shortcut_gate").is_empty(), 6.0, true)
	check(seal.closed, "seal opened before the chest")
	await step("chest", ["move_left"], func() -> bool: return world.director.active, 14.0, true)
	await watch("treasure")
	check(not seal.closed and portal.active, "chest did not open the way out")
	await step("shortcut shaft", ["move_left"], func() -> bool: return row() < 22.0 and col() < 6.0, 25.0)
	await step("back at the start", ["move_left"], func() -> bool: return col() > 9.5)
	await tap("jump")
	await step("exit", [], func() -> bool: return world.cleared, 4.0)
	await watch("leaving")
	await rest(3.2)
	await shoot("result")
	check(game.is_cleared(0) and game.is_unlocked(1), "clear not recorded")
	await finish()


func finish() -> void:
	check(flips.found.is_empty(), "turns over every frame: %s" % [flips.found.keys()])
	print("FAILED" if failed else "PASSED  %.0f s of play, %d of %d orbs" % [world.time, world.orbs_got, world.orbs_total])
	world.queue_free()
	await process_frame
	if FileAccess.file_exists(game._save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(game._save_path))
	for node in root.get_node("SFX").get_children():
		if node is AudioStreamPlayer:
			node.stop()
	await create_timer(0.3).timeout
	quit(int(failed))

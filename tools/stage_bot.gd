class_name StageBot
extends SceneTree
## Plays stages through the real input actions and physics (see tools/check_stages.gd).

var world: Node
var player: Player
var cave: CaveLevel
var game: Node
var shots := false
var failed := false
var frames := 0
var number := 0
var part := 0
var trace := false  # --trace prints the path
var time_limit := 55000
var flips: Node


func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() > (time_limit * 4 if shots else time_limit):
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


## Holds `actions` until `until` is true. Tapping J is `mash`.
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
		if trace and t % 6 == 0:
			print("   ... (%.2f, %.2f) v (%.1f, %.1f) stuck %s anchored %s" % [col(), row(), player.velocity.x, player.velocity.y, player._stuck, player._anchored])
		if t > limit * 60.0:
			failed = true
			print("STUCK  %s at (%.1f, %.1f) form %d stuck %s n %s v %s" % [what, col(), row(), player.form, player._stuck, player._n, player.velocity])
			break
	if not failed:
		print("ok %5.1fs  %-26s (%.1f, %.1f) hp %d orbs %d" % [frames / 60.0, what, col(), row(), player.hp, world.orbs_got])
	await shoot(what)
	hold([])


func shoot(id: String) -> void:
	if not shots:
		return
	paused = true
	for i in 2:
		await RenderingServer.frame_post_draw
	paused = false
	root.get_texture().get_image().save_png("res://.godot/s%d_%d_%s.png" % [number, part, id.replace(" ", "_")])


func press(key: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = key
	e.pressed = true
	root.push_input(e)


func skip_scene() -> void:
	hold([])
	await physics_frame
	press(KEY_ENTER)
	await physics_frame
	await physics_frame


## Waits until the scene now playing is over, with a picture every 0.7 s.
func watch(id: String) -> void:
	hold([])
	var t := 0
	while world.director.active and not failed:
		if t % 42 == 20:
			await shoot("%s_%02d" % [id, t / 42])
		await physics_frame
		t += 1
		if t > 1200:
			failed = true
			print("STUCK  scene ", id)
	print("ok         scene %-18s %.1f s" % [id, t / 60.0])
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


func on_wall() -> bool:
	return player._stuck and absf(player._n.x) > 0.8


func form(f: int) -> void:
	player.set_form(f)
	await rest(0.15)


func place(c: int, r: int) -> void:
	hold([])
	player.set_form(Player.Form.NORMAL)
	player._release_tentacle(false)
	player._stuck = false
	player.global_position = cave.cell_center(c, r) - Vector3(0.0, 0.98, 0.0)
	player.velocity = Vector3.ZERO
	player.heal(9)
	await rest(0.1)
	await step("placed at %d %d" % [c, r], [], func() -> bool: return player._stuck)
	player.reset_camera()


## Walks along the floor until `c` (a column) is reached.
func walk(what: String, c: float, mash := false, limit := 14.0) -> void:
	var right := c > col()
	await step(what, ["move_right" if right else "move_left"], func() -> bool: return col() >= c if right else col() <= c, limit, mash)


## Lets go of every wall on the way down until `until` is true.
func drop(what: String, until: Callable, limit := 20.0) -> void:
	var t := 0
	while not until.call() and not failed:
		hold(["jump"] if player._stuck and not standing() and t % 8 < 3 else [])
		await physics_frame
		t += 1
		frames += 1
		if t > limit * 60.0:
			failed = true
			print("STUCK  %s at (%.1f, %.1f)" % [what, col(), row()])
	await step(what, [], until)


## Charges an elastic launch toward `aim` for `seconds`, flies, turns sticky and lands.
func launch(what: String, aim: Array, seconds: float, landed: Callable, steer := []) -> void:
	if failed:
		return
	player.set_form(Player.Form.ELASTIC)
	await rest(0.12)
	hold(["jump"] + aim)
	for i in int(seconds * 60.0):
		await physics_frame
		frames += 1
	hold(aim)
	await physics_frame
	await physics_frame
	frames += 2
	var fly: Array = steer if not steer.is_empty() else aim.filter(func(a: String) -> bool: return a != "move_up")
	await step(what + " up", fly, func() -> bool: return player.velocity.y < 0.5, 3.0)
	player.set_form(Player.Form.NORMAL)
	await step(what, fly, landed, 3.0)


func begin(n: int, p: int) -> void:
	number = n
	trace = OS.get_cmdline_user_args().has("--trace")
	part = p
	game = root.get_node("Game")
	game._save_path = "res://.godot/check_stage_%d.cfg" % OS.get_process_id()
	game.progress.clear()
	game.stage_index = n - 1
	world = load("res://scenes/stage.tscn").instantiate()
	root.add_child(world)
	flips = load("res://tools/flip_watch.gd").new()
	root.add_child(flips)
	await physics_frame
	await physics_frame
	player = world.player
	cave = world.get_node("Level/Terrain")
	await rest(0.8)
	check(world.director.active, "no opening scene")
	if shots and p == 1:
		await watch("opening")
	else:
		await skip_scene()
	check(world.orbs_total == 8, "8 orbs, found %d" % world.orbs_total)


func end() -> void:
	check(flips.found.is_empty(), "turns over every frame: %s" % [flips.found.keys()])
	print("FAILED" if failed else "PASSED  stage %d part %d, %.0f s of play, %d orbs" % [number, part, world.time, world.orbs_got])
	if world:
		world.queue_free()
	await process_frame
	if FileAccess.file_exists(game._save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(game._save_path))
	for node in root.get_node("SFX").get_children():
		if node is AudioStreamPlayer:
			node.stop()
	await create_timer(0.3).timeout
	quit(int(failed))

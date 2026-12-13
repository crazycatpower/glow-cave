extends SceneTree
const MAIN := preload("res://scenes/main.tscn")
const Data := preload("res://scripts/talent_tree.gd")
var path := "res://.godot/talent_test_%d.cfg" % OS.get_process_id()


func _init() -> void:
	run.call_deferred()


func key(k: Key) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.physical_keycode = k
		event.keycode = k
		event.pressed = down
		root.push_input(event,true)


func click(at: Vector2) -> void:
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = at
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event,true)


func start() -> Node:
	var world := MAIN.instantiate()
	world._save_path = path
	world._intro_seen = true
	root.add_child(world)
	await process_frame
	await process_frame
	return world


func run() -> void:
	var data := Data.new()
	data.restore(0,["bad","vine","shoot","shoot","reel"])
	assert(data.points() == 0 and data.owned == ["shoot"])
	for lane in 3:
		for fork in [1,2]:
			data.restore(12,[])
			assert(not data.learn(5 * lane + 3))
			for slot in [0,fork,3,4]:
				assert(data.learn(5 * lane + slot))
			assert(data.points() == 0)
			assert(not data.learn(5 * lane + 2))
	var world := await start()
	var player := world.player as Player
	var speed := player.tentacle_speed
	key(KEY_T)
	assert(paused and world._tree_panel != null)
	key(KEY_RIGHT)
	key(KEY_ENTER)
	assert(world.talents.points() == 1)
	click(world._tree_panel.spot(0))
	click(world._tree_panel.BUY.get_center())
	assert(world.talents.points() == 0 and is_equal_approx(player.tentacle_speed,speed * 1.35))
	key(KEY_ENTER)
	assert(world.talents.points() == 0)
	key(KEY_T)
	assert(not paused)
	var count := 0
	for orb in get_nodes_in_group("collectible_orb"):
		orb.collected.emit()
		count += 1
		if count == 12:
			break
	assert(world.talents.points() == 4)
	key(KEY_T)
	for k in [KEY_RIGHT,KEY_DOWN,KEY_ENTER,KEY_RIGHT,KEY_ENTER,KEY_RIGHT,KEY_ENTER]:
		key(k)
	assert(world.talents.owned == ["shoot","swing","reach","vine"])
	assert(world.talents.points() == 0 and player.tentacle_range == 9.5)
	key(KEY_ESCAPE)
	world.queue_free()
	await process_frame
	world = await start()
	player = world.player
	assert(world.talents.points() == 0 and player.tentacle_range == 9.5)
	assert(is_equal_approx(player.tentacle_speed,speed * 1.35))
	key(KEY_T)
	key(KEY_R)
	assert(world.talents.points() == 0)
	key(KEY_R)
	assert(world.talents.points() == 5 and player.tentacle_range == 6.0 and player.tentacle_speed == speed)
	for i in [10,11,13,14]:
		world._tree_panel.focus = i
		world._tree_panel.activate()
	assert(world.map_overlay.light_points.size() == 24)
	player.hp = 1
	assert(player._ward_time() == 2.0)
	key(KEY_ESCAPE)
	for orb in get_nodes_in_group("collectible_orb"):
		if not world._collected_orbs.has(String(orb.name)):
			orb.collected.emit()
			break
	assert(player.hp == 2)
	key(KEY_T)
	key(KEY_R)
	key(KEY_R)
	assert(player._ward_time() == 0.0 and world.map_overlay.light_points.is_empty())
	for i in [5,7,8,9]:
		world._tree_panel.focus = i
		world._tree_panel.activate()
	assert(player.can_float and player.charge_time < 0.6 and player.launch_max > 18)
	key(KEY_T)
	player.global_position += Vector3.UP * 3
	player.velocity = Vector3.DOWN * 11
	for frame in 12:
		player._air(1.0 / 60.0,Vector2(0,1))
	assert(is_equal_approx(player.velocity.y,-3.5))
	key(KEY_T)
	key(KEY_R)
	key(KEY_R)
	var pace := player.crawl_speed
	var life := player.max_hp
	player.hp = 2
	for k in [KEY_3,KEY_ENTER,KEY_ENTER,KEY_ENTER]:
		key(k)
	assert(player.max_hp == life + 2 and player.hp == 2 and world.talents.points() == 3)
	click(world._tree_panel.stat_rect(0).get_center())
	click(world._tree_panel.BUY.get_center())
	assert(player.tentacle_range == 6.5)
	key(KEY_2)
	key(KEY_ENTER)
	key(KEY_ENTER)
	assert(world.talents.points() == 0 and is_equal_approx(player.crawl_speed,pace + 0.8))
	key(KEY_1)
	key(KEY_ENTER)
	assert(player.tentacle_range == 6.5)
	key(KEY_T)
	world.queue_free()
	await process_frame
	world = await start()
	player = world.player
	assert(player.max_hp == life + 2 and player.hp == life + 2)
	assert(player.tentacle_range == 6.5 and world.talents.points() == 0)
	assert(is_equal_approx(player.crawl_speed,pace + 0.8))
	key(KEY_T)
	key(KEY_R)
	key(KEY_R)
	assert(player.hp == life and player.max_hp == life)
	assert(player.tentacle_range == 6.0 and is_equal_approx(player.crawl_speed,pace))
	assert(world.talents.points() == 5)
	key(KEY_T)
	world.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("TALENT TREE PASS")
	quit()

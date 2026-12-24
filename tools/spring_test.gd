extends SceneTree

const MAIN := preload("res://scenes/main.tscn")
var path := "res://.godot/spring_test_%s.cfg" % OS.get_process_id()


func _init() -> void:
	run.call_deferred()


func start_world() -> Node:
	var world := MAIN.instantiate()
	world._save_path = path
	root.add_child(world)
	await process_frame
	await process_frame
	return world


func press(world: Node, key: Key) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.physical_keycode = key
	world._unhandled_input(event)


func run() -> void:
	var old := ConfigFile.new()
	for id in ["ceiling", "elastic", "assimilate"]:
		old.set_value("abilities",id,true)
	assert(old.save(path) == OK)
	var world := await start_world()
	assert(paused and world._page != null)
	press(world, KEY_ENTER)
	assert(not paused and world._intro_seen and world.director.active)
	press(world, KEY_ENTER)
	assert(not world.director.active)
	for id in world.ABILITIES:
		assert(not world.player.has_ability(id))
	world.player.set_form(Player.Form.HARD)
	world.player.set_form(Player.Form.ELASTIC)
	assert(world.player.form == Player.Form.NORMAL and world.player.tentacle_range == 6.0)
	press(world, KEY_I)
	assert(paused and world._page.growth and world._page.learned.count(false) == 4)
	press(world, KEY_I)
	assert(not paused)
	press(world, KEY_TAB)
	assert(paused and world.map_overlay.visible)
	var targets := {}
	for i in 4:
		assert(not world._guide.route.is_empty())
		targets[world._guide.selected] = true
		press(world, KEY_G)
	assert(targets.size() == 4)
	press(world, KEY_ESCAPE)
	assert(not paused and not world.map_overlay.visible)
	var springs := get_nodes_in_group("rest_bench")
	springs[0]._trigger_rest(world.player)
	springs[1]._trigger_rest(world.player)
	press(world, KEY_TAB)
	assert(world.map_overlay.destination().is_empty())
	press(world, KEY_ESCAPE)
	world.player.global_position = springs[0].global_position
	press(world, KEY_TAB)
	assert(world.map_overlay.destination().id == springs[1].bench_id)
	press(world, KEY_ENTER)
	assert(not paused and world.player.global_position.distance_to(springs[1].global_position) < 0.3)
	for cell in [Vector2i(53,23), Vector2i(28,33), Vector2i(101,27)]:
		world.player.global_position = world.get_node("Level/Terrain").cell_center(cell.x, cell.y)
		var before: int = world.map_overlay.visited.size()
		world._chart_trail()
		assert(world.map_overlay.visited.size() > before)
	assert(world._charted.size() == 3)
	assert(world._orbs_total == 36 and world._friends.is_empty())
	var heart := get_first_node_in_group("leyline_heart")
	heart._trigger_resonance()
	assert(world.director.active and world._page == null)
	press(world, KEY_ENTER)
	assert(world._page.heading == "微 光 長 存")
	press(world, KEY_ENTER)
	var notes := {}
	for tablet in get_nodes_in_group("lore_tablet"):
		notes[str(tablet.pictures)] = true
		tablet.inspected.emit(tablet.tablet_id)
	assert(notes.size() == 13)
	assert(world.map_overlay.light_points.size() > 0)
	for shrine in get_nodes_in_group("relic_shrine"):
		world.player.global_position = shrine.global_position
		shrine._process(0.016)
		assert(shrine._claimed)
		assert(world.director.active)
		press(world, KEY_ENTER)
		assert(not world.director.active and world.player.is_physics_processing())
		assert(world.player.tentacle_range == 6.0 + world._friends.size() * 1.5)
		for id in world.FIREFLIES:
			assert(world.player.has_ability(id) == world._friends.has(id))
	assert(world._friends.size() == 3)
	assert(world.player.tentacle_range == 10.5 and world.player.has_ceiling and world.player.has_elastic and world.player.has_assimilate)
	assert(world._guide.gates.size() == 2 and world._broken_gates.size() == 3)
	heart._trigger_resonance()
	assert(world._reunited and world.map_overlay.light_points.size() == 36)
	assert(world._guide.selected == "orbs" and not world._guide.route.is_empty())
	press(world, KEY_ENTER)
	assert(world._page.heading == "一 起 回 家")
	press(world, KEY_ENTER)
	var count := 0
	for orb in get_nodes_in_group("collectible_orb"):
		orb.collected.emit()
		count += 1
		assert(world.player.has_hard == (count >= 6))
		if count == 6:
			world.player.set_form(Player.Form.HARD)
			assert(world.player.is_hard())
			world.player.set_form(Player.Form.NORMAL)
		assert(world.player.max_hp == 4 + floori(count / 12.0))
	assert(world.map_overlay.light_points.is_empty())
	assert(world._mapped_zones.size() == world._area_counts.size())
	assert(world._guide.selected == "heart")
	heart._trigger_resonance()
	press(world, KEY_ENTER)
	assert(world._page.heading == "群 星 重 燃" and world._page.lights.size() == 3)
	press(world, KEY_ENTER)
	world.queue_free()
	await process_frame
	world = await start_world()
	assert(world._page == null and world._reunited and world._friends.size() == 3)
	assert(world.player.hp == 7 and world._ending_seen == "true")
	assert(world._springs.size() == 2)
	assert(world._guide.gates.size() == 2 and get_nodes_in_group("shortcut_gate").size() == 2)
	for id in world.ABILITIES:
		assert(world.player.has_ability(id))
	assert(world._charted.size() == 3)
	assert(world.map_overlay.map_title.contains("群星重燃"))
	for shrine in get_nodes_in_group("relic_shrine"):
		assert(shrine._claimed)
	world.queue_free()
	await process_frame
	for node in root.get_node("SFX").get_children():
		if node is AudioStreamPlayer:
			node.stop()
	await create_timer(0.2).timeout
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("SPRING STORY PASS")
	quit()

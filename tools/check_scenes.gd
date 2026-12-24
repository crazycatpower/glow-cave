extends SceneTree
## Lets the big cave's scenes play to their end without skipping: opening, a rescue, the
## resonance. Each must hand the camera and the slime back.
## godot --headless --fixed-fps 60 --path . -s tools/check_scenes.gd

var path := "res://.godot/scenes_%s.cfg" % OS.get_process_id()
var world: Node
var bad := 0


func _init() -> void:
	run.call_deferred()


func press(key: Key) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.physical_keycode = key
	world._unhandled_input(event)


func expect(ok: bool, what: String) -> void:
	print("ok    " if ok else "WRONG ", what)
	bad += int(not ok)


## Frames until the scene is over or a page opens; -1 when it never ends.
func until_over() -> int:
	for i in 1200:
		await process_frame
		if world._page != null or not world.director.active:
			return i
	return -1


func in_control() -> bool:
	return not world.director.active and world.player.is_physics_processing() and world._gather == Vector3.INF and world.director.dip.modulate.a < 0.01 and world.player._invuln < 90.0


func run() -> void:
	world = load("res://scenes/main.tscn").instantiate()
	world._save_path = path
	root.add_child(world)
	await process_frame
	await process_frame
	press(KEY_ENTER)
	expect(world.director.active, "opening starts when the first page closes")
	var n := await until_over()
	expect(n > 0 and in_control(), "opening ends by itself (%d frames)" % n)
	for shrine in get_nodes_in_group("relic_shrine"):
		if shrine.ability_id == "elastic":
			world.player.global_position = shrine.global_position + Vector3(0.0, 0.4, 0.0)
	n = 0
	while not world.director.active and n < 60:
		await process_frame
		n += 1
	expect(world.director.active and world.player.has_elastic, "touching the shrine frees the firefly")
	n = await until_over()
	expect(n > 0 and in_control(), "rescue ends by itself (%d frames)" % n)
	expect(world._prompts._card.has("2"), "then shows the new form's keys")
	var shut := get_nodes_in_group("shortcut_gate").filter(func(g: Node) -> bool: return g.keeper == "elastic")
	expect(shut.is_empty(), "its way home is open")
	var heart: Node3D = get_first_node_in_group("leyline_heart")
	world.player.global_position = heart.global_position + Vector3(1.5, 0.6, 0.0)
	heart._trigger_resonance()
	n = await until_over()
	expect(world._page != null and paused, "resonance opens its page (%d frames)" % n)
	press(KEY_ENTER)
	n = await until_over()
	expect(n > 0 and in_control() and not paused, "and gives the slime back (%d frames)" % n)
	world.queue_free()
	await process_frame
	for node in root.get_node("SFX").get_children():
		if node is AudioStreamPlayer:
			node.stop()
	await create_timer(0.2).timeout
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("SCENES PASS" if bad == 0 else "SCENES FAIL")
	quit(bad)

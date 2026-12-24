extends SceneTree
## Random play: every action pressed at random and the slime put in random places, to find
## what no planned walk-through meets. Fails when the slime's jelly bursts; script errors and
## the exit code tell the rest. Saves of the player are never touched (see Game.test_path).
##   godot --headless --fixed-fps 60 --path . -s tools/check_monkey.gd -- <1..8|main|village> <seed> <seconds>

const HOLD := ["move_left", "move_right", "move_up", "move_down"]
var rng := RandomNumberGenerator.new()
func _init() -> void: run.call_deferred()
func run() -> void:
	var a := OS.get_cmdline_user_args()
	rng.seed = int(a[1])
	var g := root.get_node("Game")
	if a[0] in ["main", "village"]:
		change_scene_to_file("res://scenes/%s.tscn" % a[0])
	else:
		g.stage_index = int(a[0]) - 1
		change_scene_to_file("res://scenes/stage.tscn")
	var acts: Array[String] = []
	for act in InputMap.get_actions():
		if not String(act).begins_with("ui_"): acts.append(act)
	var down := {}
	var frames := int(a[2]) * 60
	var hops := 0
	var burst := 0
	for f in frames:
		await process_frame
		if current_scene == null: continue
		if "player" in current_scene and is_instance_valid(current_scene.player):
			for part in current_scene.player.find_children("*", "Node3D", true, false):
				if part is SlimeVisual:
					for p: Vector2 in part._o:
						burst += int(not p.is_finite() or p.length() > 160.0)
					break
		if f % 7 == 0:
			var act: String = acts[rng.randi() % acts.size()] if rng.randf() < 0.5 else HOLD[rng.randi() % 4]
			if down.has(act):
				Input.action_release(act); down.erase(act)
				_ev(act, false)
			else:
				Input.action_press(act); down[act] = true
				_ev(act, true)
		if f % 240 == 100 and "director" in current_scene and current_scene.director: current_scene.director.skip()
		if f % 420 == 300 and "player" in current_scene and is_instance_valid(current_scene.player):
			var cave = current_scene.get_node_or_null("Level/Terrain")
			if cave:
				for t in 60:
					var c := rng.randi_range(1, cave._w - 2); var r := rng.randi_range(1, cave._h - 2)
					if not cave.solid(c, r):
						current_scene.player.global_position = cave.cell_center(c, r); hops += 1; break
		if paused and rng.randf() < 0.02: paused = false
	for act in down: Input.action_release(act)
	print("%s bad points %d  MONKEY DONE %s seed %s  hops %d  scene %s  nodes %d" % ["MONKEY PASS" if burst == 0 else "MONKEY FAIL", burst, a[0], a[1], hops, current_scene.scene_file_path if current_scene else "none", Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	quit(int(burst > 0))
func _ev(act: String, on: bool) -> void:
	for e in InputMap.action_get_events(act):
		if e is InputEventKey:
			var k: InputEventKey = e.duplicate(); k.pressed = on; Input.parse_input_event(k); return

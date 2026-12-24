extends SceneTree
## Light waves sent faster than their three slots allow, also several in one frame and while
## the scene goes away. They are sent from a tween, as the chest does: only there are nodes
## freed before what was deferred in the same frame. Watch the exit code: a fault here corrupts memory instead of printing.
##   godot --headless --path . -s tools/check_waves.gd

func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	for round_ in 12:
		var scene := Node3D.new()
		root.add_child(scene)
		current_scene = scene
		var tw := scene.create_tween()
		for f in 40:
			tw.tween_callback(func() -> void:
				for i in 1 + f % 5:
					LightWave.send(scene, Vector3(i, f, 0.0), 0.4 + 0.2 * i, 10.0 + i, 0.2 + 0.1 * i)
					LightWave.touch(scene, Vector3(i, f, 0.0), 1.0))
			tw.tween_interval(0.02)
		await tw.finished
		scene.queue_free()  # with waves still running
		await process_frame
		await process_frame
	var left := 0
	for w in LightWave._live:
		left += int(is_instance_valid(w))
	print("waves left over: ", left)
	print("WAVES PASS" if left == 0 else "WAVES FAIL")
	quit(0 if left == 0 else 1)

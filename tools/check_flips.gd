extends SceneTree
## Lets the giant and the old swimmers pass both ways while the view moves, and looks for
## anything that turns over from frame to frame:
##   godot --headless --fixed-fps 60 --path . -s tools/check_flips.gd


func _init() -> void:
	run.call_deferred()


func run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 0.0, 23.5)
	world.add_child(cam)
	cam.make_current()
	var watch: Node = load("res://tools/flip_watch.gd").new()
	root.add_child(watch)
	for toward: float in [1.0, -1.0]:
		Colossus.pass_by(world, toward, 1.0)
		Colossus.wake_up(world, toward)
		for which in 2:
			Spirit.pass_by(world, Vector3(0.0, which, -6.0), toward, which, 14.0, 0.8)
	for i in 1000:
		cam.position.x = 6.0 * sin(i * 0.02)
		await process_frame
	print("%s  %d looks at mirrored things, turned over: %s" % ["PASSED" if watch.found.is_empty() and watch.looked > 500 else "FAILED", watch.looked, watch.found.keys()])
	var ok: bool = watch.found.is_empty() and watch.looked > 500
	world.queue_free()
	await process_frame
	quit(int(not ok))

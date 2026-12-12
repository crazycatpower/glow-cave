extends SceneTree


func _init() -> void:
	run.call_deferred()


func run() -> void:
	var player := preload("res://scenes/player.tscn").instantiate() as Player
	root.add_child(player)
	player.set_physics_process(false)
	var passed := true
	for hz in [30, 60, 120]:
		var dt := 1.0 / float(hz)
		for speed in [0.0, 11.0, 24.0]:
			player.position = Vector3.ZERO
			player._tent_anchor = player._center() + Vector3.UP * 6.0
			player._rope_len = 6.0
			player.velocity = Vector3.DOWN * speed
			var peak := 0.0
			for tick in range(3 * hz):
				player.velocity.y -= player.gravity * dt
				player._rope_physics(dt, Vector2.ZERO)
				player.position += player.velocity * dt
				peak = maxf(peak, -player.position.y)
			var rest := -player.position.y
			print("Hz %d, drop %.0f, peak %.3f, settled %.3f" % [hz,speed,peak,rest])
			passed = passed and peak <= 0.461 and peak > rest and rest > 0.05 and rest < 0.2
			passed = passed and player.velocity.length() < 0.01 and is_equal_approx(player._rope_len,6.0)
			# Player maps the up action to positive Y.
			player._rope_physics(dt, Vector2(0,1))
			var shorter := player._rope_len
			player._rope_physics(dt, Vector2(0,-1))
			passed = passed and shorter < 6.0 and player._rope_len > shorter
	player.free()
	for node in root.get_node("SFX").get_children():
		if node is AudioStreamPlayer:
			node.stop()
	await create_timer(0.25).timeout
	quit(0 if passed else 1)

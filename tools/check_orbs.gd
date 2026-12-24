extends StageBot
## Can every light orb be had? For each one it tries launches, mushroom bounces and
## leaps off walls and ceilings from the nearest footholds until the orb is in.
##   godot --headless --fixed-fps 60 --path . -s tools/check_orbs.gd -- --stage=2

const U := "move_up"
const D := "move_down"
const L := "move_left"
const R := "move_right"


func _init() -> void:
	run.call_deferred()


func run() -> void:
	time_limit = 170000
	var n := 2
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--stage="):
			n = int(a.trim_prefix("--stage="))
	await begin(n, 0)
	var missing := 0
	for orb: Node3D in get_nodes_in_group("collectible_orb"):
		if not is_instance_valid(orb):
			continue
		var c := floori((orb.global_position.x - CaveLevel.X0) / CaveLevel.CELL)
		var r := floori((CaveLevel.Y_TOP - orb.global_position.y) / CaveLevel.CELL)
		var way := await _find(c, r)
		if way == "":
			missing += 1
		print("orb (%d, %d)  %s" % [c, r, way if way != "" else "NOT REACHED"])
	print("stage %d: %d orbs not reached" % [n, missing])
	failed = missing > 0
	await end()


func _find(c: int, r: int) -> String:
	var orb := Vector2i(c, r)
	var tries: Array = []   # [cost, cell, kind, aim]
	for y in range(r - 5, r + 7):
		for x in range(c - 7, c + 8):
			if not cave.ch(x, y) in [".", "m", "k", "o", "w", "B", "L", "P", "f"]:
				continue
			var dx := c - x
			var to := R if dx > 0 else L
			var near := absf(dx) + absf(r - y)
			if cave.ch(x, y) == "m":
				if near <= 7:
					tries.append([near - 3.0, Vector2i(x, y), "bounce", [to] if dx != 0 else []])
				continue
			if cave.ch(x, y) == "k":
				if near <= 8:
					tries.append([near - 4.0, Vector2i(x, y), "anchor", [U] if dx == 0 else [U, to]])
					tries.append([near - 3.9, Vector2i(x, y), "anchor", [to]])
				continue
			if cave.ch(x, y + 1) in ["#", "="] and y >= r and y - r <= 3 and absi(dx) <= 5:
				tries.append([absf(absf(dx) - (y - r) * 0.8) + 0.2 * near, Vector2i(x, y), "launch", [U] if dx == 0 else [U, to]])
			if y <= r + 1 and near <= 6:
				if cave.ch(x, y - 1) == "#" and absi(dx) <= 3:
					tries.append([near * 0.8, Vector2i(x, y), "drop", [to] if dx != 0 else []])
				for side: int in [-1, 1]:
					if cave.ch(x + side, y) == "#" and signi(dx) != side:
						tries.append([near * 0.7, Vector2i(x, y), "leap", [R if side < 0 else L, L if side < 0 else R]])
	tries.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for t: Array in tries.slice(0, 40):
		if await _try(t):
			return "%s from (%d, %d) %s" % [t[2], t[1].x, t[1].y, t[3]]
	return ""


func _try(t: Array) -> bool:
	var before: int = world.orbs_got
	hold([])
	for i in 200:  # a warp or a death from the last try
		if player.is_physics_processing() and not player._dead and not player._warping:
			break
		await physics_frame
	player.heal(9)
	player.set_form(Player.Form.NORMAL)
	player._release_tentacle(false)
	player._stuck = false
	player.velocity = Vector3.ZERO
	var cell: Vector2i = t[1]
	var up := 0
	if t[2] == "bounce":
		up = 1 if cave.ch(cell.x, cell.y - 1) == "." else 0
	player.global_position = cave.cell_center(cell.x, cell.y - up) - Vector3(0.0, 0.3 if t[2] != "launch" else 0.98, 0.0)
	var aim: Array = t[3]
	match t[2]:
		"launch":
			await _wait(8, [])
			player.set_form(Player.Form.ELASTIC)
			await _wait(8, [])
			await _wait(52, ["jump"] + aim)
			await _wait(50, aim)
		"anchor":
			player.global_position.y -= 0.7
			player.set_form(Player.Form.ELASTIC)
			await _wait(4, [])
			await _wait(52, ["jump"] + aim)
			await _wait(60, aim)
		"bounce":
			await _wait(30, [])
			await _wait(90, aim)
		"drop":
			await _wait(8, [U, "tentacle"])
			await _wait(30, [U])
			await _wait(3, ["jump"] + aim)
			await _wait(55, aim)
		"leap":
			await _wait(14, [aim[1]])
			await _wait(3, ["jump", aim[0]])
			await _wait(50, [aim[0]])
	return world.orbs_got > before


func _wait(n: int, keys: Array) -> void:
	hold(keys)
	for i in n:
		await physics_frame
		frames += 1

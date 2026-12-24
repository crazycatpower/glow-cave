extends StageBot
## Plays one part of a stage:
##   godot --headless --fixed-fps 60 --path . -s tools/check_stages.gd -- --stage=2 --part=1
## Every part starts where the one before it ends, so the parts of all stages can run at
## the same time. --shots (without --headless) saves a picture of each step in .godot/.

const L := "move_left"
const R := "move_right"
const U := "move_up"
const D := "move_down"


func _init() -> void:
	run.call_deferred()


func run() -> void:
	var n := 2
	var p := 1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stage="):
			n = int(arg.trim_prefix("--stage="))
		elif arg.begins_with("--part="):
			p = int(arg.trim_prefix("--part="))
		elif arg == "--shots":
			shots = true
	await begin(n, p)
	await call("stage_%d_%d" % [n, p])
	await end()


## Touches the chest, skips its scene, goes home through the seal and leaves.
func treasure(walk_dir: String) -> void:
	await step("chest", [walk_dir], func() -> bool: return world.director.active, 14.0, true)
	if shots:
		await watch("treasure")
	else:
		await skip_scene()
	check(world.objective_done, "chest did not count")
	await home(walk_dir)


## Up the shortcut shaft and through the broken seal.
func home(dir: String) -> void:
	var seal: StageBarrier = world._seal()
	var foot := (CaveLevel.Y_TOP - seal.global_position.y + seal.size.y * 0.5) / CaveLevel.CELL
	await step("shaft home", [dir], func() -> bool: return row() < foot + 0.4 and col() < 7.4, 50.0)


func leave() -> void:
	await rest(3.5)
	await step("exit", [R], func() -> bool: return world.cleared, 8.0)
	await rest(0.3)
	if shots:
		await watch("leaving")
	else:
		await skip_scene()
	check(game.is_cleared(number - 1), "clear not recorded")


# ------------------------------------------------------------------ 2 沉沒水廊

func stage_2_1() -> void:
	await walk("bank", 22.3)
	await launch("pillar 1", [U, R], 1.0, standing)
	await walk("pillar 1 lip", 28.4)
	await launch("pillar 2", [U, R], 1.0, standing)
	await walk("pillar 2 lip", 34.4)
	await launch("pillar 3", [U, R], 1.0, standing)
	await walk("pillar 3 lip", 40.4)
	await launch("far bank", [U, R], 1.0, func() -> bool: return standing() and col() > 43.5)
	await walk("spring", 47.0)
	check(player.hp == 4, "hurt on the pillars")


func stage_2_2() -> void:
	await place(49, 11)
	await step("over the edge", [R], func() -> bool: return on_wall())
	await step("nook", [R], func() -> bool: return standing() and row() > 17.0, 12.0, true)
	await walk("nook orb", 48.6)
	await step("well floor", [R], func() -> bool: return standing() and row() > 28.0, 20.0, true)
	await walk("stair foot", 57.6)
	await launch("block 1", [U, R], 1.0, func() -> bool: return standing() and row() < 28.0)
	await walk("block 1 lip", 63.3)
	await launch("block 2", [U, R], 1.0, func() -> bool: return standing() and row() < 26.0)
	await walk("block 2 lip", 70.3)
	await launch("ledge", [U, R], 1.0, func() -> bool: return standing() and row() < 24.0)
	await step("gallery", [R], func() -> bool: return row() > 34.0 and player._stuck, 20.0)


func stage_2_3() -> void:
	await place(76, 37)
	await walk("past the crawler", 60.0, true)
	await walk("pit 1 lip", 56.4)
	await launch("pit 1", [U, L], 1.0, func() -> bool: return standing() and col() < 52.0)
	await walk("pond", 46.0)
	await step("out of the pond", [L], func() -> bool: return standing() and col() < 42.6 and row() < 38.0, 10.0, true)
	await walk("pit 2 lip", 40.4)
	await launch("pit 2", [U, L], 1.0, func() -> bool: return standing() and col() < 36.0)
	await treasure(L)
	await leave()


# ------------------------------------------------------------------ 3 琉璃迷宮

func stage_3_1() -> void:
	await walk("glass bridges", 32.0)
	check(player.hp == 4, "a short bridge broke too soon")
	await step("ramp top", [R], func() -> bool: return standing() and row() < 10.0 and col() > 34.0)
	await form(Player.Form.ELASTIC)
	await step("rolled over the long bridge", [R], func() -> bool: return col() > 45.4, 6.0)
	check(player.hp == 4, "the long bridge broke too soon")
	await form(Player.Form.NORMAL)
	await step("settled", [], standing)
	await form(Player.Form.HARD)
	await step("gate 1", [R], func() -> bool: return get_nodes_in_group("shortcut_gate").size() == 2, 9.0)
	await step("through the lid", [R], func() -> bool: return row() > 30.0, 9.0)


func stage_3_2() -> void:
	await place(58, 33)
	await step("ramp", [L], func() -> bool: return standing() and row() < 30.0 and col() < 52.5)
	await form(Player.Form.HARD)
	await step("gate 2", [L], func() -> bool: return get_nodes_in_group("shortcut_gate").size() == 2, 9.0)
	await form(Player.Form.NORMAL)
	await walk("thorn hall", 36.4)
	await launch("bridge 1", [U, L], 0.62, standing)
	await launch("glass 1", [U, L], 0.58, func() -> bool: return standing() and col() < 31.2)
	await walk("glass 1 lip", 28.7)
	await launch("bridge 2", [U, L], 0.5, standing)
	await launch("glass 2", [U, L], 0.58, func() -> bool: return standing() and col() < 23.2)
	await walk("glass 2 lip", 20.7)
	await launch("bank", [U, L], 1.0, func() -> bool: return standing() and col() < 18.0)
	check(player.hp == 4, "fell among the thorns")


func stage_3_3() -> void:
	await place(16, 32)
	await walk("second lid", 14.0)
	await step("fell through", [], func() -> bool: return row() > 43.0 and player._stuck, 12.0)
	await step("floor", [R], standing)
	await walk("run-up", 21.0)
	await form(Player.Form.HARD)
	await step("gate 3", [L], func() -> bool: return get_nodes_in_group("shortcut_gate").size() == 2, 9.0)
	await form(Player.Form.NORMAL)
	await treasure(L)
	await leave()


# ------------------------------------------------------------------ 4 折返冰晶塔

func stage_4_1() -> void:
	await walk("under the shaft", 45.6, true, 20.0)
	var side := [L, R, L, R, L, R, L]
	for i in 7:
		await launch_to_anchor("crystal %d" % (i + 1), side[i], i == 0)
	await launch("floor 2", [U, L], 1.0, func() -> bool: return standing() and row() < 59.0)
	check(player.hp == 4, "hurt in the shaft")


func launch_to_anchor(what: String, side: String, from_floor: bool, toward := []) -> void:
	if failed:
		return
	player.set_form(Player.Form.ELASTIC)
	await rest(0.15)
	var from: Vector3 = player.global_position
	var aim: Array = toward if not toward.is_empty() else ([U, side] if not from_floor else [U])
	hold(["jump"] + aim)
	for i in 60:
		await physics_frame
		frames += 1
	hold(aim)
	await physics_frame
	await physics_frame
	await step(what, [side], func() -> bool: return player._anchored and player.global_position.distance_to(from) > 2.0, 3.0)


func stage_4_2() -> void:
	await place(40, 58)
	await walk("thorn edge", 36.3)
	for i in 4:
		await rest(0.3)
		await step("stone %d" % (i + 1), ["tentacle", U, L], func() -> bool: return player._stuck and row() < 57.5 and col() < [37.0, 29.0, 23.0, 17.0][i], 5.0)
		await step("under stone %d" % (i + 1), [D] if on_wall() else [L], hanging, 4.0)
		var left: float = [31.0, 25.0, 19.0, 13.0][i]
		if i < 3:
			await step("stone %d end" % (i + 1), [L], func() -> bool: return player._stuck and col() < left - 0.05)
	await walk("over the bank", 15.0)
	await tap("jump")
	await step("wall foot", [L], standing)
	check(player.hp == 4, "hurt on the swings")
	await step("up the left wall", [L], func() -> bool: return row() < 47.0, 20.0, true)


func stage_4_3() -> void:
	await place(16, 47)
	var ferry: MovingPlatform = world.get_node("Level/Props").get_children().filter(func(n: Node) -> bool: return n is MovingPlatform)[0]
	await step("ferry here", [], func() -> bool: return ferry.position.x < ferry._origin.x - ferry.travel.x + 0.12, 17.0)
	await walk("aboard", 19.2)
	await step("ferry there", [], func() -> bool: return ferry.position.x > ferry._origin.x + ferry.travel.x - 0.12, 17.0)
	await walk("ashore", 31.0)
	check(player.hp == 4, "hurt on the ferry")
	await step("mushroom", [R], func() -> bool: return player.velocity.y > 10.0, 12.0, true)
	await step("cliff", [R], func() -> bool: return player._stuck and row() < 44.0, 4.0)
	await step("floor 4", [R], func() -> bool: return row() < 34.0, 14.0)


func stage_4_4() -> void:
	await place(44, 33)
	await form(Player.Form.HARD)
	await step("gate", [L], func() -> bool: return get_nodes_in_group("shortcut_gate").is_empty(), 9.0)
	await form(Player.Form.NORMAL)
	await step("floor 5", [L], func() -> bool: return row() < 22.0, 25.0)
	await place(18, 22)
	await walk("bridge edge", 21.6)
	await launch("glass 1", [U, R], 0.62, standing)
	await walk("glass 1 lip", 26.5)
	await launch("glass 2", [U, R], 0.62, standing)
	await walk("glass 2 lip", 31.5)
	await launch("far side", [U, R], 0.8, func() -> bool: return standing() and col() > 34.8)
	check(player.hp == 4, "hurt on the glass bridges")
	await step("summit", [R], func() -> bool: return row() < 14.0, 14.0)


func stage_4_5() -> void:
	await place(44, 14)
	await walk("into the arena", 36.0)
	await fight()
	await step("over the edge", [L], func() -> bool: return row() > 16.0, 40.0)
	await drop("way down", func() -> bool: return standing() and row() > 72.0)
	await leave()


# ------------------------------------------------------------------ 5 孢子長廊

func bounce(what: String, dir: String, landed: Callable, limit := 4.0) -> void:
	await step(what, [dir], landed, limit)


func stage_5_1() -> void:
	await step("mushroom", [R], func() -> bool: return player.velocity.y > 10.0)
	await step("cliff", [R], func() -> bool: return player._stuck and row() < 15.0, 4.0)
	await walk("cliff edge", 30.0)
	for c: int in [32, 35, 38, 41]:
		await over_cap("cap %d" % c, c + 0.5)
	await over_cap("far bank", 45.0, true)
	await walk("spring", 48.0)
	check(player.hp == 4, "hurt over the thorns")


## Steers through the air to a column, then waits for the bounce (or the landing).
func over_cap(what: String, c: float, land := false) -> void:
	var t := 0
	while not failed:
		var d := c - col() - player.velocity.x * 0.12
		hold([R] if d > 0.12 else ([L] if d < -0.12 else []))
		await physics_frame
		t += 1
		frames += 1
		if (land and player._stuck and col() > c - 1.0) or (not land and player.velocity.y > 12.0 and absf(col() - c) < 1.0):
			break
		if t > 300:
			failed = true
			print("STUCK  %s at (%.1f, %.1f) v %s" % [what, col(), row(), player.velocity])
	await step(what, [], func() -> bool: return true)
	if not land:
		for i in 12:
			await physics_frame


func stage_5_2() -> void:
	await place(56, 14)
	await step("terraces", [R], func() -> bool: return row() > 37.0 and player._stuck, 40.0, true)


func stage_5_3() -> void:
	await place(76, 38)
	await step("ceiling", ["tentacle", U], hanging, 5.0)
	await step("over the thorns", [L], func() -> bool: return col() < 54.5, 20.0, true)
	await tap("jump")
	await step("spring", [], standing)
	await walk("pit edge", 48.6)
	await launch_onto("cap", [U, L], 44.5)
	await over_cap("far side", 39.0, true)
	check(player.hp >= 3, "hurt too much in the tunnel")


## An elastic launch that ends on a mushroom cap; from there on the slime is sticky.
func launch_onto(what: String, aim: Array, c: float) -> void:
	player.set_form(Player.Form.ELASTIC)
	await rest(0.12)
	hold(["jump"] + aim)
	for i in 60:
		await physics_frame
		frames += 1
	hold(aim)
	await physics_frame
	await physics_frame
	await rest(0.05)
	player.set_form(Player.Form.NORMAL)
	await over_cap(what, c)


func stage_5_4() -> void:
	await place(38, 38)
	await walk("crystal", 35.0)
	await step("membrane", [L], func() -> bool: return get_nodes_in_group("shortcut_gate").is_empty(), 6.0, true)
	await treasure(L)
	await leave()


# ------------------------------------------------------------------ 6 巨菇豎井

func stage_6_1() -> void:
	await walk("shaft edge", 23.5)
	await launch_to_anchor("crystal 1", R, true, [R])
	await launch_to_anchor("crystal 2", L, false, [L])
	await tap("jump")
	await step("crystal 3", [], func() -> bool: return player._anchored and row() > 23.0, 3.0)
	await launch_to_anchor("crystal 4", R, false, [R])
	await tap("jump")
	player.set_form(Player.Form.NORMAL)
	await step("river bank", [L], func() -> bool: return standing() and row() > 41.0, 8.0)
	check(player.hp == 4, "hurt in the shaft")


func ferry(index: int, aboard: float, ashore: float) -> void:
	var m: MovingPlatform = world.get_node("Level/Props").get_children().filter(func(n: Node) -> bool: return n is MovingPlatform and n.travel.x > 0.0)[index]
	await step("ferry %d here" % (index + 1), [], func() -> bool: return m.position.x < m._origin.x - m.travel.x + 0.12, 17.0)
	await walk("aboard", aboard)
	await step("ferry %d there" % (index + 1), [], func() -> bool: return m.position.x > m._origin.x + m.travel.x - 0.12, 17.0)
	await walk("ashore", ashore)


func stage_6_2() -> void:
	await place(26, 41)
	await ferry(0, 29.2, 39.5)
	await ferry(1, 42.2, 53.0)
	check(player.hp == 4, "hurt on the ferries")
	await step("down the back shaft", [R], func() -> bool: return row() > 48.8, 20.0)


func stage_6_3() -> void:
	await place(60, 56)
	await walk("past the crawler", 53.0, true)
	await form(Player.Form.HARD)
	await step("gate", [L], func() -> bool: return get_nodes_in_group("shortcut_gate").is_empty(), 9.0)
	await form(Player.Form.NORMAL)
	await walk("pit edge", 42.2)
	for c: int in [40, 37, 34, 31]:
		await over_cap("cap %d" % c, c + 0.5)
	await over_cap("far side", 27.0, true)
	check(player.hp >= 3, "hurt over the thorns")


func stage_6_4() -> void:
	await place(16, 56)
	var lift: MovingPlatform = world.get_node("Level/Props").get_children().filter(func(n: Node) -> bool: return n is MovingPlatform and n.waits)[0]
	await step("lift here", [], func() -> bool: return lift.position.y < lift._origin.y - lift.travel.y + 0.1, 15.0)
	await walk("aboard", 10.5)
	await step("lift up", [], func() -> bool: return lift.position.y > lift._origin.y + lift.travel.y - 0.1, 40.0)
	await step("chest", [R], func() -> bool: return world.director.active, 8.0)
	if shots:
		await watch("treasure")
	else:
		await skip_scene()
	check(world.objective_done, "chest did not count")
	await home(L)
	await leave()


# ------------------------------------------------------------------ 7 幽暗深淵

func gates_left() -> int:
	return get_nodes_in_group("shortcut_gate").size()


func stage_7_1() -> void:
	var all := gates_left()
	await walk("past the crystal in the dark", 24.2)
	for i in 5:
		await tap("attack")
	check(gates_left() == all, "a membrane gave way without light")
	await walk("crystal", 19.8)
	await step("light", [], func() -> bool: return player._glow_boost > 0.0, 2.0, true)
	await step("membrane 1", [R], func() -> bool: return gates_left() == all - 1, 6.0, true)
	await walk("second crystal", 28.5)
	await rest(0.2)
	await step("fresh light", [], func() -> bool: return player._glow_boost > 0.97, 3.0, true)
	await walk("pit edge", 32.3)
	await step("hanging rock", ["tentacle", U, R], func() -> bool: return player._stuck and row() < 14.0, 4.0)
	await step("under it", [D] if on_wall() else [R], hanging, 4.0)
	await step("its far end", [R], func() -> bool: return col() > 38.0, 4.0)
	await step("ledge", ["tentacle", R], func() -> bool: return player._stuck and col() > 40.0, 6.0)
	await step("membrane 2", [R], func() -> bool: return gates_left() == all - 2, 14.0, true)


func stage_7_2() -> void:
	await place(50, 13)
	var all := gates_left()
	await walk("past the crawler", 67.8, true)
	await step("light", [], func() -> bool: return player._glow_boost > 0.97, 4.0, true)
	await step("over the edge", [R], func() -> bool: return row() > 15.0)
	await drop("shaft foot", func() -> bool: return standing() and row() > 35.0)
	await step("membrane 3", [L], func() -> bool: return gates_left() == all - 1, 6.0, true)
	await walk("third crystal", 67.6)
	await step("fresh light", [], func() -> bool: return player._glow_boost > 0.97, 4.0, true)
	await walk("pit edge", 63.3)
	await step("hanging rock", ["tentacle", U, L], func() -> bool: return player._stuck and row() < 33.0, 4.0)
	await step("under it", [D] if on_wall() else [L], hanging, 4.0)
	await step("its far end", [L], func() -> bool: return col() < 57.9, 6.0)
	await launch_off("far floor", L, func() -> bool: return standing() and col() < 56.0)
	await step("membrane 4", [L], func() -> bool: return gates_left() == all - 2, 14.0, true)
	check(player.hp >= 2, "hurt too much")


## Lets go of the wall it hangs on and drifts to `side`.
func launch_off(what: String, side: String, landed: Callable) -> void:
	hold([side, "jump"])
	await physics_frame
	await physics_frame
	hold([side])
	await step(what, [side], landed, 4.0)


func stage_7_3() -> void:
	await place(42, 36)
	var all := gates_left()
	await walk("crystal", 39.5)
	await step("light", [], func() -> bool: return player._glow_boost > 0.97, 4.0, true)
	await step("membrane 5", [L], func() -> bool: return gates_left() == all - 1, 12.0, true)
	await treasure(L)
	await leave()


# ------------------------------------------------------------------ 8 虛空聖堂

func stage_8_1() -> void:
	await walk("void edge", 21.6)
	for i in 4:
		await launch_to_anchor("crystal %d" % (i + 1), R, i == 0, [U, R])
	await launch("ledge", [U, R], 1.0, func() -> bool: return player._stuck and col() > 43.0)
	check(player.hp == 4, "fell into the void")
	await step("ramp top", [R], func() -> bool: return standing() and row() < 13.0 and col() > 46.0)
	await form(Player.Form.HARD)
	await step("gate", [R], func() -> bool: return gates_left() == 1, 9.0)
	await form(Player.Form.NORMAL)
	await step("mushroom", [R], func() -> bool: return player.velocity.y > 10.0, 12.0, true)
	await step("shelf", [R], func() -> bool: return player._stuck and row() < 11.0, 4.0)
	await step("the drop", [R], func() -> bool: return row() > 12.0, 12.0)
	await drop("foot", func() -> bool: return standing() and row() > 31.0)
	await walk("crystal", 78.0)
	await step("membrane", [L], func() -> bool: return gates_left() == 0, 14.0, true)
	await step("sanctum door", [L], func() -> bool: return standing() and row() > 41.0, 12.0)


func stage_8_2() -> void:
	await place(52, 41)
	await walk("into the arena", 46.0)
	await fight()
	await home(L)
	await leave()


# ------------------------------------------------------------------ bosses

## Hides on the arena's ceiling and swallows a piece of the boss whenever it lies open.
## A death sends it back to the spring it rested at, and it walks in again.
func fight() -> void:
	var arena: BossArena = world.arena
	player._bench_pos = player.global_position + Vector3(8.0, 0.0, 0.0)
	await step("arena shuts", [], func() -> bool: return arena.fighting, 1.0)
	await rest(0.3)
	check(arena.gates.all(func(g: StageBarrier) -> bool: return g.closed), "gates open")
	if shots:
		await watch("boss_wakes")
	else:
		await skip_scene()
	check(arena.boss.is_active(), "the boss sleeps on")
	var t := 0
	var deaths := 0
	var seen: int = arena.boss.hp
	while not arena.over and not failed:
		var b: Node3D = arena.boss
		var dx := b.global_position.x - player.global_position.x
		var keys := []
		if not arena.fighting:
			if player.is_physics_processing() and not player._dead:
				keys = [L if dx < 0.0 else R]
		elif b.can_absorb():
			if absf(dx) > 2.4:
				keys = [L if dx < 0.0 else R]
			elif not standing():
				keys = ["jump"] if t % 10 < 3 else []
			if absf(dx) < 3.4 and t % 12 < 3:
				keys.append("attack")
		elif not hanging():
			keys = ["tentacle", U]
		else:
			var to_wall := minf(player.global_position.x - arena._x0, arena._x1 - player.global_position.x)
			if b is BossMother and absf(dx) < 7.0 and to_wall > 2.0:
				keys = [R if dx < 0.0 else L]
			elif b is BossHusk and to_wall > 1.8:  # it charges at the slime and stuns itself on that wall
				keys = [L if player.global_position.x - arena._x0 < arena._x1 - player.global_position.x else R]
			if t % 12 < 3:
				keys.append("attack")
		hold(keys)
		await physics_frame
		t += 1
		frames += 1
		if t % 600 == 0:
			print("   %4.0f s  boss hp %d state %d, slime hp %d at (%.1f, %.1f)" % [t / 60.0, b.hp, b._state, player.hp, col(), row()])
		if t % 150 == 0:
			await shoot("fight_%03d" % (t / 60))
		if b.hp > seen:
			deaths += 1
		seen = b.hp
		if t > 200 * 60:
			failed = true
			print("STUCK  fight, boss hp ", b.hp)
	print("ok         %d deaths" % deaths)
	print("ok         fight %.0f s, slime hp %d" % [t / 60.0, player.hp])
	hold([])
	await physics_frame
	await physics_frame
	check(world.director.active, "no scene for the victory")
	if shots:
		await watch("victory")
	else:
		await skip_scene()
	check(world.objective_done and arena.gates.all(func(g: StageBarrier) -> bool: return not g.closed), "victory did not open the way")

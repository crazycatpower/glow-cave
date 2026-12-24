class_name BossArena
extends Node
## Runs a boss stage's fight: wakes the boss (map Z) and raises the arena gates (G) when
## the slime walks in, puts everything back when it dies, and tells the stage when the
## boss falls. The boss's life hangs over the bottom of the screen as crystals.

signal beaten

const TITLE_TIME := 1.6

var stage: Node3D
var boss: Node3D
var gates: Array[StageBarrier] = []
var fighting := false
var over := false
var _met := false
var _x0 := 0.0
var _x1 := 0.0
var _floor := 0.0
var _top := 0.0
var _pips: BossPips


func setup(owner_stage: Node3D, kind: String) -> void:
	stage = owner_stage
	var spawn := get_tree().get_first_node_in_group("boss_spawn") as Node3D
	var cave: CaveLevel = stage.get_node("Level/Terrain")
	_x0 = -INF
	_x1 = INF
	for bar: StageBarrier in get_tree().get_nodes_in_group("stage_barrier"):
		if bar.mode == "arena":
			gates.append(bar)
			bar.tint = Color(0.62, 0.34, 1.0) if kind == "mother" else Color(0.34, 0.72, 1.0)
			if bar.global_position.x < spawn.global_position.x:
				_x0 = maxf(_x0, bar.global_position.x + bar.size.x * 0.5)
			else:
				_x1 = minf(_x1, bar.global_position.x - bar.size.x * 0.5)
	_floor = spawn.global_position.y
	_top = cave.ceiling_y(int((spawn.global_position.x - CaveLevel.X0) / CaveLevel.CELL),
		int((CaveLevel.Y_TOP - spawn.global_position.y - 1.0) / CaveLevel.CELL))
	boss = BossMother.new() if kind == "mother" else BossHusk.new()
	boss.position = spawn.global_position
	stage.get_node("Level/Props").add_child(boss)
	boss.set_arena(_x0, _x1, _top)
	_pips = BossPips.new()
	stage.get_node("UI").add_child(_pips)
	stage.get_node("UI").move_child(_pips, 1)
	boss.hp_changed.connect(_on_hp_changed)
	stage.player.fell.connect(_on_player_fell)


func center() -> Vector3:
	return Vector3((_x0 + _x1) * 0.5, (_floor + _top) * 0.5, 0.0)


func _physics_process(_delta: float) -> void:
	if boss == null or over:
		return
	if fighting:
		if boss.can_absorb() and not stage.director.active:
			stage._prompts.offer("boss", boss.global_position + Vector3(0.0, 4.2, 0.0), ["J"])
		return
	var p: Vector3 = stage.player.global_position
	if stage.director.active or stage.player._dead or stage.player._warping:
		return
	if p.x > _x0 + 2.6 and p.x < _x1 - 2.6 and p.y > _floor - 0.5 and p.y < _top:
		_begin()


func _begin() -> void:
	fighting = true
	stage.player.cam_height = (_floor + _top) * 0.5 + 0.6
	for g in gates:
		g.close()
	if _met:
		stage.hush(-0.45, 0.6)
		boss.start_fight()
		_pips.show_life(boss.MAX_HP, boss.MAX_HP)
		return
	_met = true
	var d: StageDirector = stage.director
	var home: Vector3 = stage.player.global_position
	d.start()
	stage.hush(-2.9, 0.9)  # the lights go out one after another; only its eyes are left
	_stare()
	d.shot(gates[0].global_position if absf(gates[0].global_position.x - home.x) < absf(gates[-1].global_position.x - home.x)
		else gates[-1].global_position, 34.0, 0.7)
	d.wait(0.5)
	# Its name hangs above it, never across its face.
	d.shot(boss.global_position + Vector3(0.0, 1.6 + 0.22 * boss.tall(), 0.0), 25.0 + 1.6 * boss.tall(), 1.3)
	d.wait(0.35)
	d.then(func() -> void:
		stage.show_title(boss.boss_name)
		boss.unveil()
		LightWave.send(boss, boss.global_position + Vector3(0.0, 1.2, 0.0), 1.3, 34.0, 3.2)
		stage.hush(-0.9, 0.5)
		stage._sfx("crumble_warn", 2.0, 0.4)
		stage.player._shake = 0.4)
	d.wait(TITLE_TIME)
	d.shot(home + Vector3(0.0, 1.6, 0.0), 42.0, 0.8, 23.5, 0.6)
	d.then(func() -> void:
		stage.hush(-0.45, 1.2)
		boss.start_fight()
		_pips.show_life(boss.MAX_HP, boss.MAX_HP))
	d.finish()


## In the dark only its eyes are left; they fade back into the head when the fight begins.
func _stare() -> void:
	for eye: Node3D in boss.eyes():
		var halo := Sculpt.halo(eye.get_parent() as Node3D, eye.position + Vector3(0.0, 0.0, 0.12), 0.50, Color(1.0, 0.24, 0.42, 0.0))
		var mat := halo.material_override as ShaderMaterial
		mat.set_shader_parameter("lean", 0.0)
		mat.set_shader_parameter("steady", true)
		var tw := halo.create_tween()
		tw.tween_interval(0.9)
		tw.tween_method(func(k: float) -> void:
			mat.set_shader_parameter("tint", Color(1.0, 0.24, 0.42, k)), 0.0, 0.85, 0.7)
		tw.tween_interval(1.4)
		tw.tween_method(func(k: float) -> void:
			mat.set_shader_parameter("tint", Color(1.0, 0.24, 0.42, k)), 0.85, 0.0, 1.8)
		tw.tween_callback(halo.queue_free)


func _on_hp_changed(hp: int, max_hp: int) -> void:
	_pips.show_life(hp, max_hp)
	if hp <= 0 and not over:
		over = true
		fighting = false
		stage.player.cam_height = NAN
		for g in gates:
			g.open()
		beaten.emit()


## Behind the black of the respawn: the boss sleeps again and the gates stand open.
func _on_player_fell() -> void:
	if not fighting:
		return
	await get_tree().create_timer(1.1, false, true).timeout
	if over:
		return
	fighting = false
	stage.player.cam_height = NAN
	boss.reset()
	stage.hush(0.0, 0.3)
	_pips.put_away()
	for g in gates:
		g.open()
